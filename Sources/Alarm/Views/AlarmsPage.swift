import SwiftUI

struct AlarmsPage: View {
    @ObservedObject private var store = AlarmStore.shared
    @ObservedObject private var router = AppRouter.shared
    
    private var alarms: [AlarmItem] { store.alarms.filter { !$0.isTimer } }
    
    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                NextAlarmBanner()
                if alarms.isEmpty {
                    ContentUnavailableView {
                        Label("No Alarms", systemImage: "alarm")
                    } description: {
                        Text("An alarm takes over the whole screen and reads its description out loud until you deal with it.")
                    } actions: {
                        Button("Create an Alarm") { router.newAlarm() }
                            .buttonStyle(.borderedProminent)
                    }
                    .padding(.top, 24)
                } else {
                    VStack(spacing: 0) {
                        ForEach(alarms) { alarm in
                            if alarm.id != alarms.first?.id { Divider().padding(.leading, 20) }
                            AlarmRow(alarm: alarm)
                        }
                    }
                    .panel()
                }
            }
            .padding(20)
        }
    }
}

/// What rings next. Redrawn once a minute, only while on screen.
private struct NextAlarmBanner: View {
    @ObservedObject private var store = AlarmStore.shared
    
    var body: some View {
        TimelineView(.everyMinute) { _ in
            HStack(alignment: .bottom) {
                if let next = store.nextUpcomingAlarm {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(next.alarm.title)
                            .font(.title3.weight(.semibold))
                            .lineLimit(1)
                        Text(next.triggerDate.formatted(date: .omitted, time: .shortened))
                            .font(.system(size: 64, weight: .bold))
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("Rings \(Countdown.text(until: next.triggerDate))")
                            .font(.title3.weight(.semibold))
                        Text(next.triggerDate.formatted(.dateTime.weekday(.wide).day().month().locale(.app)))
                    }
                    .padding(.bottom, 12)
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Nothing scheduled")
                            .font(.system(size: 34, weight: .bold))
                        Text("Turn an alarm on or create a new one.")
                            .font(.title3)
                    }
                    Spacer()
                }
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 24)
        .padding(.vertical, 20)
        .frame(maxWidth: .infinity, minHeight: 136)
        .background(BrandField())
        .clipShape(.rect(cornerRadius: 18))
        .accessibilityElement(children: .combine)
    }
}

private struct AlarmRow: View {
    let alarm: AlarmItem
    @State private var isHovering = false
    private let store = AlarmStore.shared
    private let router = AppRouter.shared
    
    var body: some View {
        HStack(spacing: 20) {
            Button { router.edit(alarm) } label: {
                HStack(spacing: 20) {
                    Text(alarm.formattedTime)
                        .font(.system(size: 30, weight: .semibold))
                        .monospacedDigit()
                        .frame(minWidth: 120, alignment: .leading)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(alarm.title)
                            .font(.headline)
                            .lineLimit(1)
                        Text(details)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .foregroundStyle(alarm.isEnabled ? .primary : .secondary)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .help("Edit this alarm")
            
            Menu {
                actions
            } label: {
                Image(systemName: "ellipsis")
                    .frame(width: 28, height: 28)
                    .contentShape(.rect)
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("More actions for \(alarm.title)")
            
            Toggle(alarm.title, isOn: Binding(get: { alarm.isEnabled }, set: { _ in store.toggleAlarm(id: alarm.id) }))
                .toggleStyle(.switch)
                .labelsHidden()
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .background(isHovering ? AnyShapeStyle(.quaternary.opacity(0.5)) : AnyShapeStyle(.clear))
        .onHover { isHovering = $0 }
        .contextMenu { actions }
    }
    
    @ViewBuilder private var actions: some View {
        Button("Edit…") { router.edit(alarm) }
        Button("Duplicate") { store.duplicateAlarm(id: alarm.id) }
        Divider()
        Button("Delete…", role: .destructive) { router.alarmToDelete = alarm }
    }
    
    private var details: String {
        var parts = [alarm.repeatDaysSummary]
        if alarm.isSnoozed, let until = alarm.snoozeUntil {
            parts = ["Snoozed until \(until.formatted(date: .omitted, time: .shortened))"]
        }
        parts.append(alarm.effectiveSoundDisplayName)
        switch alarm.challengeType {
        case .instantClick: break
        case .holdToDismiss: parts.append("Hold to stop")
        case .mathChallenge: parts.append(alarm.mathProblemCount == 1 ? "1 math problem" : "\(alarm.mathProblemCount) math problems")
        }
        if !alarm.snoozeEnabled { parts.append("No snooze") }
        return parts.joined(separator: " · ")
    }
}
