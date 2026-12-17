import SwiftUI
import UniformTypeIdentifiers

struct AlarmEditView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var audio = AudioEngine.shared
    
    private static let weekdays = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
    
    private let original: AlarmItem?
    @State private var draft: AlarmItem
    @State private var time: Date
    @State private var voices: [VoiceOption] = []
    @State private var isChoosingFile = false
    @State private var audioError: String?
    
    /// - Parameter alarm: `nil` creates a new alarm.
    init(alarm: AlarmItem?) {
        original = alarm
        let calendar = Calendar.current
        let suggestion = calendar.dateComponents([.hour, .minute], from: Date().addingTimeInterval(15 * 60))
        let draft = alarm ?? AlarmItem(title: "", hour: suggestion.hour ?? 7, minute: suggestion.minute ?? 30)
        _draft = State(initialValue: draft)
        _time = State(initialValue: calendar.date(bySettingHour: draft.hour, minute: draft.minute, second: 0, of: Date()) ?? Date())
    }
    
    var body: some View {
        VStack(spacing: 0) {
            Form {
                basics
                soundSection
                voiceSection
                stopSection
            }
            .formStyle(.grouped)
            
            Divider()
            HStack {
                if original == nil { presetsMenu }
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Save", action: save)
                    .keyboardShortcut(.defaultAction)
            }
            .padding(16)
        }
        .frame(width: 520, height: 640)
        .tint(.brand)
        .task {
            audio.refreshCustomSounds()
            voices = await VoiceCatalog.load()
        }
        .onDisappear { audio.stopPreview() }
        .fileImporter(isPresented: $isChoosingFile, allowedContentTypes: [.audio]) { result in
            importSound(result)
        }
    }
    
    // MARK: - Sections
    
    private var basics: some View {
        Section {
            DatePicker("Time", selection: $time, displayedComponents: .hourAndMinute)
                .font(.title2.weight(.semibold))
            TextField("Title", text: $draft.title, prompt: Text("Wake up"))
            TextField("Description", text: $draft.description, prompt: Text("Shown full screen and read out loud"), axis: .vertical)
                .lineLimit(1...3)
            LabeledContent("Repeat") {
                HStack(spacing: 6) {
                    ForEach(1...7, id: \.self) { day in
                        dayButton(day)
                    }
                }
            }
        } footer: {
            Text(draft.repeatDays.isEmpty ? "Rings once, then turns off." : draft.repeatDaysSummary)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
    
    private func dayButton(_ day: Int) -> some View {
        let isOn = draft.repeatDays.contains(day)
        return Button {
            draft.repeatDays = isOn ? draft.repeatDays.filter { $0 != day } : (draft.repeatDays + [day]).sorted()
        } label: {
            Text(Self.weekdays[day - 1].prefix(1))
                .font(.callout.weight(.semibold))
                .frame(width: 30, height: 30)
                .foregroundStyle(isOn ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                .background(isOn ? AnyShapeStyle(Color.brand) : AnyShapeStyle(.quaternary), in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Self.weekdays[day - 1])
        .help(Self.weekdays[day - 1])
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
    
    private var soundSection: some View {
        Section("Sound") {
            Picker("Ringtone", selection: $draft.soundType) {
                ForEach(SoundType.allCases) { Text($0.displayName).tag($0) }
            }
            if draft.soundType == .customAudio {
                Picker("Audio file", selection: customSound) {
                    Text("None").tag("")
                    ForEach(selectableSounds) { Text($0.name).tag($0.path) }
                }
                if let audioError {
                    Text(audioError).foregroundStyle(.red)
                }
            }
            HStack {
                Button("Play") { audio.previewSound(draft.soundType, customPath: draft.customSoundPath) }
                    .disabled(draft.soundType == .customAudio && draft.customSoundPath == nil)
                if draft.soundType == .customAudio {
                    Button("Add Audio File…") { isChoosingFile = true }
                }
            }
            Toggle(isOn: $draft.volumeBlast) {
                Text("Ring at full volume")
                Text("Holds the Mac at 100% until the alarm stops, then restores your volume.")
            }
        }
    }
    
    private var customSound: Binding<String> {
        Binding {
            draft.customSoundPath ?? ""
        } set: { path in
            draft.customSoundPath = path.isEmpty ? nil : path
            draft.customSoundName = audio.customSounds.first { $0.path == path }?.name
        }
    }
    
    /// Includes the current file even if it's gone, so the picker can still show it.
    private var selectableSounds: [CustomSoundFile] {
        guard let path = draft.customSoundPath, !audio.customSounds.contains(where: { $0.path == path }) else { return audio.customSounds }
        return audio.customSounds + [CustomSoundFile(name: "\(draft.effectiveSoundDisplayName) (missing)", path: path)]
    }
    
    private var voiceSection: some View {
        Section("Voice") {
            Toggle("Read the alarm out loud", isOn: $draft.singVoiceEnabled)
            if draft.singVoiceEnabled {
                Picker("Voice", selection: voice) {
                    Text("System default").tag("")
                    ForEach(voiceGroups, id: \.name) { group in
                        Section(group.name) {
                            ForEach(group.voices) { Text($0.displayLabel).tag($0.id) }
                        }
                    }
                }
                Slider(value: $draft.voicePitch, in: 0.75...1.35) { Text("Pitch") }
                Slider(value: $draft.voiceRate, in: 0.35...0.65) { Text("Speed") }
                Toggle(isOn: $draft.sarcasticSnoozeEnabled) {
                    Text("Get sarcastic when I’m late")
                    Text("After repeated snoozes, or five minutes past the time.")
                }
                HStack {
                    Button("Preview Voice") { audio.previewAnnouncement(for: withTime(draft)) }
                    if draft.sarcasticSnoozeEnabled {
                        Button("Preview Sarcasm") { audio.previewAnnouncement(for: withTime(draft), roast: true) }
                    }
                }
            }
        }
    }
    
    private var voice: Binding<String> {
        Binding { draft.voiceIdentifier ?? "" } set: { draft.voiceIdentifier = $0.isEmpty ? nil : $0 }
    }
    
    private var voiceGroups: [(name: String, voices: [VoiceOption])] {
        var groups: [(name: String, voices: [VoiceOption])] = ["Female", "Male", "Natural", "Musical / Novelty"].compactMap { gender in
            let matching = voices.filter { $0.gender == gender }
            return matching.isEmpty ? nil : (gender, matching)
        }
        // Until the list loads, or if the voice isn't installed here, keep the selection valid.
        if let id = draft.voiceIdentifier, !voices.contains(where: { $0.id == id }) {
            groups.append(("Current", [VoiceOption(id: id, name: "Current voice", language: "", regionLabel: "not installed", gender: "Custom", isQualityEnhanced: false)]))
        }
        return groups
    }
    
    private var stopSection: some View {
        Section("Stopping the alarm") {
            Picker("To stop it", selection: $draft.challengeType) {
                Text("Click a button").tag(ChallengeType.instantClick)
                Text("Hold a button for 3 seconds").tag(ChallengeType.holdToDismiss)
                Text("Solve math problems").tag(ChallengeType.mathChallenge)
            }
            if draft.challengeType == .mathChallenge {
                Picker("Difficulty", selection: $draft.mathDifficulty) {
                    ForEach(MathDifficulty.allCases) { Text($0.displayName).tag($0) }
                }
                Stepper(value: $draft.mathProblemCount, in: 1...10) {
                    LabeledContent("Problems in a row", value: "\(draft.mathProblemCount)")
                }
            }
            Toggle("Allow snoozing", isOn: $draft.snoozeEnabled)
            if draft.snoozeEnabled {
                Stepper(value: $draft.snoozeMinutes, in: 1...60) {
                    LabeledContent("Snooze for", value: "\(draft.snoozeMinutes) min")
                }
            }
        }
    }
    
    // MARK: - Presets
    
    private var presetsMenu: some View {
        Menu("Start From…") {
            Button("Morning Wake-Up") {
                apply(7, 30, "Morning Wake Up", "Rise and shine! Time to conquer the day with high energy!", .digitalBeep, [2, 3, 4, 5, 6])
            }
            Button("Deep Focus Sprint") {
                apply(11, 0, "Deep Focus Sprint Complete", "Great focus session! Stand up, stretch, and rest your eyes.", .harmoniousWake, [2, 3, 4, 5, 6])
            }
            Button("Heavy Sleeper") {
                apply(6, 30, "Wake Up Right Now!", "Get out of bed immediately! Solve the problems to turn this off!", .emergencySiren, Array(1...7))
                draft.challengeType = .mathChallenge
                draft.mathDifficulty = .hard
                draft.mathProblemCount = 3
                draft.snoozeEnabled = false
            }
            Button("Daily Medicine") {
                apply(9, 0, "Take Daily Medication", "Time to take your vitamins and prescribed medication.", .twinBell, Array(1...7))
            }
        }
        .fixedSize()
    }
    
    private func apply(_ hour: Int, _ minute: Int, _ title: String, _ description: String, _ sound: SoundType, _ days: [Int]) {
        draft = AlarmItem(id: draft.id, title: title, description: description, hour: hour, minute: minute, repeatDays: days, soundType: sound)
        time = Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: Date()) ?? time
    }
    
    // MARK: - Saving
    
    private func withTime(_ alarm: AlarmItem) -> AlarmItem {
        var alarm = alarm
        let parts = Calendar.current.dateComponents([.hour, .minute], from: time)
        alarm.hour = parts.hour ?? alarm.hour
        alarm.minute = parts.minute ?? alarm.minute
        return alarm
    }
    
    private func save() {
        var alarm = withTime(draft)
        alarm.title = alarm.title.trimmingCharacters(in: .whitespaces)
        if alarm.title.isEmpty { alarm.title = "Alarm" }
        alarm.description = alarm.description.trimmingCharacters(in: .whitespacesAndNewlines)
        if alarm.soundType == .customAudio, alarm.customSoundPath == nil { alarm.soundType = .digitalBeep }
        alarm.isEnabled = true
        
        if let original {
            // A new time or schedule replaces a pending snooze, and turns a timer into an alarm.
            if (alarm.hour, alarm.minute) != (original.hour, original.minute) || alarm.repeatDays != original.repeatDays {
                alarm.isSnoozed = false
                alarm.snoozeUntil = nil
                alarm.snoozeCount = 0
                alarm.fireDate = nil
            }
            AlarmStore.shared.updateAlarm(alarm)
        } else {
            AlarmStore.shared.addAlarm(alarm)
        }
        dismiss()
    }
    
    private func importSound(_ result: Result<URL, any Error>) {
        do {
            let file = try audio.importCustomSound(from: result.get())
            draft.customSoundPath = file.path
            draft.customSoundName = file.name
            audioError = nil
            audio.previewSound(.customAudio, customPath: file.path)
        } catch {
            audioError = "That file can’t be played: \(error.localizedDescription)"
        }
    }
}
