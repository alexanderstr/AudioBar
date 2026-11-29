import Cocoa
import ScreenCaptureKit
import CoreMedia
import Accelerate

enum DisplayMode: Int {
    case both, levels, spectrum
    var width: CGFloat { self == .both ? 205 : self == .levels ? 136 : 69 }
    var title: String { self == .both ? "Both visualizers" : self == .levels ? "Stereo levels" : "Spectrum" }
    var next: DisplayMode { DisplayMode(rawValue: (rawValue + 1) % 3)! }
}

final class MeterView: NSView {
    var mode = DisplayMode.both
    var spectrum = [Float](repeating: 0, count: 16)
    var spectrumTarget = [Float](repeating: 0, count: 16)
    var level: [Float] = [0, 0]
    var target: [Float] = [0, 0]
    var peak: [Float] = [0, 0]
    var peakUntil = [Double](repeating: 0, count: 2)
    var lastTick = ProcessInfo.processInfo.systemUptime
    var lastAudio = Date.distantPast
    var paused = false
    var sensitivity: Float = UserDefaults.standard.object(forKey: "meterGainDB") as? Float ?? 0
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override var intrinsicContentSize: NSSize { NSSize(width: mode.width, height: 22) }
    override func draw(_ dirtyRect: NSRect) {
        let count = 36
        let width: CGFloat = 2.5
        let gap: CGFloat = 1
        let start: CGFloat = 5
        if mode != .spectrum {
        for channel in 0..<2 {
        let position = level[channel] * Float(count)
        for index in 0..<count {
            // Audio grows from the right toward the left; the hottest segments are red.
            let fraction = CGFloat(index) / CGFloat(count - 1)
            let color = NSColor(calibratedHue: 0.36 * (1 - fraction), saturation: 0.95, brightness: 1, alpha: 1)
            let marker = peak[channel] > 0 && index == min(count - 1, Int(peak[channel] * Float(count)))
            let brightness = marker ? CGFloat(1) : CGFloat(max(0, min(1, position - Float(index))))
            let x = 136 - start - width - CGFloat(index) * (width + gap)
            let rect = NSRect(x: x, y: channel == 0 ? 12 : 5, width: width, height: 5)
            NSGraphicsContext.saveGraphicsState()
            if brightness > 0 {
                let shadow = NSShadow()
                shadow.shadowColor = color.withAlphaComponent(0.35 * brightness)
                shadow.shadowBlurRadius = 2
                shadow.shadowOffset = .zero
                shadow.set()
            }
            color.withAlphaComponent(0.07 + 0.93 * brightness).setFill()
            NSBezierPath(roundedRect: rect, xRadius: 0.5, yRadius: 0.5).fill()
            NSGraphicsContext.restoreGraphicsState()
        }
    }
        }
        if mode == .both {
        NSColor.labelColor.withAlphaComponent(0.18).setFill()
        NSRect(x: 136, y: 5, width: 1, height: 12).fill()
        }
        if mode != .levels {
        for band in 0..<16 {
            let height = CGFloat(spectrum[band]) * 15
            let rect = NSRect(x: (mode == .both ? 142 : 6) + CGFloat(band) * 3.7, y: 4, width: 2.7, height: max(1, height))
            let gradient = NSGradient(colors: [NSColor.systemGreen, .yellow, .orange, .red])!
            NSGraphicsContext.saveGraphicsState()
            NSBezierPath(rect: rect).addClip()
            gradient.draw(in: NSRect(x: rect.minX, y: 4, width: rect.width, height: 15), angle: 90)
            NSGraphicsContext.restoreGraphicsState()
        }
    }
    }
    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); needsDisplay = true }
    func tick() {
        if paused || Date().timeIntervalSince(lastAudio) > 0.3 { target = [0, 0] }
        let now = ProcessInfo.processInfo.systemUptime
        let dt = min(1, max(0, now - lastTick))
        lastTick = now
        for band in 0..<16 {
            let wanted: Float = paused || Date().timeIntervalSince(lastAudio) > 0.3 ? 0 : spectrumTarget[band]
            let tau = wanted > spectrum[band] ? 0.035 : 0.18
            spectrum[band] += (wanted - spectrum[band]) * Float(1 - exp(-dt / tau))
        }
        level = target
        for channel in 0..<2 {
            if level[channel] >= peak[channel] {
                peak[channel] = level[channel]
                peakUntil[channel] = now + 0.7
            } else if now > peakUntil[channel] {
                peak[channel] = max(level[channel], peak[channel] - Float(dt) * 12 / 48)
            }
        }
        if paused { peak = [0, 0] }
        needsDisplay = true
    }
}

final class AudioCapture: NSObject, SCStreamOutput, SCStreamDelegate {
    var stream: SCStream?
    var onLevel: (([Float]) -> Void)?
    var onSpectrum: (([Float]) -> Void)?
    let spectrumDSP = SpectrumDSP()
    let rightSpectrumDSP = SpectrumDSP()
    var onError: ((String) -> Void)?
    var dsp = [MeterDSP(), MeterDSP()]
    let queue = DispatchQueue(label: "local.audiobar.audio", qos: .userInteractive)
    func start() async throws {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let display = content.displays.first else { throw NSError(domain: "AudioBar", code: 1, userInfo: [NSLocalizedDescriptionKey: "No display is available."]) }
        let filter = SCContentFilter(display: display, excludingApplications: [], exceptingWindows: [])
        let config = SCStreamConfiguration()
        config.width = 2
        config.height = 2
        config.minimumFrameInterval = CMTime(value: 1, timescale: 1)
        config.capturesAudio = true
        config.excludesCurrentProcessAudio = true
        config.sampleRate = 48000
        config.channelCount = 2
        config.showsCursor = false
        let capture = SCStream(filter: filter, configuration: config, delegate: self)
        try capture.addStreamOutput(self, type: .audio, sampleHandlerQueue: queue)
        stream = capture
        try await capture.startCapture()
    }
    func stream(_ stream: SCStream, didStopWithError error: Error) {
        DispatchQueue.main.async { self.onError?(error.localizedDescription) }
    }
    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .audio, sampleBuffer.isValid,
              let format = sampleBuffer.formatDescription,
              let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(format),
              asbd.pointee.mFormatFlags & kAudioFormatFlagIsFloat != 0 else { return }
        var needed = 0
        var block: CMBlockBuffer?
        CMSampleBufferGetAudioBufferListWithRetainedBlockBuffer(sampleBuffer, bufferListSizeNeededOut: &needed, bufferListOut: nil, bufferListSize: 0, blockBufferAllocator: nil, blockBufferMemoryAllocator: nil, flags: 0, blockBufferOut: nil)
        guard needed > 0 else { return }
        let memory = UnsafeMutableRawPointer.allocate(byteCount: needed, alignment: MemoryLayout<AudioBufferList>.alignment)
        defer { memory.deallocate() }
        let list = memory.bindMemory(to: AudioBufferList.self, capacity: 1)
        let result = CMSampleBufferGetAudioBufferListWithRetainedBlockBuffer(sampleBuffer, bufferListSizeNeededOut: nil, bufferListOut: list, bufferListSize: needed, blockBufferAllocator: nil, blockBufferMemoryAllocator: nil, flags: kCMSampleBufferFlag_AudioBufferList_Assure16ByteAlignment, blockBufferOut: &block)
        guard result == noErr else { return }
        var energies: [Double] = []
        var channelSamples: [[Float]] = []
        for buffer in UnsafeMutableAudioBufferListPointer(list) {
            guard let data = buffer.mData else { continue }
            let channelCount = Int(buffer.mNumberChannels)
            guard channelCount > 0 else { continue }
            let sampleCount = Int(buffer.mDataByteSize) / MemoryLayout<Float>.size
            let frames = sampleCount / channelCount
            guard frames > 0 else { continue }
            let samples = data.assumingMemoryBound(to: Float.self)
            for channel in 0..<channelCount {
                var meanSquare: Float = 0
                vDSP_measqv(samples.advanced(by: channel), vDSP_Stride(channelCount), &meanSquare, vDSP_Length(frames))
                energies.append(Double(meanSquare))
                channelSamples.append((0..<frames).map { samples[$0 * channelCount + channel] })
            }
        }
        guard !energies.isEmpty else { return }
        let duration = Double(CMSampleBufferGetNumSamples(sampleBuffer)) / asbd.pointee.mSampleRate
        let level = (0..<2).map { channel in
            dsp[channel].process(power: energies[min(channel, energies.count - 1)], duration: duration)
        }
        // Analyze channels independently, then retain the strongest frequency bin
        // per band, avoiding cancellation from opposite-polarity stereo audio.
        let rate = asbd.pointee.mSampleRate
        let left = spectrumDSP.append(channelSamples[0], sampleRate: rate)
        let right = rightSpectrumDSP.append(channelSamples[min(1, channelSamples.count - 1)], sampleRate: rate)
        let bands = left.flatMap { l in right.map { r in zip(l, r).map { max($0, $1) } } }
        DispatchQueue.main.async {
            self.onLevel?(level)
            if let bands { self.onSpectrum?(bands) }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    var item: NSStatusItem!
    let meter = MeterView(frame: NSRect(x: 0, y: 0, width: 205, height: 22))
    let capture = AudioCapture()
    var timer: Timer?
    var status = NSMenuItem(title: "Starting audio…", action: nil, keyEquivalent: "")
    var starting = false
    let spectrumPanel = SpectrumPanel(frame: NSRect(x: 0, y: 0, width: 480, height: 300))
    let popover = NSPopover()
    var settingsMenu: NSMenu!
    var viewMenu: NSMenu!
    func applicationDidFinishLaunching(_ notification: Notification) {
        item = NSStatusBar.system.statusItem(withLength: 205)
        if let button = item.button {
            meter.frame = button.bounds
            meter.autoresizingMask = [.width, .height]
            meter.wantsLayer = true
            button.addSubview(meter)
            button.target = self
            button.action = #selector(handleClick(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        let panelController = NSViewController()
        panelController.view = spectrumPanel
        popover.contentViewController = panelController
        popover.contentSize = NSSize(width: 480, height: 300)
        popover.behavior = .transient
        popover.animates = true
        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "AudioBar", action: nil, keyEquivalent: ""))
        menu.addItem(status)
        menu.addItem(.separator())
        let viewItem = NSMenuItem(title: "View", action: nil, keyEquivalent: "")
        viewMenu = NSMenu()
        for mode in [DisplayMode.both, .levels, .spectrum] {
            let entry = NSMenuItem(title: mode.title, action: #selector(selectView(_:)), keyEquivalent: "")
            entry.target = self
            entry.tag = mode.rawValue
            viewMenu.addItem(entry)
        }
        viewItem.submenu = viewMenu
        menu.addItem(viewItem)
        add(menu, "Pause visualizer", #selector(togglePause))
        let sensitivityItem = NSMenuItem(title: "Sensitivity", action: nil, keyEquivalent: "")
        let sensitivityMenu = NSMenu()
        for (title, gain) in [("Low (−6 dB)", Float(-6)), ("Reference (0 dB)", Float(0)), ("High (+6 dB)", Float(6)), ("Very high (+12 dB)", Float(12))] {
            let option = NSMenuItem(title: title, action: #selector(setSensitivity(_:)), keyEquivalent: "")
            option.target = self
            option.representedObject = gain
            option.state = meter.sensitivity == gain ? .on : .off
            sensitivityMenu.addItem(option)
        }
        sensitivityItem.submenu = sensitivityMenu
        menu.addItem(sensitivityItem)
        add(menu, "Retry audio capture", #selector(retry))
        add(menu, "Audio permission settings…", #selector(settings))
        menu.addItem(.separator())
        add(menu, "Quit AudioBar", #selector(quit), "q")
        settingsMenu = menu
        meter.mode = DisplayMode(rawValue: UserDefaults.standard.integer(forKey: "displayMode")) ?? .both
        updateDisplayMode()
        capture.onLevel = { [weak self] value in
            guard let self else { return }
            self.meter.target = value.map { MeterDSP.position(db: $0, gainDB: self.meter.sensitivity) }
            self.meter.lastAudio = Date()
            self.status.title = self.meter.paused ? "Paused" : "Listening to system audio"
        }
        capture.onSpectrum = { [weak self] bands in
            guard let self else { return }
            let positions = bands.map { max(Float(0), min(Float(1), ($0 + self.meter.sensitivity + 66) / 66)) }
            self.spectrumPanel.receive(positions)
            // Adjacent logarithmic bands collapse into the existing 16 menu-bar columns.
            self.meter.spectrumTarget = (0..<16).map { max(positions[$0 * 2], positions[$0 * 2 + 1]) }
        }
        capture.onError = { [weak self] message in self?.status.title = "Audio stopped — Retry audio capture"; NSLog("AudioBar: %@", message) }
        timer = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in self?.meter.tick(); self?.spectrumPanel.tick() }
        RunLoop.main.add(timer!, forMode: .common)
        start()
    }
    func add(_ menu: NSMenu, _ title: String, _ action: Selector, _ key: String = "") {
        let entry = NSMenuItem(title: title, action: action, keyEquivalent: key)
        entry.target = self
        menu.addItem(entry)
    }
    func start() {
        guard !starting else { return }
        starting = true
        Task { @MainActor in
            defer { starting = false }
            do {
                if let stream = capture.stream { try? await stream.stopCapture(); capture.stream = nil }
                try await capture.start()
                status.title = "Listening to system audio"
            } catch {
                status.title = "Capture failed — Retry audio capture"
                NSLog("AudioBar: %@", error.localizedDescription)
                let alert = NSAlert()
                alert.messageText = "AudioBar could not start audio capture"
                alert.informativeText = "AudioBar needs Screen & System Audio Recording permission to read the sound playing on your Mac. It does not use your microphone, save audio, or send it anywhere. Allow access in System Settings, then quit and reopen AudioBar.\n\n" + error.localizedDescription
                alert.addButton(withTitle: "Open Settings")
                alert.addButton(withTitle: "Later")
                NSApp.activate(ignoringOtherApps: true)
                if alert.runModal() == .alertFirstButtonReturn { settings() }
            }
        }
    }
    @objc func selectView(_ sender: NSMenuItem) {
        guard let mode = DisplayMode(rawValue: sender.tag) else { return }
        meter.mode = mode
        UserDefaults.standard.set(mode.rawValue, forKey: "displayMode")
        updateDisplayMode()
    }
    func updateDisplayMode() {
        viewMenu?.items.forEach { $0.state = $0.tag == meter.mode.rawValue ? .on : .off }
        item.length = meter.mode.width
        if let button = item.button {
            meter.frame = button.bounds
            button.toolTip = "AudioBar — \(meter.mode.title). Click for expanded spectrum; right-click for settings."
        }
        meter.needsDisplay = true
    }
    @objc func handleClick(_ sender: NSStatusBarButton) {
        if NSApp.currentEvent?.type == .rightMouseUp {
            settingsMenu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.minY), in: sender)
        } else {
            if popover.isShown {
                popover.performClose(nil)
            } else {
                popover.show(relativeTo: sender.bounds, of: sender, preferredEdge: .minY)
                popover.contentViewController?.view.window?.makeKey()
            }
        }
    }
    @objc func togglePause(_ sender: NSMenuItem) {
        meter.paused.toggle()
        spectrumPanel.paused = meter.paused
        sender.title = meter.paused ? "Resume visualizer" : "Pause visualizer"
        status.title = meter.paused ? "Paused" : "Listening to system audio"
    }
    @objc func setSensitivity(_ sender: NSMenuItem) {
        guard let gain = sender.representedObject as? Float else { return }
        meter.sensitivity = gain
        UserDefaults.standard.set(gain, forKey: "meterGainDB")
        sender.menu?.items.forEach { $0.state = $0 === sender ? .on : .off }
    }
    @objc func retry() { start() }
    @objc func settings() { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!) }
    @objc func quit() { NSApp.terminate(nil) }
}
let application = NSApplication.shared
application.setActivationPolicy(.accessory)
let delegate = AppDelegate()
application.delegate = delegate
application.run()
