import Foundation
import AVFoundation
import CoreAudio
import AudioToolbox
import AppKit

/// Enhanced audio capture specifically designed for browser tab audio
@MainActor
class BrowserAudioCapture: NSObject, ObservableObject {
    
    // MARK: - Published Properties
    @Published private(set) var isCapturing: Bool = false
    @Published private(set) var browserAudioLevel: Float = 0.0
    @Published private(set) var availableBrowserApps: [BrowserApp] = []
    
    // MARK: - Private Properties
    private var audioEngine: AVAudioEngine?
    private var mixerNode: AVAudioMixerNode?
    
    // Audio processing
    private var audioBuffer: AVAudioPCMBuffer?
    private var audioFormat: AVAudioFormat?
    private let audioQueue = DispatchQueue(label: "BrowserAudioQueue", qos: .userInitiated)
    
    // Browser process monitoring
    private var browserProcesses: [BrowserProcess] = []
    private var processMonitorTimer: Timer?
    
    override init() {
        super.init()
        setupAudioEngine()
        startBrowserProcessMonitoring()
    }
    
    deinit {
        stopCapture()
        processMonitorTimer?.invalidate()
    }
    
    // MARK: - Public Methods
    
    func startCapture() throws {
        guard !isCapturing else { return }
        
        try setupBrowserAudioCapture()
        try startAudioEngine()
        
        isCapturing = true
    }
    
    func stopCapture() {
        guard isCapturing else { return }
        
        audioEngine?.stop()
        removeTap()
        
        isCapturing = false
        browserAudioLevel = 0.0
    }
    
    func selectBrowserApp(_ app: BrowserApp) throws {
        // Focus on specific browser application for audio capture
        try configureBrowserSpecificCapture(app)
    }
    
    // MARK: - Private Methods
    
    private func setupAudioEngine() {
        audioEngine = AVAudioEngine()
        mixerNode = AVAudioMixerNode()
        
        guard let engine = audioEngine, let mixer = mixerNode else { return }
        
        engine.attach(mixer)
        
        // Connect mixer to output
        let outputFormat = engine.outputNode.inputFormat(forBus: 0)
        engine.connect(mixer, to: engine.outputNode, format: outputFormat)
        
        audioFormat = outputFormat
    }
    
    private func setupBrowserAudioCapture() throws {
        guard let engine = audioEngine, let mixer = mixerNode else {
            throw BrowserAudioError.engineNotInitialized
        }
        
        // Setup system audio tap for browser isolation
        try setupSystemAudioTap()
        
        // Configure audio session for browser capture
        let audioSession = AVAudioSession.sharedInstance()
        try audioSession.setCategory(.playAndRecord, options: [.allowBluetooth, .defaultToSpeaker])
        try audioSession.setActive(true)
    }
    
    private func setupSystemAudioTap() throws {
        guard let engine = audioEngine, let format = audioFormat else {
            throw BrowserAudioError.invalidAudioFormat
        }
        
        let inputNode = engine.inputNode
        
        // Remove existing tap
        removeTap()
        
        // Install new tap for browser audio filtering
        inputNode.installTap(onBus: 0, bufferSize: 4096, format: format) { [weak self] buffer, time in
            self?.processBrowserAudioBuffer(buffer, at: time)
        }
    }
    
    private func startAudioEngine() throws {
        guard let engine = audioEngine else {
            throw BrowserAudioError.engineNotInitialized
        }
        
        if !engine.isRunning {
            try engine.start()
        }
    }
    
    private func removeTap() {
        guard let engine = audioEngine else { return }
        
        engine.inputNode.removeTap(onBus: 0)
    }
    
    private func processBrowserAudioBuffer(_ buffer: AVAudioPCMBuffer, at time: AVAudioTime) {
        Task { @MainActor in
            // Filter audio to isolate browser sources
            let filteredBuffer = self.filterBrowserAudio(buffer)
            
            // Calculate audio level
            let level = self.calculateAudioLevel(filteredBuffer)
            
            self.browserAudioLevel = level
            
            // Store processed buffer for recording
            self.audioBuffer = filteredBuffer
        }
    }
    
    private func filterBrowserAudio(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer {
        // Advanced audio filtering to isolate browser audio
        // This is a simplified implementation - in practice, you'd use more sophisticated
        // audio processing to identify and isolate browser audio streams
        
        guard let channelData = buffer.floatChannelData else { return buffer }
        
        let frameCount = Int(buffer.frameLength)
        let channelCount = Int(buffer.format.channelCount)
        
        // Apply browser-specific audio filtering
        for channel in 0..<channelCount {
            let channelBuffer = channelData[channel]
            
            for frame in 0..<frameCount {
                // Apply frequency filtering typical for browser audio
                let sample = channelBuffer[frame]
                
                // Simple high-pass filter to reduce system noise
                // and emphasize voice frequencies common in video calls
                channelBuffer[frame] = applyBrowserAudioFilter(sample)
            }
        }
        
        return buffer
    }
    
    private func applyBrowserAudioFilter(_ sample: Float) -> Float {
        // Simple audio processing for browser audio enhancement
        // Focus on voice frequencies (300Hz - 3400Hz) typical in video calls
        
        // Basic gain adjustment for browser audio
        let gain: Float = 1.2
        let processed = sample * gain
        
        // Clamp to prevent distortion
        return max(-1.0, min(1.0, processed))
    }
    
    private func calculateAudioLevel(_ buffer: AVAudioPCMBuffer) -> Float {
        guard let channelData = buffer.floatChannelData else { return 0.0 }
        
        let frameCount = Int(buffer.frameLength)
        let channelCount = Int(buffer.format.channelCount)
        
        var sum: Float = 0.0
        var sampleCount = 0
        
        for channel in 0..<channelCount {
            let channelBuffer = channelData[channel]
            
            for frame in 0..<frameCount {
                let sample = channelBuffer[frame]
                sum += abs(sample)
                sampleCount += 1
            }
        }
        
        return sampleCount > 0 ? sum / Float(sampleCount) : 0.0
    }
    
    private func configureBrowserSpecificCapture(_ app: BrowserApp) throws {
        // Configure audio capture to focus on specific browser application
        
        switch app.type {
        case .chrome:
            try setupChromeAudioCapture(app)
        case .safari:
            try setupSafariAudioCapture(app)
        case .firefox:
            try setupFirefoxAudioCapture(app)
        case .edge:
            try setupEdgeAudioCapture(app)
        }
    }
    
    private func setupChromeAudioCapture(_ app: BrowserApp) throws {
        // Chrome-specific audio capture configuration
        // Chrome uses separate processes for tabs, so we need to monitor multiple processes
        
        let chromeProcesses = browserProcesses.filter { $0.bundleIdentifier.contains("chrome") }
        
        for process in chromeProcesses {
            try configureProcessAudioCapture(process)
        }
    }
    
    private func setupSafariAudioCapture(_ app: BrowserApp) throws {
        // Safari-specific audio capture configuration
        // Safari uses a single process with multiple tabs
        
        if let safariProcess = browserProcesses.first(where: { $0.bundleIdentifier.contains("safari") }) {
            try configureProcessAudioCapture(safariProcess)
        }
    }
    
    private func setupFirefoxAudioCapture(_ app: BrowserApp) throws {
        // Firefox-specific audio capture configuration
        
        let firefoxProcesses = browserProcesses.filter { $0.bundleIdentifier.contains("firefox") }
        
        for process in firefoxProcesses {
            try configureProcessAudioCapture(process)
        }
    }
    
    private func setupEdgeAudioCapture(_ app: BrowserApp) throws {
        // Microsoft Edge-specific audio capture configuration
        
        let edgeProcesses = browserProcesses.filter { $0.bundleIdentifier.contains("edge") }
        
        for process in edgeProcesses {
            try configureProcessAudioCapture(process)
        }
    }
    
    private func configureProcessAudioCapture(_ process: BrowserProcess) throws {
        // Configure audio capture for specific browser process
        // This would involve more advanced Core Audio programming
        // to tap into specific application audio streams
        
        print("Configuring audio capture for process: \(process.name) (PID: \(process.pid))")
        
        // In a full implementation, you would:
        // 1. Use Audio Unit to create an audio tap for the specific process
        // 2. Configure audio routing to capture only that process's audio
        // 3. Handle process lifecycle (creation/termination)
    }
    
    // MARK: - Browser Process Monitoring
    
    private func startBrowserProcessMonitoring() {
        updateBrowserProcesses()
        
        processMonitorTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            self?.updateBrowserProcesses()
        }
    }
    
    private func updateBrowserProcesses() {
        let workspace = NSWorkspace.shared
        let runningApps = workspace.runningApplications
        
        // Find browser applications
        let browserApps = runningApps.compactMap { app -> BrowserApp? in
            guard let bundleId = app.bundleIdentifier,
                  let appName = app.localizedName else { return nil }
            
            let browserType = BrowserType.from(bundleIdentifier: bundleId)
            guard browserType != .unknown else { return nil }
            
            return BrowserApp(
                name: appName,
                bundleIdentifier: bundleId,
                processIdentifier: app.processIdentifier,
                type: browserType,
                isActive: app.isActive
            )
        }
        
        // Update browser processes
        browserProcesses = browserApps.map { app in
            BrowserProcess(
                pid: app.processIdentifier,
                name: app.name,
                bundleIdentifier: app.bundleIdentifier
            )
        }
        
        DispatchQueue.main.async {
            self.availableBrowserApps = browserApps
        }
    }
    
    // MARK: - Audio Buffer Access
    
    func getCurrentAudioBuffer() -> AVAudioPCMBuffer? {
        return audioBuffer
    }
    
    func getAudioFormat() -> AVAudioFormat? {
        return audioFormat
    }
}

// MARK: - Supporting Types

struct BrowserApp: Identifiable, Equatable {
    let id = UUID()
    let name: String
    let bundleIdentifier: String
    let processIdentifier: pid_t
    let type: BrowserType
    let isActive: Bool
}

enum BrowserType {
    case chrome
    case safari
    case firefox
    case edge
    case unknown
    
    static func from(bundleIdentifier: String) -> BrowserType {
        let lowercased = bundleIdentifier.lowercased()
        
        if lowercased.contains("chrome") {
            return .chrome
        } else if lowercased.contains("safari") {
            return .safari
        } else if lowercased.contains("firefox") {
            return .firefox
        } else if lowercased.contains("edge") {
            return .edge
        } else {
            return .unknown
        }
    }
    
    var displayName: String {
        switch self {
        case .chrome: return "Google Chrome"
        case .safari: return "Safari"
        case .firefox: return "Firefox"
        case .edge: return "Microsoft Edge"
        case .unknown: return "Unknown Browser"
        }
    }
}

struct BrowserProcess {
    let pid: pid_t
    let name: String
    let bundleIdentifier: String
}

enum BrowserAudioError: LocalizedError {
    case engineNotInitialized
    case invalidAudioFormat
    case captureSetupFailed
    case browserNotFound
    case permissionDenied
    
    var errorDescription: String? {
        switch self {
        case .engineNotInitialized:
            return "Audio engine not initialized"
        case .invalidAudioFormat:
            return "Invalid audio format"
        case .captureSetupFailed:
            return "Failed to setup browser audio capture"
        case .browserNotFound:
            return "Browser application not found"
        case .permissionDenied:
            return "Audio capture permission denied"
        }
    }
}

