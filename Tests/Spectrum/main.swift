import Foundation
let rate = 48000.0
for frequency in [100.0, 1000, 8000] {
 let analyzer = SpectrumDSP()
 let samples = (0..<16384).map { Float(0.5 * sin(2 * Double.pi * frequency * Double($0) / rate)) }
 let bands = analyzer.append(samples, sampleRate: rate)!
 precondition(bands.count == 32, "32 frequency bands")
 let strongest = bands.indices.max(by: { bands[$0] < bands[$1] })!
 let expected = Int(floor(log(frequency / 40) / log(16000 / 40) * 32))
 precondition(abs(strongest - expected) <= 1, "Frequency mapped to wrong band")
 precondition(abs(bands[strongest] + 6.02) < 2, "Amplitude normalization")
 print("PASS: \(Int(frequency)) Hz → band \(strongest)")
}
let silence = SpectrumDSP().append([Float](repeating: 0, count: 16384), sampleRate: rate)!
precondition(silence.allSatisfy { $0 <= -100 })
print("PASS: silence")
