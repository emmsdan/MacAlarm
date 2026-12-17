import AppKit
import Combine

/// The menu bar icon. Its menu is filled in only at the moment it opens.
@MainActor
final class StatusBarController: NSObject, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let store = AlarmStore.shared
    private let sync = RedisSyncService.shared
    private let router = AppRouter.shared
    private var ringing: AnyCancellable?
    
    override init() {
        super.init()
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        statusItem.menu = menu
        ringing = store.$currentlyRingingAlarm
            .map { $0 != nil }
            .removeDuplicates()
            .sink { [weak self] in self?.updateIcon(isRinging: $0) }
    }
    
    private func updateIcon(isRinging: Bool) {
        statusItem.button?.image = NSImage(
            systemSymbolName: isRinging ? "bell.and.waves.left.and.right.fill" : "alarm.fill",
            accessibilityDescription: isRinging ? "Alarm ringing" : "MacAlarm Now"
        )
    }
    
    // MARK: - Menu
    
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        
        // While ringing, the alarm screen is the only way out: no shortcut around the challenge here.
        if let alarm = store.currentlyRingingAlarm {
            menu.addItem(label("Ringing: \(alarm.title)"))
            return
        }
        
        menu.addItem(label(nextAlarmSummary, icon: "clock"))
        menu.addItem(.separator())
        for alarm in store.alarms {
            menu.addItem(item(for: alarm))
        }
        if !store.alarms.isEmpty { menu.addItem(.separator()) }
        
        menu.addItem(action("New Alarm…", icon: "plus", key: "n") { [router] in
            router.showMainWindow()
            router.newAlarm()
        })
        if let syncLabel {
            menu.addItem(label(syncLabel, icon: "arrow.triangle.2.circlepath"))
            menu.addItem(action("Sync Now", key: "r") { [sync] in sync.syncNow() })
        }
        menu.addItem(.separator())
        menu.addItem(action("Open MacAlarm Now", key: "o") { [router] in router.showMainWindow() })
        menu.addItem(action("Quit MacAlarm Now", key: "q") { NSApp.terminate(nil) })
    }
    
    private var nextAlarmSummary: String {
        guard let next = store.nextUpcomingAlarm else { return "No alarms scheduled" }
        return "\(next.alarm.title) \(Countdown.text(until: next.triggerDate))"
    }
    
    private var syncLabel: String? {
        switch sync.status {
        case .off: return nil
        case .connecting: return "Connecting…"
        case .synced(let date): return "Synced at \(date.formatted(date: .omitted, time: .shortened))"
        case .failed: return "Sync unavailable, retrying"
        }
    }
    
    private func item(for alarm: AlarmItem) -> NSMenuItem {
        var title = "\(alarm.formattedTime)  \(alarm.title)"
        if alarm.isSnoozed, let until = alarm.snoozeUntil {
            title += " (snoozed until \(until.formatted(date: .omitted, time: .shortened)))"
        } else {
            title += " (\(alarm.repeatDaysSummary))"
        }
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.state = alarm.isEnabled ? .on : .off
        
        let submenu = NSMenu()
        submenu.autoenablesItems = false
        item.submenu = submenu
        if alarm.isTimer {
            submenu.addItem(action("Cancel Timer") { [store] in store.deleteAlarm(id: alarm.id) })
            return item
        }
        submenu.addItem(action(alarm.isEnabled ? "Turn Off" : "Turn On") { [store] in store.toggleAlarm(id: alarm.id) })
        submenu.addItem(action("Edit…") { [router] in
            router.showMainWindow()
            router.edit(alarm)
        })
        submenu.addItem(.separator())
        submenu.addItem(action("Delete…") { [router] in
            router.showMainWindow()
            router.alarmToDelete = alarm
        })
        return item
    }
    
    private func label(_ title: String, icon: String? = nil) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        item.image = icon.flatMap { NSImage(systemSymbolName: $0, accessibilityDescription: nil) }
        return item
    }
    
    private func action(_ title: String, icon: String? = nil, key: String = "", _ run: @escaping @MainActor () -> Void) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: #selector(runAction(_:)), keyEquivalent: key)
        item.target = self
        item.representedObject = run
        item.image = icon.flatMap { NSImage(systemSymbolName: $0, accessibilityDescription: nil) }
        return item
    }
    
    @objc private func runAction(_ sender: NSMenuItem) {
        (sender.representedObject as? @MainActor () -> Void)?()
    }
}
