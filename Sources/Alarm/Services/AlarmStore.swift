import AppKit

/// What happens to the Mac while an alarm rings: screen, sound and sleep.
@MainActor
public protocol AlarmPresenting: AnyObject {
    func start(_ alarm: AlarmItem)
    func stop()
}

/// Carries local changes to the user's other devices.
@MainActor
public protocol AlarmSyncing: AnyObject {
    func localChange(_ action: SyncAction, alarm: AlarmItem?)
}

/// Owns the alarms and decides when they ring.
///
/// There is no polling: one timer is armed for the next alarm and re-armed whenever something that
/// affects it changes (alarms edited, Mac waking up, clock or time zone changed).
@MainActor
public final class AlarmStore: ObservableObject {
    public static let shared = AlarmStore()
    
    @Published public private(set) var alarms: [AlarmItem] = []
    @Published public private(set) var currentlyRingingAlarm: AlarmItem?
    
    public private(set) var deletedAlarmIds: [String: TimeInterval] = [:]
    /// Keeps the Mac from idle-sleeping through an upcoming alarm.
    public var keepsMacAwake: Bool {
        get { UserDefaults.standard.object(forKey: Self.keepAwakeKey) as? Bool ?? false }
        set {
            objectWillChange.send()
            UserDefaults.standard.set(newValue, forKey: Self.keepAwakeKey)
            updateIdleSleepAssertion(at: clock())
        }
    }
    
    /// Set by the app at launch; `nil` means changes stay on this Mac.
    weak var sync: (any AlarmSyncing)?
    
    private static let keepAwakeKey = "com.alarm.keepsMacAwake"
    private static let keepAwakeWindow: TimeInterval = 12 * 3600
    /// Upper bound between checks, in case a system notification is ever missed.
    private static let longestWait: TimeInterval = 5 * 60
    
    private let persistence: AlarmPersistence
    private let presenter: (any AlarmPresenting)?
    private let clock: () -> Date
    private let isLive: Bool
    private var timer: Timer?
    /// When the current run of back-to-back alarms started ringing.
    private var busySince: Date?
    private var asleepSince: Date?
    /// Keeps App Nap from delaying the timer.
    private var activity: (any NSObjectProtocol)?
    private let idleSleep = SleepAssertion(.system)
    
    /// - Parameters:
    ///   - storageDirectory: `nil` uses the app's real storage.
    ///   - presenter: what to do when an alarm rings; `nil` only tracks state (tests).
    ///   - clock: current time source.
    public init(
        storageDirectory: URL? = nil,
        presenter: (any AlarmPresenting)? = nil,
        clock: @escaping () -> Date = { Date() }
    ) {
        self.persistence = AlarmPersistence(directory: storageDirectory)
        self.isLive = storageDirectory == nil
        self.presenter = presenter ?? (storageDirectory == nil ? SystemAlarmPresenter() : nil)
        self.clock = clock
        load()
    }
    
    /// Starts watching the clock. Tests leave this out and call `checkAlarms()` themselves.
    public func startScheduling() {
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(workspaceWillSleep), name: NSWorkspace.willSleepNotification, object: nil)
        workspace.addObserver(self, selector: #selector(workspaceDidWake), name: NSWorkspace.didWakeNotification, object: nil)
        for name in [Notification.Name.NSSystemClockDidChange, .NSSystemTimeZoneDidChange] {
            NotificationCenter.default.addObserver(self, selector: #selector(clockMayHaveJumped), name: name, object: nil)
        }
        checkAlarms()
    }
    
    @objc private nonisolated func clockMayHaveJumped() {
        Task { @MainActor in self.checkAlarms() }
    }
    
    // Delivered on the main thread; handled at once, as the Mac may sleep before a task runs.
    @objc private nonisolated func workspaceWillSleep() {
        MainActor.assumeIsolated { macWillSleep() }
    }
    
    @objc private nonisolated func workspaceDidWake() {
        MainActor.assumeIsolated { macDidWake() }
    }
    
    func macWillSleep() {
        asleepSince = clock()
    }
    
    /// Time spent asleep isn't time spent ringing, so it doesn't extend how late alarms may be.
    func macDidWake() {
        if let busy = busySince, let asleep = asleepSince {
            busySince = busy.addingTimeInterval(max(0, clock().timeIntervalSince(max(asleep, busy))))
        }
        asleepSince = nil
        checkAlarms()
    }
    
    // MARK: - Scheduling
    
    /// Rings whatever is due (the earliest first) and arms the timer for what comes next.
    public func checkAlarms() {
        guard currentlyRingingAlarm == nil else { return }
        let now = clock()
        retireExpired(at: now)
        
        let due = alarms.indices
            .compactMap { index in AlarmSchedule.dueDate(for: alarms[index], at: now, busySince: busySince).map { (index, $0) } }
            .min { $0.1 < $1.1 }
        
        if let (index, _) = due {
            let wasSnoozed = alarms[index].isSnoozed
            alarms[index].isSnoozed = false
            alarms[index].snoozeUntil = nil
            alarms[index].lastTriggeredDate = now
            if !wasSnoozed { alarms[index].snoozeCount = 0 }
            save()
            busySince = busySince ?? now
            ring(alarms[index])
        } else {
            busySince = nil
        }
        armTimer(at: now)
    }
    
    private func armTimer(at now: Date) {
        timer?.invalidate()
        timer = nil
        guard isLive else { return }
        updateIdleSleepAssertion(at: now)
        guard currentlyRingingAlarm == nil, let next = nextUpcomingAlarm?.triggerDate else { return }
        activity = activity ?? ProcessInfo.processInfo.beginActivity(
            options: .userInitiatedAllowingIdleSystemSleep, reason: "Waiting for the next alarm"
        )
        
        let wait = min(Self.longestWait, max(0.01, next.timeIntervalSince(now)))
        let timer = Timer(timeInterval: wait, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkAlarms() }
        }
        // `.common` so an open menu or a slider being dragged can't hold an alarm back.
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }
    
    private func updateIdleSleepAssertion(at now: Date) {
        guard isLive else { return }
        let next = nextUpcomingAlarm?.triggerDate
        if keepsMacAwake, let next, next.timeIntervalSince(now) < Self.keepAwakeWindow {
            idleSleep.hold(reason: "Waiting for the next alarm")
        } else {
            idleSleep.release()
        }
    }
    
    private func retireExpired(at now: Date) {
        let expired = alarms.compactMap { alarm in
            AlarmSchedule.expiry(of: alarm, at: now, busySince: busySince) == nil ? nil : alarm
        }
        guard !expired.isEmpty else { return }
        for alarm in expired {
            // Keeps its date: this isn't an edit, and must not win over a real one made elsewhere.
            finish(alarm.id, at: alarm.safeUpdatedAt)
        }
        save()
    }
    
    // MARK: - Ring, dismiss, snooze
    
    private func ring(_ alarm: AlarmItem) {
        currentlyRingingAlarm = alarm
        presenter?.start(alarm)
    }
    
    private func silence() {
        presenter?.stop()
        currentlyRingingAlarm = nil
    }
    
    public func dismissCurrentlyRinging() {
        guard let ringing = currentlyRingingAlarm else { return }
        silence()
        let wasTimer = ringing.isTimer
        let dismissed = finish(ringing.id, at: clock())
        save()
        if let dismissed {
            sync?.localChange(wasTimer ? .deleteAlarm : .remoteDismiss, alarm: dismissed)
        }
        checkAlarms()
    }
    
    public func snoozeCurrentlyRinging() {
        guard let ringing = currentlyRingingAlarm, ringing.snoozeEnabled else { return }
        silence()
        if let index = alarms.firstIndex(where: { $0.id == ringing.id }) {
            let now = clock()
            alarms[index].isSnoozed = true
            alarms[index].snoozeUntil = now.addingTimeInterval(Double(ringing.snoozeMinutes) * 60)
            alarms[index].snoozeCount += 1
            alarms[index].updatedAt = now
            save()
            sync?.localChange(.remoteSnooze, alarm: alarms[index])
        }
        checkAlarms()
    }
    
    /// Puts an alarm to rest after it rang: timers go away, one-time alarms turn off, the rest wait
    /// for their next day. Returns its final state.
    @discardableResult
    private func finish(_ id: UUID, at now: Date) -> AlarmItem? {
        guard let index = alarms.firstIndex(where: { $0.id == id }) else { return nil }
        alarms[index].isSnoozed = false
        alarms[index].snoozeUntil = nil
        alarms[index].snoozeCount = 0
        alarms[index].updatedAt = now
        if alarms[index].repeatDays.isEmpty {
            alarms[index].isEnabled = false
        }
        let result = alarms[index]
        if result.isTimer {
            alarms.remove(at: index)
            markDeleted(id, at: now)
        }
        return result
    }
    
    // MARK: - Editing
    
    public func addAlarm(_ alarm: AlarmItem) {
        var alarm = alarm
        alarm.updatedAt = clock()
        if deletedAlarmIds.removeValue(forKey: alarm.id.uuidString) != nil {
            persistence.saveDeletedIds(deletedAlarmIds)
        }
        alarms.append(alarm)
        commit(.upsertAlarm, alarm)
    }
    
    /// Starts a one-off timer that goes off exactly `minutes` from now.
    public func addTimer(title: String, description: String, minutes: Int) {
        let fireDate = clock().addingTimeInterval(Double(minutes) * 60)
        let time = Calendar.current.dateComponents([.hour, .minute], from: fireDate)
        addAlarm(AlarmItem(
            title: title,
            description: description,
            hour: time.hour ?? 0,
            minute: time.minute ?? 0,
            snoozeMinutes: 5,
            fireDate: fireDate
        ))
    }
    
    /// Saves what the user edited. Whether the alarm rang or was snoozed while the editor was open
    /// is kept, unless its time changed.
    public func saveEdits(_ edited: AlarmItem) {
        var alarm = edited
        alarm.isEnabled = true
        guard let current = alarms.first(where: { $0.id == edited.id }) else {
            // It went away in the meantime; saving brings it back as a regular alarm.
            alarm.fireDate = nil
            alarm.isSnoozed = false
            alarm.snoozeUntil = nil
            alarm.snoozeCount = 0
            return addAlarm(alarm)
        }
        let sameTime = (edited.hour, edited.minute) == (current.hour, current.minute) && edited.repeatDays == current.repeatDays
        alarm.isSnoozed = sameTime && current.isSnoozed
        alarm.snoozeUntil = sameTime ? current.snoozeUntil : nil
        alarm.snoozeCount = sameTime ? current.snoozeCount : 0
        alarm.fireDate = sameTime ? current.fireDate : nil
        alarm.lastTriggeredDate = current.lastTriggeredDate
        updateAlarm(alarm)
    }
    
    public func updateAlarm(_ alarm: AlarmItem) {
        guard let index = alarms.firstIndex(where: { $0.id == alarm.id }) else { return }
        var alarm = alarm
        alarm.updatedAt = clock()
        alarms[index] = alarm
        commit(.upsertAlarm, alarm)
    }
    
    public func duplicateAlarm(id: UUID) {
        guard var copy = alarms.first(where: { $0.id == id }) else { return }
        copy.id = UUID()
        copy.title += " (Copy)"
        copy.isSnoozed = false
        copy.snoozeUntil = nil
        copy.snoozeCount = 0
        copy.lastTriggeredDate = nil
        addAlarm(copy)
    }
    
    public func toggleAlarm(id: UUID) {
        guard var alarm = alarms.first(where: { $0.id == id }) else { return }
        if alarm.isTimer { return deleteAlarm(id: id) }
        alarm.isEnabled.toggle()
        alarm.isSnoozed = false
        alarm.snoozeUntil = nil
        alarm.snoozeCount = 0
        updateAlarm(alarm)
    }
    
    public func deleteAlarm(id: UUID) {
        guard let alarm = alarms.first(where: { $0.id == id }) else { return }
        alarms.removeAll { $0.id == id }
        markDeleted(id, at: clock())
        commit(.deleteAlarm, alarm)
    }
    
    private func commit(_ action: SyncAction, _ alarm: AlarmItem) {
        sortAlarms()
        save()
        sync?.localChange(action, alarm: alarm)
        checkAlarms()
    }
    
    private func markDeleted(_ id: UUID, at date: Date) {
        deletedAlarmIds[id.uuidString] = date.timeIntervalSince1970
        persistence.saveDeletedIds(deletedAlarmIds)
    }
    
    private func sortAlarms() {
        alarms.sort { ($0.hour, $0.minute, $0.title) < ($1.hour, $1.minute, $1.title) }
    }
    
    // MARK: - Remote changes
    
    /// Merges another device's complete list; the most recent edit of each alarm wins.
    /// - Returns: whether this Mac has something the other side doesn't know about yet.
    @discardableResult
    public func mergeRemoteAlarms(_ remote: [AlarmItem], deletedIds: [String: TimeInterval] = [:]) -> Bool {
        let remoteById = Dictionary(remote.map { ($0.id, $0) }) { $0.safeUpdatedAt > $1.safeUpdatedAt ? $0 : $1 }
        // Compared against what the other side sent, before taking its changes in.
        let localAhead = alarms.contains { local in
            let seen = remoteById[local.id]?.safeUpdatedAt ?? deletedIds[local.id.uuidString].map(Date.init(timeIntervalSince1970:))
            return seen.map { local.safeUpdatedAt > $0 } ?? true
        } || deletedAlarmIds.contains { id, date in
            guard let uuid = UUID(uuidString: id), let theirs = remoteById[uuid] else { return false }
            return date >= theirs.safeUpdatedAt.timeIntervalSince1970
        }
        
        applyRemote(Array(remoteById.values), deletedIds: deletedIds)
        return localAhead
    }
    
    /// Applies individual changes announced by another device, without echoing them back.
    public func applyRemote(_ changes: [AlarmItem], deletedIds: [String: TimeInterval] = [:]) {
        let tombstones = deletedAlarmIds.merging(deletedIds) { max($0, $1) }
        if tombstones != deletedAlarmIds {
            deletedAlarmIds = tombstones
            persistence.saveDeletedIds(tombstones)
        }
        func isDeleted(_ alarm: AlarmItem) -> Bool {
            tombstones[alarm.id.uuidString].map { $0 >= alarm.safeUpdatedAt.timeIntervalSince1970 } ?? false
        }
        
        var merged = alarms.filter { !isDeleted($0) }
        for var change in changes where !isDeleted(change) {
            if let index = merged.firstIndex(where: { $0.id == change.id }) {
                if change.safeUpdatedAt > merged[index].safeUpdatedAt {
                    merged[index] = change.adoptingNewerSettings(from: merged[index])
                }
            } else {
                change.lacksNewerSettings = false
                merged.append(change)
            }
        }
        guard merged != alarms else { return }
        alarms = merged
        sortAlarms()
        save()
        
        if let ringing = currentlyRingingAlarm, wasHandledElsewhere(ringing) { silence() }
        checkAlarms()
    }
    
    /// Whether the alarm ringing here was dismissed, snoozed, disabled or deleted on another device.
    private func wasHandledElsewhere(_ ringing: AlarmItem) -> Bool {
        guard let current = alarms.first(where: { $0.id == ringing.id }), current.isEnabled, !current.isSnoozed else { return true }
        guard current.safeUpdatedAt > ringing.safeUpdatedAt,
              let there = current.lastTriggeredDate, let here = ringing.lastTriggeredDate else { return false }
        // It rang there for this same occurrence; a plain edit carries an older trigger date.
        return abs(there.timeIntervalSince(here)) <= AlarmSchedule.lateTolerance
    }
    
    // MARK: - Next upcoming alarm
    
    public var nextUpcomingAlarm: (alarm: AlarmItem, triggerDate: Date)? {
        let now = clock()
        return alarms
            .compactMap { alarm in AlarmSchedule.nextDate(for: alarm, after: now).map { (alarm, $0) } }
            .min { $0.1 < $1.1 }
    }
    
    // MARK: - Persistence
    
    private func load() {
        deletedAlarmIds = persistence.loadDeletedIds()
        switch persistence.loadAlarms(deletedIds: deletedAlarmIds) {
        case .loaded(let saved):
            alarms = saved
            sortAlarms()
            save()
        case .firstLaunch:
            alarms = Self.starterAlarms
            // They start with the next occurrence, however close today's is.
            for index in alarms.indices { alarms[index].lastTriggeredDate = clock() }
            save()
        case .unreadable:
            // Leave the file alone; it is only replaced once the user changes something.
            alarms = []
        }
    }
    
    private func save() {
        persistence.save(alarms)
    }
    
    /// Same ids and an ancient date on every device, so syncing doesn't multiply them or undo edits.
    private static let starterAlarms = [
        AlarmItem(
            id: UUID(uuidString: "00000000-0000-4000-8000-000000000001")!,
            title: "Morning Wake Up",
            description: "Rise and shine! Time to conquer the day with high energy!",
            hour: 7,
            minute: 30,
            repeatDays: [2, 3, 4, 5, 6],
            updatedAt: Date(timeIntervalSince1970: 0)
        ),
        AlarmItem(
            id: UUID(uuidString: "00000000-0000-4000-8000-000000000002")!,
            title: "Midday Reset & Hydration",
            description: "Step away from screens, drink a tall glass of cold water, and stretch your body!",
            hour: 13,
            minute: 0,
            repeatDays: [2, 3, 4, 5, 6],
            isEnabled: false,
            soundType: .harmoniousWake,
            snoozeMinutes: 5,
            updatedAt: Date(timeIntervalSince1970: 0)
        ),
    ]
}
