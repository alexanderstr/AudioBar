import Foundation
import Accelerate

// 8192-sample Hann-windowed FFT, 50% overlap, logarithmic frequency bands.
final class SpectrumDSP {
    private let size = 8192
    private var pending: [Float] = []
    private var window = [Float](repeating: 0, count: 8192)
    private let setup: FFTSetup
    init() {
        setup = vDSP_create_fftsetup(13, FFTRadix(kFFTRadix2))!
        vDSP_hann_window(&window, 8192, Int32(vDSP_HANN_NORM))
    }
    deinit { vDSP_destroy_fftsetup(setup) }
    func append(_ samples: [Float], sampleRate: Double) -> [Float]? {
        pending.append(contentsOf: samples)
        var output: [Float]?
        while pending.count >= size {
            var real = [Float](repeating: 0, count: size)
            var imaginary = real
            for i in 0..<size { real[i] = pending[i] * window[i] }
            real.withUnsafeMutableBufferPointer { r in
                imaginary.withUnsafeMutableBufferPointer { i in
                    var split = DSPSplitComplex(realp: r.baseAddress!, imagp: i.baseAddress!)
                    vDSP_fft_zip(setup, &split, 1, 13, FFTDirection(FFT_FORWARD))
                }
            }
            let normalization = max(1e-12, Double(window.reduce(0, +)))
            var bands = [Float](repeating: -100, count: 32)
            let top = min(16000.0, sampleRate / 2)
            for band in 0..<32 {
                let low = 40 * pow(top / 40, Double(band) / 32)
                let high = 40 * pow(top / 40, Double(band + 1) / 32)
                let first = max(1, Int(ceil(low * Double(size) / sampleRate)))
                let last = min(size / 2, max(first, Int(ceil(high * Double(size) / sampleRate)) - 1))
                if first <= last {
                    var peak = 0.0
                    for bin in first...last {
                        let amplitude = 2 * hypot(Double(real[bin]), Double(imaginary[bin])) / normalization
                        peak = max(peak, amplitude)
                    }
                    bands[band] = Float(20 * log10(max(peak, 1e-6)))
                }
            }
            output = bands
            pending.removeFirst(size / 2)
        }
        return output
    }
}
