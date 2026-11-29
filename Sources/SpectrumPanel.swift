import Cocoa

final class SpectrumPanel: NSView {
    var target = [Float](repeating: 0, count: 32)
    private var live = [Float](repeating: 0, count: 32)
    private var trails = [[Float]](repeating: [Float](repeating: 0, count: 32), count: 32)
    private var lastTick = ProcessInfo.processInfo.systemUptime
    private var lastInput = ProcessInfo.processInfo.systemUptime
    var paused = false
    func receive(_ values: [Float]) {
        target = values
        lastInput = ProcessInfo.processInfo.systemUptime
    }
    func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        let dt = min(0.1, max(0, now - lastTick))
        lastTick = now
        guard window?.isVisible == true else { return }
        for band in 0..<32 {
            let wanted: Float = paused || now - lastInput > 0.3 ? 0 : target[band]
            let tau = wanted > live[band] ? 0.025 : 0.12
            live[band] += (wanted - live[band]) * Float(1 - exp(-dt / tau))
            for segment in 0..<32 {
                let active = max(0, min(1, live[band] * 32 - Float(segment)))
                trails[band][segment] = max(active, trails[band][segment] * Float(exp(-dt / 0.55)))
            }
        }
        needsDisplay = true
    }
    private func label(_ text: String, x: CGFloat, y: CGFloat, size: CGFloat, color: NSColor) {
        (text as NSString).draw(at: NSPoint(x: x, y: y), withAttributes: [.font: NSFont.monospacedSystemFont(ofSize: size, weight: .medium), .foregroundColor: color])
    }
    override func draw(_ dirtyRect: NSRect) {
        NSColor(calibratedWhite: 0.025, alpha: 1).setFill()
        bounds.fill()
        label("AUDIOBAR", x: 22, y: bounds.height - 31, size: 12, color: .white)
        label(paused ? "PAUSED" : "LIVE SPECTRUM", x: bounds.width - 132, y: bounds.height - 30, size: 10, color: .gray)
        let chartX: CGFloat = 22
        let chartWidth = bounds.width - 44
        let base: CGFloat = 78
        let chartHeight = bounds.height - 132
        let columnStep = chartWidth / 32
        let segmentStep = chartHeight / 32
        for band in 0..<32 {
            for segment in 0..<32 {
                let fraction = CGFloat(segment) / 31
                let color = NSColor(calibratedHue: 0.35 * (1 - fraction), saturation: 1, brightness: 1, alpha: 1)
                let active = max(0, min(1, live[band] * 32 - Float(segment)))
                let glow = trails[band][segment]
                let brightness = CGFloat(max(active, glow * 0.24))
                let rect = NSRect(x: chartX + CGFloat(band) * columnStep + 1,
                                  y: base + CGFloat(segment) * segmentStep,
                                  width: columnStep - 3, height: max(1, segmentStep - 1.3))
                color.withAlphaComponent(0.025 + brightness * 0.975).setFill()
                rect.fill()
                // A faint vertically compressed reflection, fading into black.
                let reflection = NSRect(x: rect.minX,
                    y: base - 5 - CGFloat(segment + 1) * segmentStep * 0.27,
                    width: rect.width, height: max(0.5, (segmentStep - 1.3) * 0.27))
                color.withAlphaComponent(brightness * 0.22 * pow(1 - fraction, 1.8)).setFill()
                reflection.fill()
            }
        }
        for (text, position) in [("40 Hz", CGFloat(0)), ("BASS", 0.22), ("MIDS", 0.49), ("TREBLE", 0.76), ("16 kHz", 0.91)] {
            label(text, x: chartX + chartWidth * position, y: 16, size: 9, color: .gray)
        }
    }
}
