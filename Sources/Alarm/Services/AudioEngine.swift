@preconcurrency import AVFoundation

public struct CustomSoundFile: Identifiable, Equatable, Sendable {
    public var id: String { path }
    public let name: String
    public let path: String
}

/// Plays ringtones and speaks the announcements, both for ringing alarms and editor previews.
@MainActor
public final class AudioEngine: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    public static let shared = AudioEngine()
    
    @Published public private(set) var customSounds: [CustomSoundFile] = []
    
    private var ringingAlarm: AlarmItem?
    private var player: AVAudioPlayer?
    private var toneCache: [SoundType: Data] = [:]
    
    private let synthesizer = AVSpeechSynthesizer()
    private var announcementCount = 0
    private var announcements: Task<Void, Never>?
    private var previewEnd: Task<Void, Never>?
    
    private let systemVolume = SystemVolume()
    
    private static let toneVolumeWhileSpeaking: Float = 0.35
    
    override private init() {
        super.init()
        synthesizer.delegate = self
    }
    
    // MARK: - Ringing
    
    public func startRinging(for alarm: AlarmItem) {
        stopRinging()
        stopPreview()
        ringingAlarm = alarm
        
        if alarm.volumeBlast { systemVolume.startForcing() }
        play(alarm.soundType, customPath: alarm.customSoundPath, loops: -1)
        if alarm.singVoiceEnabled { startAnnouncements(for: alarm) }
    }
    
    public func stopRinging() {
        guard ringingAlarm != nil else { return }
        ringingAlarm = nil
        stopSound()
        systemVolume.restore()
    }
    
    private func stopSound() {
        announcements?.cancel()
        announcements = nil
        previewEnd?.cancel()
        previewEnd = nil
        synthesizer.stopSpeaking(at: .immediate)
        player?.stop()
        player = nil
    }
    
    private func startAnnouncements(for alarm: AlarmItem) {
        announcementCount = 0
        announcements = Task { [weak self] in
            let identifier = alarm.voiceIdentifier
            let voice = await Task.detached { VoiceCatalog.resolve(identifier: identifier) }.value
            try? await Task.sleep(for: .seconds(1.2))
            while !Task.isCancelled {
                self?.announce(alarm, voice: voice)
                try? await Task.sleep(for: .seconds(9))
            }
        }
    }
    
    private func announce(_ alarm: AlarmItem, voice: AVSpeechSynthesisVoice?) {
        guard !synthesizer.isSpeaking else { return }
        announcementCount += 1
        // Duck the tone so the words are clear.
        player?.setVolume(Self.toneVolumeWhileSpeaking, fadeDuration: 0.3)
        speak(AnnouncementTemplates.announcement(for: alarm, cycle: announcementCount), voice: voice, rate: alarm.voiceRate, pitch: alarm.voicePitch)
    }
    
    private func speak(_ text: String, voice: AVSpeechSynthesisVoice?, rate: Float, pitch: Float) {
        let utterance = AVSpeechUtterance(string: text)
        utterance.rate = min(0.70, max(0.30, rate))
        utterance.pitchMultiplier = min(1.50, max(0.50, pitch))
        utterance.voice = voice
        synthesizer.speak(utterance)
    }
    
    nonisolated public func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in self.player?.setVolume(1, fadeDuration: 0.4) }
    }
    
    /// Loudness of the ringtone right now, from 0 to 1. Read on demand by the visualizer.
    public func currentLevel() -> Double {
        guard let player, player.isPlaying else { return 0 }
        player.updateMeters()
        return min(1, max(0, (Double(player.averagePower(forChannel: 0)) + 50) / 50))
    }
    
    // MARK: - Previews
    
    public func previewSound(_ sound: SoundType, customPath: String? = nil) {
        guard ringingAlarm == nil else { return }
        stopSound()
        play(sound, customPath: customPath, loops: sound == .customAudio ? 0 : 2)
        previewEnd = Task { [weak self] in
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled { self?.stopPreview() }
        }
    }
    
    /// Speaks what the alarm would say; `roast` previews a sarcastic callout instead.
    public func previewAnnouncement(for alarm: AlarmItem, roast: Bool = false) {
        guard ringingAlarm == nil else { return }
        stopSound()
        let text: String
        if roast {
            text = AnnouncementTemplates.randomSarcasticMessage(
                title: alarm.title.isEmpty ? "Morning Wake Up" : alarm.title,
                description: alarm.description.isEmpty ? "It is time to rise and start your day" : alarm.description,
                currentTime: AnnouncementTemplates.spokenTime(for: Date()),
                scheduledTime: alarm.spokenTime,
                overdueMinutes: 14,
                snoozeCount: 2
            )
        } else {
            text = AnnouncementTemplates.announcement(for: alarm, cycle: 1)
        }
        announcements = Task { [weak self] in
            let voice = await Task.detached { VoiceCatalog.resolve(identifier: alarm.voiceIdentifier) }.value
            if !Task.isCancelled { self?.speak(text, voice: voice, rate: alarm.voiceRate, pitch: alarm.voicePitch) }
        }
    }
    
    public func stopPreview() {
        guard ringingAlarm == nil else { return }
        stopSound()
    }
    
    // MARK: - Tone playback
    
    private func play(_ sound: SoundType, customPath: String?, loops: Int) {
        player = makePlayer(sound, customPath: customPath)
        player?.isMeteringEnabled = true
        player?.numberOfLoops = loops
        player?.play()
    }
    
    /// Falls back to the built-in beep when a custom file is missing, e.g. on another device.
    private func makePlayer(_ sound: SoundType, customPath: String?) -> AVAudioPlayer? {
        if sound == .customAudio, let customPath,
           let player = try? AVAudioPlayer(contentsOf: URL(fileURLWithPath: customPath)) {
            return player
        }
        if toneCache[sound] == nil { toneCache[sound] = WaveformGenerator.generateWav(for: sound) }
        return toneCache[sound].flatMap { try? AVAudioPlayer(data: $0) }
    }
    
    // MARK: - Custom sounds
    
    private static let supportedExtensions: Set<String> = ["mp3", "wav", "m4a", "aac", "aiff", "aif", "caf", "flac", "mp4"]
    
    private static var customSoundsDirectory: URL {
        let directory = AlarmPersistence.defaultDirectory.appendingPathComponent("CustomSounds", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }
    
    public func refreshCustomSounds() {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: Self.customSoundsDirectory, includingPropertiesForKeys: nil, options: .skipsHiddenFiles
        )) ?? []
        customSounds = files
            .filter { Self.supportedExtensions.contains($0.pathExtension.lowercased()) }
            .sorted { $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending }
            .map { CustomSoundFile(name: $0.lastPathComponent, path: $0.path) }
    }
    
    /// Copies an audio file into the app's storage. A different file with the same name is kept
    /// alongside instead of replaced, since another alarm may be using it.
    public func importCustomSound(from source: URL) throws -> CustomSoundFile {
        let scoped = source.startAccessingSecurityScopedResource()
        defer { if scoped { source.stopAccessingSecurityScopedResource() } }
        _ = try AVAudioPlayer(contentsOf: source) // Throws if it isn't playable.
        
        let files = FileManager.default
        let base = source.deletingPathExtension().lastPathComponent
        var destination = Self.customSoundsDirectory.appendingPathComponent(source.lastPathComponent)
        var copy = 2
        while files.fileExists(atPath: destination.path), !files.contentsEqual(atPath: source.path, andPath: destination.path) {
            destination = Self.customSoundsDirectory.appendingPathComponent("\(base) \(copy).\(source.pathExtension)")
            copy += 1
        }
        if !files.fileExists(atPath: destination.path) {
            try files.copyItem(at: source, to: destination)
        }
        refreshCustomSounds()
        return CustomSoundFile(name: destination.lastPathComponent, path: destination.path)
    }
}
