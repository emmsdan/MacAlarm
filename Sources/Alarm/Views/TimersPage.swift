import SwiftUI

struct TimersPage: View {
    @ObservedObject private var store = AlarmStore.shared
    @State private var customMinutes = 10
    
    private struct Preset: Identifiable {
        let title: String, message: String, minutes: Int, icon: String
        var id: String { title }
    }
    
    private let presets = [
        Preset(title: "Short Recharge", message: "Quick eye-rest, hydration, and mindful breathing", minutes: 5, icon: "cup.and.saucer"),
        Preset(title: "Power Nap", message: "Nap time is over. Get up and get moving!", minutes: 20, icon: "bed.double"),
        Preset(title: "Pomodoro Focus", message: "Time for a 5-minute break and stretch!", minutes: 25, icon: "timer"),
        Preset(title: "Deep Work Sprint", message: "Sprint complete! Stand up, stretch, and hydrate!", minutes: 45, icon: "brain.head.profile"),
    ]
    
    private var running: [AlarmItem] {
        store.alarms.filter(\.isTimer).sorted { ($0.fireDate ?? .distantFuture) < ($1.fireDate ?? .distantFuture) }
    }
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                ForEach(running) { timer in
                    runningTimer(timer)
                }
                
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 12)], spacing: 12) {
                    ForEach(presets) { preset in
                        Button { start(preset.title, preset.message, preset.minutes) } label: {
                            HStack(spacing: 14) {
                                Image(systemName: preset.icon)
                                    .font(.title2)
                                    .foregroundStyle(Color.brand)
                                    .frame(width: 32)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(preset.minutes) min").font(.title2.weight(.semibold)).monospacedDigit()
                                    Text(preset.title).foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(16)
                            .panel()
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .help("Start a \(preset.minutes)-minute timer")
                    }
                }
                
                HStack {
                    Text("Custom")
                    Spacer()
                    TextField("Minutes", value: $customMinutes, format: .number)
                        .labelsHidden()
                        .multilineTextAlignment(.trailing)
                        .frame(width: 56)
                    Stepper("Minutes", value: $customMinutes, in: 1...1439).labelsHidden()
                    Text("min").foregroundStyle(.secondary)
                    Button("Start") {
                        let minutes = min(1439, max(1, customMinutes))
                        customMinutes = minutes
                        start("\(minutes)-Minute Timer", "Time is up!", minutes)
                    }
                }
                .padding(16)
                .panel()
            }
            .padding(20)
        }
    }
    
    private func runningTimer(_ timer: AlarmItem) -> some View {
        let date = (timer.isSnoozed ? timer.snoozeUntil : timer.fireDate) ?? Date()
        return HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(timer.title).font(.title3.weight(.semibold))
                Text("\(timer.isSnoozed ? "Snoozed until" : "Rings at") \(date.formatted(date: .omitted, time: .shortened))")
            }
            Spacer()
            Text(timerInterval: min(Date(), date)...date)
                .font(.system(size: 40, weight: .bold))
                .monospacedDigit()
            Button("Cancel") { store.deleteAlarm(id: timer.id) }
                .buttonStyle(.bordered)
                .tint(.white)
                .padding(.leading, 12)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 24)
        .padding(.vertical, 18)
        .background(BrandField())
        .clipShape(.rect(cornerRadius: 18))
    }
    
    private func start(_ title: String, _ message: String, _ minutes: Int) {
        withAnimation { store.addTimer(title: title, description: message, minutes: minutes) }
    }
}
