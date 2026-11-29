import Foundation

// Stereo mean-square envelope. Time constants are e-folding times, not IEC
// integration/settling specifications. This is not a certified VU/PPM meter.
struct MeterDSP {
    var power: Double = 0
    let attackSeconds = 0.010
    let releaseSeconds = 0.300
    mutating func process(power input: Double, duration: Double) -> Float {
        let clean = input.isFinite ? max(0, input) : 0
        let tau = clean > power ? attackSeconds : releaseSeconds
        let coefficient = exp(-max(0, duration) / tau)
        power = coefficient * power + (1 - coefficient) * clean
        return Float(10 * log10(max(power, 1e-12)))
    }
    static func position(db: Float, gainDB: Float = 0) -> Float {
        max(0, min(1, (db + gainDB + 48) / 48))
    }
}
