import SwiftUI
import AppKit
import UniformTypeIdentifiers

public struct AlarmEditView: View {
    @Environment(\.dismiss) private var dismiss
    
    public var alarmToEdit: AlarmItem?
    public var onSave: (AlarmItem) -> Void
    
    @State private var title: String = ""
    @State private var description: String = ""
    @State private var selectedDate: Date = Date()
    @State private var repeatDays: Set<Int> = []
    @State private var soundType: SoundType = .digitalBeep
    @State private var customSoundPath: String = ""
    @State private var customSoundName: String = ""
    @State private var customAudioError: String? = nil
    @State private var singVoiceEnabled: Bool = true
    @State private var sarcasticSnoozeEnabled: Bool = true
    @State private var voiceIdentifier: String = ""
    @State private var voiceGenderFilter: String = "All"
    @State private var voiceRate: Float = 0.50
    @State private var voicePitch: Float = 1.0
    @State private var volumeBlast: Bool = true
    @State private var challengeType: ChallengeType = .instantClick
    @State private var snoozeMinutes: Int = 9
    @State private var availableVoices: [VoiceOption] = AudioEngine.availableVoiceOptions()
    
    @ObservedObject private var audioEngine = AudioEngine.shared
    
    private let weekdays = [
        (1, "Sun"), (2, "Mon"), (3, "Tue"), (4, "Wed"),
        (5, "Thu"), (6, "Fri"), (7, "Sat")
    ]
    
    public init(alarmToEdit: AlarmItem? = nil, onSave: @escaping (AlarmItem) -> Void) {
        self.alarmToEdit = alarmToEdit
        self.onSave = onSave
    }
    
    public var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text(alarmToEdit == nil ? "New Alarm" : "Edit Alarm")
                    .font(.system(size: 20, weight: .bold))
                
                Spacer()
                
                Button("Cancel") {
                    audioEngine.stopRinging()
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
                
                Button("Save") {
                    saveAlarm()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .tint(.red)
            }
            .padding()
            .background(Color(NSColor.windowBackgroundColor))
            
            Divider()
            
            ScrollView {
                VStack(spacing: 24) {
                    // Quick Preset Templates (if new alarm)
                    if alarmToEdit == nil {
                        presetsSection
                    }
                    
                    // Time Picker Section
                    timePickerSection
                    
                    // Title & Description Section
                    titleAndDescriptionSection
                    
                    // Repeat Days Section
                    repeatDaysSection
                    
                    // Sound & Voice Section (Rings & Sings Loud!)
                    soundAndVoiceSection
                    
                    // Dismiss Challenge & Snooze Section
                    challengeAndSnoozeSection
                }
                .padding(24)
            }
        }
        .frame(width: 540, height: 680)
        .onAppear {
            setupInitialValues()
        }
    }
    
    // MARK: - Sections
    
    private var presetsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Quick Presets")
                .font(.headline)
            
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    presetChip(
                        name: "🌅 Morning Wake-Up",
                        hour: 7, minute: 30,
                        title: "Morning Wake Up",
                        desc: "Rise and shine! Time to conquer the day with high energy!",
                        sound: .digitalBeep,
                        days: [2, 3, 4, 5, 6],
                        challenge: .instantClick
                    )
                    presetChip(
                        name: "⚡ Deep Focus Sprint",
                        hour: 11, minute: 0,
                        title: "Deep Focus Sprint Complete",
                        desc: "Great focus session! Stand up, stretch, and rest your eyes.",
                        sound: .harmoniousWake,
                        days: [2, 3, 4, 5, 6],
                        challenge: .instantClick
                    )
                    presetChip(
                        name: "🔥 Heavy Sleeper",
                        hour: 6, minute: 30,
                        title: "Wake Up Right Now!",
                        desc: "Get out of bed immediately! Solve the puzzle to turn this off!",
                        sound: .emergencySiren,
                        days: [1, 2, 3, 4, 5, 6, 7],
                        challenge: .mathChallenge
                    )
                    presetChip(
                        name: "💊 Daily Medicine",
                        hour: 9, minute: 0,
                        title: "Take Daily Medication",
                        desc: "Time to take your vitamins and prescribed medication.",
                        sound: .twinBell,
                        days: [1, 2, 3, 4, 5, 6, 7],
                        challenge: .instantClick
                    )
                }
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(NSColor.controlBackgroundColor))
        )
    }
    
    private func presetChip(name: String, hour: Int, minute: Int, title: String, desc: String, sound: SoundType, days: [Int], challenge: ChallengeType) -> some View {
        Button(action: {
            self.title = title
            self.description = desc
            self.soundType = sound
            self.repeatDays = Set(days)
            self.challengeType = challenge
            var comps = DateComponents()
            comps.hour = hour
            comps.minute = minute
            if let date = Calendar.current.date(from: comps) {
                self.selectedDate = date
            }
        }) {
            Text(name)
                .font(.system(size: 12, weight: .semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color(NSColor.quaternaryLabelColor).opacity(0.6))
                )
                .foregroundColor(.primary)
        }
        .buttonStyle(.plain)
    }
    
    private var timePickerSection: some View {
        VStack(spacing: 8) {
            Text("Alarm Time")
                .font(.headline)
            
            DatePicker(
                "",
                selection: $selectedDate,
                displayedComponents: .hourAndMinute
            )
            .datePickerStyle(.stepperField)
            .labelsHidden()
            .font(.system(size: 28, weight: .bold, design: .rounded))
            .padding(.vertical, 4)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(NSColor.controlBackgroundColor))
        )
    }
    
    private var titleAndDescriptionSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Alarm Details")
                .font(.headline)
            
            VStack(alignment: .leading, spacing: 6) {
                Text("Label / Title")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                TextField("e.g. Wake Up & Exercise", text: $title)
                    .textFieldStyle(.roundedBorder)
            }
            
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Description (Shown fullscreen & spoken aloud)")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    Spacer()
                    if singVoiceEnabled {
                        Text("🗣️ Will be spoken")
                            .font(.caption)
                            .foregroundColor(.red)
                    }
                }
                
                TextField("e.g. Get out of bed, drink water, and conquer your goals!", text: $description)
                    .textFieldStyle(.roundedBorder)
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(NSColor.controlBackgroundColor))
        )
    }
    
    private var repeatDaysSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Repeat Schedule")
                    .font(.headline)
                Spacer()
                // Quick preset buttons
                Button("Weekdays") {
                    repeatDays = [2, 3, 4, 5, 6]
                }
                .buttonStyle(.borderless)
                .font(.caption)
                
                Button("Daily") {
                    repeatDays = [1, 2, 3, 4, 5, 6, 7]
                }
                .buttonStyle(.borderless)
                .font(.caption)
                
                Button("Once") {
                    repeatDays = []
                }
                .buttonStyle(.borderless)
                .font(.caption)
            }
            
            HStack(spacing: 8) {
                ForEach(weekdays, id: \.0) { day in
                    let isSelected = repeatDays.contains(day.0)
                    Button(action: {
                        if isSelected {
                            repeatDays.remove(day.0)
                        } else {
                            repeatDays.insert(day.0)
                        }
                    }) {
                        Text(day.1)
                            .font(.system(size: 13, weight: isSelected ? .bold : .medium))
                            .frame(maxWidth: .infinity, minHeight: 36)
                            .background(
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(isSelected ? Color.red : Color(NSColor.quaternaryLabelColor))
                            )
                            .foregroundColor(isSelected ? .white : .primary)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(NSColor.controlBackgroundColor))
        )
    }
    
    private var filteredVoices: [VoiceOption] {
        switch voiceGenderFilter {
        case "Male":
            let m = availableVoices.filter { $0.gender == "Male" }
            return m.isEmpty ? availableVoices : m
        case "Female":
            let f = availableVoices.filter { $0.gender == "Female" }
            return f.isEmpty ? availableVoices : f
        case "Musical":
            let n = availableVoices.filter { $0.gender == "Musical / Novelty" }
            return n.isEmpty ? availableVoices : n
        default:
            return availableVoices
        }
    }
    
    private var soundAndVoiceSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Audio & Singing Engine")
                .font(.headline)
            
            // Sound Type Picker & Custom Audio
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Ringtone Sound")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    Spacer()
                    Button(action: {
                        chooseCustomAudioFile()
                    }) {
                        Label("Add Custom Audio...", systemImage: "folder.badge.plus")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                
                HStack(spacing: 12) {
                    Picker("", selection: $soundType) {
                        ForEach(SoundType.allCases) { sound in
                            Text(sound.displayName).tag(sound)
                        }
                    }
                    .pickerStyle(.menu)
                    
                    Button(action: {
                        audioEngine.previewSound(
                            soundType,
                            customSoundPath: customSoundPath.isEmpty ? nil : customSoundPath
                        )
                    }) {
                        Label("Preview", systemImage: "play.fill")
                    }
                    .buttonStyle(.bordered)
                }
                
                if soundType == .customAudio {
                    VStack(alignment: .leading, spacing: 8) {
                        if !audioEngine.customSounds.isEmpty {
                            HStack(spacing: 8) {
                                Text("Saved Audio:")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                Picker("", selection: Binding(
                                    get: { customSoundPath },
                                    set: { newPath in
                                        customSoundPath = newPath
                                        if let match = audioEngine.customSounds.first(where: { $0.path == newPath }) {
                                            customSoundName = match.name
                                        } else {
                                            customSoundName = URL(fileURLWithPath: newPath).lastPathComponent
                                        }
                                    }
                                )) {
                                    if customSoundPath.isEmpty {
                                        Text("Select a file...").tag("")
                                    }
                                    ForEach(audioEngine.customSounds) { file in
                                        Text(file.name).tag(file.path)
                                    }
                                }
                                .pickerStyle(.menu)
                                
                                Button("Browse...") {
                                    chooseCustomAudioFile()
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }
                        } else {
                            HStack(spacing: 10) {
                                Image(systemName: "music.quarternote.3")
                                    .foregroundColor(.red)
                                Text(customSoundName.isEmpty ? "No custom audio file selected yet" : customSoundName)
                                    .font(.caption.weight(.medium))
                                    .foregroundColor(customSoundName.isEmpty ? .secondary : .primary)
                                Spacer()
                                Button("Choose Audio File...") {
                                    chooseCustomAudioFile()
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(.red)
                                .controlSize(.small)
                            }
                        }
                        
                        if !customSoundName.isEmpty {
                            HStack(spacing: 6) {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundColor(.green)
                                    .font(.caption)
                                Text("Active file: \(customSoundName)")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                    .lineLimit(1)
                            }
                        }
                        
                        if let err = customAudioError {
                            Text(err)
                                .font(.caption)
                                .foregroundColor(.red)
                        }
                    }
                    .padding(10)
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill(Color(NSColor.windowBackgroundColor).opacity(0.6))
                    )
                }
            }
            
            Divider()
            
            // Sing Description Switch & Customizable Voice Controls
            VStack(alignment: .leading, spacing: 12) {
                Toggle(isOn: $singVoiceEnabled) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Sing / Announce Description Aloud")
                            .font(.body.weight(.medium))
                        Text("Reads out the current time, alarm title, and description using your chosen voice")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                .toggleStyle(.switch)
                
                if singVoiceEnabled {
                    VStack(alignment: .leading, spacing: 12) {
                        // Voice Category Filter (All / Male / Female / Musical)
                        HStack {
                            Text("Voice Style")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Spacer()
                            Picker("", selection: $voiceGenderFilter) {
                                Text("All").tag("All")
                                Text("Male").tag("Male")
                                Text("Female").tag("Female")
                                Text("Musical").tag("Musical")
                            }
                            .pickerStyle(.segmented)
                            .frame(width: 260)
                            .onChange(of: voiceGenderFilter) { _, _ in
                                let currentList = filteredVoices
                                if !currentList.contains(where: { $0.id == voiceIdentifier }),
                                   let first = currentList.first {
                                    voiceIdentifier = first.id
                                }
                            }
                        }
                        
                        // Specific Voice Picker
                        HStack(spacing: 8) {
                            Text("Speaker Voice")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Picker("", selection: $voiceIdentifier) {
                                Text("System Default (Natural)").tag("")
                                ForEach(filteredVoices) { voice in
                                    Text(voice.displayLabel).tag(voice.id)
                                }
                            }
                            .pickerStyle(.menu)
                        }
                        
                        // Pitch & Speed Sliders
                        HStack(spacing: 16) {
                            VStack(alignment: .leading, spacing: 2) {
                                HStack {
                                    Text("Pitch")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                    Spacer()
                                    Text(String(format: "%.2fx", voicePitch))
                                        .font(.caption.monospacedDigit())
                                        .foregroundColor(.secondary)
                                }
                                Slider(value: $voicePitch, in: 0.75...1.35, step: 0.05)
                            }
                            
                            VStack(alignment: .leading, spacing: 2) {
                                HStack {
                                    Text("Speed")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                    Spacer()
                                    Text(String(format: "%.2fx", voiceRate))
                                        .font(.caption.monospacedDigit())
                                        .foregroundColor(.secondary)
                                }
                                Slider(value: $voiceRate, in: 0.35...0.65, step: 0.02)
                            }
                            
                            Button("Reset") {
                                voicePitch = 1.0
                                voiceRate = 0.50
                            }
                            .buttonStyle(.borderless)
                            .font(.caption)
                        }
                        
                        Divider()
                        
                        Toggle(isOn: $sarcasticSnoozeEnabled) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Sarcastic Overdue Callouts")
                                    .font(.subheadline.weight(.medium))
                                Text("When snoozed repeatedly or 5+ mins overdue, picks a random sarcastic roast to call out laziness")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                        .toggleStyle(.switch)
                        
                        HStack(spacing: 10) {
                            Button(action: {
                                audioEngine.previewVoice(
                                    text: description.isEmpty ? title : description,
                                    voiceIdentifier: voiceIdentifier.isEmpty ? nil : voiceIdentifier,
                                    rate: voiceRate,
                                    pitch: voicePitch
                                )
                            }) {
                                Label("Preview Spoken Voice", systemImage: "waveform.badge.mic")
                            }
                            .buttonStyle(.bordered)
                            
                            if sarcasticSnoozeEnabled {
                                Button(action: {
                                    let formatter = DateFormatter()
                                    formatter.dateFormat = "h:mm a"
                                    let schedStr = formatter.string(from: selectedDate)
                                    audioEngine.previewSarcasticVoice(
                                        title: title,
                                        description: description,
                                        scheduledTime: schedStr,
                                        voiceIdentifier: voiceIdentifier.isEmpty ? nil : voiceIdentifier,
                                        rate: voiceRate,
                                        pitch: voicePitch
                                    )
                                }) {
                                    Label("Preview Sarcastic Roast", systemImage: "flame.fill")
                                }
                                .buttonStyle(.bordered)
                            }
                        }
                    }
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill(Color(NSColor.windowBackgroundColor).opacity(0.6))
                    )
                }
            }
            
            Divider()
            
            // Max Volume Blast Switch
            Toggle(isOn: $volumeBlast) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("100% Maximum Volume Blast")
                        .font(.body.weight(.medium))
                    Text("Automatically sets Mac system volume to 100% when ringing and restores after dismiss")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            .toggleStyle(.switch)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(NSColor.controlBackgroundColor))
        )
    }
    
    private func chooseCustomAudioFile() {
        customAudioError = nil
        let panel = NSOpenPanel()
        panel.title = "Choose Custom Alarm Audio"
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowedContentTypes = [.audio, .mp3, .wav, .aiff, .mpeg4Audio]
        
        if panel.runModal() == .OK, let url = panel.url {
            do {
                let imported = try audioEngine.importCustomSound(from: url)
                self.customSoundPath = imported.path
                self.customSoundName = imported.name
                self.soundType = .customAudio
                audioEngine.previewSound(.customAudio, customSoundPath: imported.path)
            } catch {
                self.customAudioError = "Could not load audio file: \(error.localizedDescription)"
            }
        }
    }
    
    private var challengeAndSnoozeSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Dismissal & Snooze")
                .font(.headline)
            
            // Challenge type
            VStack(alignment: .leading, spacing: 8) {
                Text("Wake-Up Dismiss Requirement")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                
                Picker("", selection: $challengeType) {
                    ForEach(ChallengeType.allCases) { item in
                        Text(item.displayName).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                
                Text(challengeType.descriptionText)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            
            Divider()
            
            // Snooze time
            HStack {
                Text("Snooze Duration")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                Spacer()
                Picker("", selection: $snoozeMinutes) {
                    Text("5 Minutes").tag(5)
                    Text("9 Minutes (Standard)").tag(9)
                    Text("15 Minutes").tag(15)
                    Text("20 Minutes").tag(20)
                }
                .frame(width: 180)
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(NSColor.controlBackgroundColor))
        )
    }
    
    // MARK: - Save Logic
    
    private func setupInitialValues() {
        audioEngine.refreshCustomSounds()
        availableVoices = AudioEngine.availableVoiceOptions()
        
        if let alarm = alarmToEdit {
            title = alarm.title
            description = alarm.description
            soundType = alarm.soundType
            customSoundPath = alarm.customSoundPath ?? ""
            customSoundName = alarm.customSoundName ?? (alarm.customSoundPath.map { URL(fileURLWithPath: $0).lastPathComponent } ?? "")
            singVoiceEnabled = alarm.singVoiceEnabled
            sarcasticSnoozeEnabled = alarm.sarcasticSnoozeEnabled
            voiceIdentifier = alarm.voiceIdentifier ?? ""
            voiceRate = alarm.voiceRate
            voicePitch = alarm.voicePitch
            volumeBlast = alarm.volumeBlast
            challengeType = alarm.challengeType
            snoozeMinutes = alarm.snoozeMinutes
            repeatDays = Set(alarm.repeatDays)
            
            var comps = DateComponents()
            comps.hour = alarm.hour
            comps.minute = alarm.minute
            if let date = Calendar.current.date(from: comps) {
                selectedDate = date
            }
        } else {
            // Default 15 minutes in the future for quick testing
            selectedDate = Calendar.current.date(byAdding: .minute, value: 15, to: Date()) ?? Date()
            if let firstCustom = audioEngine.customSounds.first {
                customSoundPath = firstCustom.path
                customSoundName = firstCustom.name
            }
        }
    }
    
    private func saveAlarm() {
        let calendar = Calendar.current
        let hour = calendar.component(.hour, from: selectedDate)
        let minute = calendar.component(.minute, from: selectedDate)
        
        let finalTitle = title.trimmingCharacters(in: .whitespaces).isEmpty ? "Alarm" : title.trimmingCharacters(in: .whitespaces)
        let resolvedSoundType: SoundType = (soundType == .customAudio && customSoundPath.isEmpty) ? .digitalBeep : soundType
        
        let newAlarm = AlarmItem(
            id: alarmToEdit?.id ?? UUID(),
            title: finalTitle,
            description: description.trimmingCharacters(in: .whitespaces),
            hour: hour,
            minute: minute,
            repeatDays: Array(repeatDays).sorted(),
            isEnabled: true,
            soundType: resolvedSoundType,
            customSoundPath: resolvedSoundType == .customAudio ? customSoundPath : nil,
            customSoundName: resolvedSoundType == .customAudio ? customSoundName : nil,
            singVoiceEnabled: singVoiceEnabled,
            voiceIdentifier: voiceIdentifier.isEmpty ? nil : voiceIdentifier,
            voiceRate: voiceRate,
            voicePitch: voicePitch,
            volumeBlast: volumeBlast,
            challengeType: challengeType,
            snoozeMinutes: snoozeMinutes,
            snoozeCount: alarmToEdit?.snoozeCount ?? 0,
            sarcasticSnoozeEnabled: sarcasticSnoozeEnabled
        )
        
        audioEngine.stopRinging()
        onSave(newAlarm)
        dismiss()
    }
}
