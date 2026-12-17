import Foundation

/// Synthesizes the built-in ringtones as WAV data.
public enum WaveformGenerator: Sendable {
    public static func generateWav(for soundType: SoundType) -> Data? {
        let sampleRate: Double = 44100.0
        let duration: Double
        
        switch soundType {
        case .digitalBeep, .customAudio:
            duration = 1.2
        case .twinBell:
            duration = 1.5
        case .emergencySiren:
            duration = 1.6
        case .harmoniousWake:
            duration = 2.4
        }
        
        let totalSamples = Int(sampleRate * duration)
        var samples = [Int16](repeating: 0, count: totalSamples)
        
        switch soundType {
        case .digitalBeep, .customAudio:
            // 4 fast burst beeps: 0.08s on, 0.04s off, 0.08s on, 0.04s off, etc.
            let beepLen = Int(sampleRate * 0.08)
            let pauseLen = Int(sampleRate * 0.04)
            let freq1: Double = 2200.0
            let freq2: Double = 2750.0
            
            for b in 0..<4 {
                let start = b * (beepLen + pauseLen)
                for i in 0..<beepLen {
                    let idx = start + i
                    guard idx < totalSamples else { break }
                    let t = Double(i) / sampleRate
                    // Dual high-frequency square/sine blend
                    let val = (sin(2.0 * .pi * freq1 * t) * 0.6 + sin(2.0 * .pi * freq2 * t) * 0.4)
                    let envelope = min(1.0, Double(i) / 200.0) * min(1.0, Double(beepLen - i) / 200.0)
                    samples[idx] = Int16(clamping: Int(val * envelope * 32000.0))
                }
            }
            
        case .twinBell:
            // Dual metallic hammer strikes at 10 strikes/second
            let strikes = 12
            let strikeInterval = Int(sampleRate * 0.11)
            let freqA: Double = 1050.0
            let freqB: Double = 1320.0
            
            for s in 0..<strikes {
                let start = s * strikeInterval
                let freq = (s % 2 == 0) ? freqA : freqB
                for i in 0..<strikeInterval {
                    let idx = start + i
                    guard idx < totalSamples else { break }
                    let t = Double(i) / sampleRate
                    // Exponential decay
                    let decay = exp(-t * 28.0)
                    let tone = sin(2.0 * .pi * freq * t) + 0.4 * sin(2.0 * .pi * (freq * 2.76) * t)
                    samples[idx] = Int16(clamping: Int(tone * decay * 31000.0))
                }
            }
            
        case .emergencySiren:
            // Pitch sweeps between 750Hz and 1500Hz
            var phase = 0.0
            for i in 0..<totalSamples {
                let t = Double(i) / sampleRate
                let cycleProgress = (t.truncatingRemainder(dividingBy: 0.8)) / 0.8
                let freq = 750.0 + 750.0 * (cycleProgress < 0.5 ? (cycleProgress * 2.0) : ((1.0 - cycleProgress) * 2.0))
                // Accumulated, so the pitch follows `freq` exactly and the loop point is seamless.
                phase += 2.0 * .pi * freq / sampleRate
                // Harmonic distortion for siren bite
                let sampleVal = sin(phase) + 0.3 * sin(phase * 3.0)
                samples[i] = Int16(clamping: Int(sampleVal * 29000.0))
            }
            
        case .harmoniousWake:
            // Chord arpeggio: C5 (523Hz), E5 (659Hz), G5 (784Hz), C6 (1046Hz)
            let notes: [Double] = [523.25, 659.25, 783.99, 1046.50]
            let noteDuration = Int(sampleRate * 0.4)
            for (nIdx, freq) in notes.enumerated() {
                let start = nIdx * noteDuration
                for i in 0..<(totalSamples - start) {
                    let idx = start + i
                    guard idx < totalSamples else { break }
                    let t = Double(i) / sampleRate
                    let decay = exp(-t * 3.5)
                    let tone = sin(2.0 * .pi * freq * t) + 0.3 * sin(2.0 * .pi * freq * 2.0 * t)
                    let currentVal = Double(samples[idx]) / 32000.0
                    let combined = currentVal + (tone * decay * 0.7)
                    samples[idx] = Int16(clamping: Int(combined * 30000.0))
                }
            }
        }
        
        return buildWavData(samples: samples, sampleRate: Int(sampleRate))
    }
    
    private static func buildWavData(samples: [Int16], sampleRate: Int) -> Data {
        var data = Data()
        let numChannels: UInt16 = 1
        let bitsPerSample: UInt16 = 16
        let byteRate: UInt32 = UInt32(sampleRate) * UInt32(numChannels) * UInt32(bitsPerSample / 8)
        let blockAlign: UInt16 = numChannels * (bitsPerSample / 8)
        let subChunk2Size: UInt32 = UInt32(samples.count * 2)
        let chunkSize: UInt32 = 36 + subChunk2Size
        
        // RIFF header
        data.append(contentsOf: [0x52, 0x49, 0x46, 0x46]) // "RIFF"
        data.append(contentsOf: withUnsafeBytes(of: chunkSize.littleEndian) { Array($0) })
        data.append(contentsOf: [0x57, 0x41, 0x56, 0x45]) // "WAVE"
        
        // fmt sub-chunk
        data.append(contentsOf: [0x66, 0x6D, 0x74, 0x20]) // "fmt "
        let subchunk1Size: UInt32 = 16
        data.append(contentsOf: withUnsafeBytes(of: subchunk1Size.littleEndian) { Array($0) })
        let audioFormat: UInt16 = 1 // PCM
        data.append(contentsOf: withUnsafeBytes(of: audioFormat.littleEndian) { Array($0) })
        data.append(contentsOf: withUnsafeBytes(of: numChannels.littleEndian) { Array($0) })
        let sRate = UInt32(sampleRate)
        data.append(contentsOf: withUnsafeBytes(of: sRate.littleEndian) { Array($0) })
        data.append(contentsOf: withUnsafeBytes(of: byteRate.littleEndian) { Array($0) })
        data.append(contentsOf: withUnsafeBytes(of: blockAlign.littleEndian) { Array($0) })
        data.append(contentsOf: withUnsafeBytes(of: bitsPerSample.littleEndian) { Array($0) })
        
        // data sub-chunk
        data.append(contentsOf: [0x64, 0x61, 0x74, 0x61]) // "data"
        data.append(contentsOf: withUnsafeBytes(of: subChunk2Size.littleEndian) { Array($0) })
        
        // Samples
        samples.withUnsafeBufferPointer { buffer in
            data.append(buffer)
        }
        
        return data
    }
}
