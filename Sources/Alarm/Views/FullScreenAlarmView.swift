import SwiftUI

/// What covers the main display while an alarm rings.
struct FullScreenAlarmView: View {
    let alarm: AlarmItem
    private let store = AlarmStore.shared
    /// Off at first: whoever was typing in another app must not stop the alarm without seeing it.
    @State private var acceptsKeys = false
    
    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            Text(Date().formatted(.dateTime.weekday(.wide).day().month(.wide).locale(.app)))
                .font(.system(size: 24, weight: .medium))
            RingingClock(size: 168)
            Text(alarm.title)
                .font(.system(size: 44, weight: .bold))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .padding(.top, 8)
            if !alarm.description.isEmpty {
                Text(alarm.description)
                    .font(.system(size: 24))
                    .multilineTextAlignment(.center)
                    .lineLimit(4)
                    .frame(maxWidth: 760)
                    .padding(.top, 12)
            }
            LevelBars()
                .padding(.top, 36)
            Spacer()
            controls
                .padding(.bottom, 64)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            ZStack {
                BrandField()
                PulsingGlow()
            }
            .ignoresSafeArea()
        }
        .environment(\.colorScheme, .dark)
        .task {
            try? await Task.sleep(for: .seconds(2))
            acceptsKeys = true
        }
    }
    
    private var controls: some View {
        VStack(spacing: 20) {
            switch alarm.challengeType {
            case .instantClick:
                Button("Stop", action: store.dismissCurrentlyRinging)
                    .buttonStyle(AlarmButtonStyle(isPrimary: true))
                    .keyboardShortcut(acceptsKeys ? .defaultAction : nil)
            case .holdToDismiss:
                HoldToStopButton(onComplete: store.dismissCurrentlyRinging)
            case .mathChallenge:
                MathChallengeView(alarm: alarm, onSolved: store.dismissCurrentlyRinging)
            }
            if alarm.snoozeEnabled {
                Button("Snooze for \(alarm.snoozeMinutes) min", action: store.snoozeCurrentlyRinging)
                    .buttonStyle(AlarmButtonStyle(isPrimary: false))
                    .keyboardShortcut(acceptsKeys ? KeyboardShortcut(.space, modifiers: []) : nil)
                    .help("Space")
            }
        }
    }
}

/// Covers the other displays.
struct FullScreenSecondaryView: View {
    let alarm: AlarmItem
    
    var body: some View {
        VStack(spacing: 12) {
            RingingClock(size: 110)
            Text(alarm.title).font(.system(size: 32, weight: .bold))
            Text("Stop the alarm on your main display.").font(.title2)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(BrandField().overlay(.black.opacity(0.45)).ignoresSafeArea())
    }
}

private struct RingingClock: View {
    let size: CGFloat
    
    var body: some View {
        TimelineView(.everyMinute) { context in
            Text(context.date.formatted(date: .omitted, time: .shortened))
                .font(.system(size: size, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        }
    }
}

/// Bars that follow the ringtone. The level is read when a frame is drawn, so nothing else on
/// screen is touched.
private struct LevelBars: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let count = 28
    
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: reduceMotion)) { context in
            Canvas { canvas, size in
                let level = reduceMotion ? 0.4 : AudioEngine.shared.currentLevel()
                let time = context.date.timeIntervalSinceReferenceDate
                let step = size.width / Double(count)
                var bars = Path()
                for index in 0..<count {
                    let wave = 0.35 + 0.65 * abs(sin(Double(index) * 0.55 + time * 6))
                    let height = max(6, size.height * level * wave)
                    let bar = CGRect(x: Double(index) * step, y: (size.height - height) / 2, width: 6, height: height)
                    bars.addRoundedRect(in: bar, cornerSize: CGSize(width: 3, height: 3))
                }
                canvas.fill(bars, with: .color(.white.opacity(0.9)))
            }
        }
        .frame(width: 392, height: 64)
        .accessibilityHidden(true)
    }
}

private struct AlarmButtonStyle: ButtonStyle {
    let isPrimary: Bool
    
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: isPrimary ? 24 : 18, weight: .semibold))
            .foregroundStyle(isPrimary ? Color.brandDeep : .white)
            .frame(width: 320, height: isPrimary ? 72 : 52)
            .background(isPrimary ? .white : .white.opacity(0.16), in: .rect(cornerRadius: 16))
            .contentShape(.rect)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

private struct HoldToStopButton: View {
    let onComplete: () -> Void
    @State private var isHolding = false
    private let duration = 3.0
    
    var body: some View {
        Text(isHolding ? "Keep holding…" : "Hold for 3 seconds to stop")
            .font(.system(size: 22, weight: .semibold))
            .frame(width: 400, height: 72)
            .background(alignment: .leading) {
                Rectangle()
                    .fill(.white.opacity(0.4))
                    .scaleEffect(x: isHolding ? 1 : 0, anchor: .leading)
                    .animation(isHolding ? .linear(duration: duration) : .easeOut(duration: 0.2), value: isHolding)
            }
            .background(.white.opacity(0.16))
            .clipShape(.rect(cornerRadius: 16))
            .contentShape(.rect)
            .onLongPressGesture(minimumDuration: duration, maximumDistance: 60, perform: onComplete) { isHolding = $0 }
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(.default, onComplete)
    }
}

private struct MathChallengeView: View {
    let onSolved: () -> Void
    @State private var challenge: MathChallenge
    @State private var answer = ""
    @State private var isWrong = false
    @FocusState private var isFocused: Bool
    
    init(alarm: AlarmItem, onSolved: @escaping () -> Void) {
        self.onSolved = onSolved
        _challenge = State(initialValue: MathChallenge(required: alarm.mathProblemCount, difficulty: alarm.mathDifficulty))
    }
    
    var body: some View {
        VStack(spacing: 16) {
            HStack(spacing: 20) {
                Text("\(challenge.problem.text) =")
                    .font(.system(size: 40, weight: .bold))
                    .monospacedDigit()
                TextField("", text: $answer)
                    .accessibilityLabel("Answer")
                    .textFieldStyle(.plain)
                    .font(.system(size: 36, weight: .bold))
                    .monospacedDigit()
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Color.brandDeep)
                    .frame(width: 150, height: 64)
                    .background(.white, in: .rect(cornerRadius: 12))
                    .environment(\.colorScheme, .light)
                    .focused($isFocused)
                    .onSubmit(check)
                Button("Check", action: check)
                    .buttonStyle(.plain)
                    .font(.system(size: 20, weight: .semibold))
                    .frame(width: 110, height: 64)
                    .background(.white.opacity(0.16), in: .rect(cornerRadius: 12))
            }
            Text(hint)
                .font(.system(size: 18, weight: .medium))
        }
        .onAppear { isFocused = true }
    }
    
    private var hint: String {
        if isWrong { return challenge.required > 1 ? "Wrong answer. Starting over." : "Wrong answer. Try this one." }
        if challenge.required > 1 { return "\(challenge.solved) of \(challenge.required) solved" }
        return "Solve it to stop the alarm"
    }
    
    private func check() {
        let outcome = challenge.submit(answer)
        isFocused = true
        guard outcome != .ignored else { return }
        answer = ""
        isWrong = outcome == .wrong
        if outcome == .solved { onSolved() }
    }
}
