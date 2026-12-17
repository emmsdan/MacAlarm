import AVFoundation

public struct VoiceOption: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let language: String
    public let regionLabel: String
    public let gender: String // "Male", "Female", "Musical / Novelty"
    public let isQualityEnhanced: Bool
    
    public var displayLabel: String {
        let qualitySuffix = isQualityEnhanced ? " • Enhanced" : ""
        return "\(name) — \(gender) (\(regionLabel)\(qualitySuffix))"
    }
}

/// The system's English voices. Listing them takes ~100 ms, so never do it on the main thread.
public enum VoiceCatalog {
    /// `options()` without blocking the caller.
    public static func load() async -> [VoiceOption] {
        await Task.detached(priority: .userInitiated) { options() }.value
    }
    
    private static let knownMaleVoiceNames: Set<String> = [
        "evan", "daniel", "jamie", "malcolm", "rishi", "fred", "ralph", "albert", "junior", "alex", "tom", "oliver", "aaron", "arthur", "gordon", "lee", "xander"
    ]
    
    private static let knownFemaleVoiceNames: Set<String> = [
        "samantha", "agnes", "karen", "moira", "tessa", "isha", "sangeeta", "kathy", "victoria", "allison", "ava", "susan", "zoe", "fiona", "serena", "veena", "nicky"
    ]
    
    private static let noveltyVoiceNames: Set<String> = [
        "bad news", "bahh", "bells", "boing", "bubbles", "cellos", "wobble", "good news", "jester", "organ", "superstar", "trinoids", "whisper", "zarvox"
    ]
    
    public static func options() -> [VoiceOption] {
        let voices = AVSpeechSynthesisVoice.speechVoices()
        var options: [VoiceOption] = []
        
        for voice in voices where voice.language.lowercased().hasPrefix("en") {
            let lowerName = voice.name.lowercased()
            let genderLabel: String
            if noveltyVoiceNames.contains(lowerName) {
                genderLabel = "Musical / Novelty"
            } else if voice.gender == .male || knownMaleVoiceNames.contains(lowerName) {
                genderLabel = "Male"
            } else if voice.gender == .female || knownFemaleVoiceNames.contains(lowerName) {
                genderLabel = "Female"
            } else {
                genderLabel = "Natural"
            }
            
            let region = friendlyRegionLabel(for: voice.language)
            let isEnhanced = voice.quality.rawValue >= AVSpeechSynthesisVoiceQuality.enhanced.rawValue
            options.append(
                VoiceOption(
                    id: voice.identifier,
                    name: voice.name,
                    language: voice.language,
                    regionLabel: region,
                    gender: genderLabel,
                    isQualityEnhanced: isEnhanced
                )
            )
        }
        
        // Sort so Male & Female natural voices come before Musical/Novelty, and US/UK come first
        options.sort { a, b in
            let aNovelty = (a.gender == "Musical / Novelty")
            let bNovelty = (b.gender == "Musical / Novelty")
            if aNovelty != bNovelty {
                return !aNovelty
            }
            if a.isQualityEnhanced != b.isQualityEnhanced {
                return a.isQualityEnhanced
            }
            let aUS = a.language == "en-US"
            let bUS = b.language == "en-US"
            if aUS != bUS {
                return aUS
            }
            return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
        }
        
        return options
    }
    
    private static func friendlyRegionLabel(for language: String) -> String {
        switch language {
        case "en-US": return "US"
        case "en-GB": return "UK"
        case "en-AU": return "Australia"
        case "en-IE": return "Ireland"
        case "en-IN": return "India"
        case "en-ZA": return "South Africa"
        default: return language
        }
    }
    
    public static func resolve(identifier: String?) -> AVSpeechSynthesisVoice? {
        if let id = identifier, !id.trimmingCharacters(in: .whitespaces).isEmpty {
            if let exact = AVSpeechSynthesisVoice(identifier: id) {
                return exact
            }
            let lower = id.lowercased()
            let all = AVSpeechSynthesisVoice.speechVoices()
            if lower == "male" || lower == "preset:male" {
                if let male = all.first(where: { $0.language.hasPrefix("en") && ($0.gender == .male || knownMaleVoiceNames.contains($0.name.lowercased())) }) {
                    return male
                }
            } else if lower == "female" || lower == "preset:female" {
                if let female = all.first(where: { $0.language.hasPrefix("en") && ($0.gender == .female || knownFemaleVoiceNames.contains($0.name.lowercased())) }) {
                    return female
                }
            }
            if let byName = all.first(where: { $0.name.lowercased() == lower }) {
                return byName
            }
        }
        return AVSpeechSynthesisVoice(language: "en-US")
    }
}
