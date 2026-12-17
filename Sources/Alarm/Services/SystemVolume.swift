import AudioToolbox
import CoreAudio

/// Forces the output volume to 100% while an alarm rings, then puts everything back.
///
/// Talks to Core Audio directly and reacts to its change notifications, so lowering the volume,
/// muting or switching outputs mid-alarm is undone at once without polling.
@MainActor
final class SystemVolume {
    private struct Original {
        let volume: Float32?
        let muted: UInt32?
    }
    
    private var originals: [AudioDeviceID: Original] = [:]
    private var isForcing = false
    /// What was just put back. When alarms ring back to back the device may not report it yet.
    private var justRestored: (originals: [AudioDeviceID: Original], at: Date)?
    
    private static let systemObject = AudioObjectID(kAudioObjectSystemObject)
    private static let defaultOutput = address(kAudioHardwarePropertyDefaultOutputDevice, scope: kAudioObjectPropertyScopeGlobal)
    private static let volume = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
    private static let mute = address(kAudioDevicePropertyMute)
    
    private lazy var listener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
        MainActor.assumeIsolated { self?.force() }
    }
    
    func startForcing() {
        guard !isForcing else { return }
        isForcing = true
        listen(to: Self.defaultOutput, on: Self.systemObject)
        force()
    }
    
    func restore() {
        guard isForcing else { return }
        isForcing = false
        var output = Self.defaultOutput
        AudioObjectRemovePropertyListenerBlock(Self.systemObject, &output, .main, listener)
        for (device, original) in originals {
            for var address in [Self.volume, Self.mute] {
                AudioObjectRemovePropertyListenerBlock(device, &address, .main, listener)
            }
            if let volume = original.volume { Self.write(volume, to: Self.volume, of: device) }
            if let muted = original.muted { Self.write(muted, to: Self.mute, of: device) }
        }
        justRestored = (originals, Date())
        originals = [:]
    }
    
    private func force() {
        guard isForcing, let device: AudioDeviceID = Self.read(Self.defaultOutput, of: Self.systemObject), device != 0 else { return }
        let volume: Float32? = Self.read(Self.volume, of: device)
        let muted: UInt32? = Self.read(Self.mute, of: device)
        
        if originals[device] == nil {
            let recent = justRestored.flatMap { $0.at.timeIntervalSinceNow > -2 ? $0.originals[device] : nil }
            originals[device] = recent ?? Original(volume: volume, muted: muted)
            listen(to: Self.volume, on: device)
            listen(to: Self.mute, on: device)
        }
        // Outputs without software volume (HDMI, some DACs) have nothing to set.
        if let volume, volume < 0.99 { Self.write(Float32(1), to: Self.volume, of: device) }
        if let muted, muted != 0 { Self.write(UInt32(0), to: Self.mute, of: device) }
    }
    
    // MARK: - Core Audio plumbing
    
    private func listen(to address: AudioObjectPropertyAddress, on object: AudioObjectID) {
        var address = address
        AudioObjectAddPropertyListenerBlock(object, &address, .main, listener)
    }
    
    private static func address(
        _ selector: AudioObjectPropertySelector,
        scope: AudioObjectPropertyScope = kAudioDevicePropertyScopeOutput
    ) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }
    
    private static func read<Value: BitwiseCopyable & ExpressibleByIntegerLiteral>(
        _ address: AudioObjectPropertyAddress, of object: AudioObjectID
    ) -> Value? {
        var address = address
        var value: Value = 0
        var size = UInt32(MemoryLayout<Value>.size)
        guard AudioObjectHasProperty(object, &address),
              AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value) == noErr else { return nil }
        return value
    }
    
    private static func write<Value: BitwiseCopyable>(_ value: Value, to address: AudioObjectPropertyAddress, of object: AudioObjectID) {
        var address = address
        var value = value
        var settable: DarwinBoolean = false
        guard AudioObjectIsPropertySettable(object, &address, &settable) == noErr, settable.boolValue else { return }
        AudioObjectSetPropertyData(object, &address, 0, nil, UInt32(MemoryLayout<Value>.size), &value)
    }
}
