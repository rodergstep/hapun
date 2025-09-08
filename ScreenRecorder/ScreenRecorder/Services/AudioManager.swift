@preconcurrency import Foundation
@preconcurrency import AVFoundation
import CoreAudio

@MainActor
class AudioManager: NSObject, ObservableObject, AudioManagerProtocol {
    
    // MARK: - Published Properties
    @Published private(set) var audioLevels = AudioLevels()
    @Published private(set) var availableDevices: [AudioDevice] = []
    @Published private(set) var isMonitoring: Bool = false
    
    // MARK: - Private Properties
    private var audioEngine: AVAudioEngine?
    private var microphoneInput: AVAudioInputNode?
    
    // Browser audio capture
    private let browserAudioCapture = BrowserAudioCapture()
    
    // Audio configuration
    private var systemAudioEnabled: Bool = false
    private var microphoneEnabled: Bool = false
    private var selectedMicrophoneDevice: AudioDevice?
    
    // Monitoring
    private var levelUpdateTimer: Timer?
    private let audioQueue = DispatchQueue(label: "AudioManagerQueue", qos: .userInitiated)
    
    override init() {
        super.init()
        setupAudioEngine()
        loadAvailableDevices()
    }
    
    deinit {
        Task { @MainActor in
            await self.stopMonitoring()
        }
    }
    
    // MARK: - AudioManagerProtocol
    
    func configureAudioSources(systemAudio: Bool, microphone: Bool) throws {
        systemAudioEnabled = systemAudio
        microphoneEnabled = microphone
        
        if systemAudio {
            try setupSystemAudioCapture()
        } else {
            removeSystemAudioTap()
        }
        
        if microphone {
            try setupMicrophoneCapture()
        } else {
            removeMicrophoneTap()
        }
    }
    
    func getAvailableAudioDevices() -> [AudioDevice] {
        return availableDevices
    }
    
    func setMicrophoneDevice(_ device: AudioDevice) throws {
        selectedMicrophoneDevice = device
        
        if microphoneEnabled {
            try setupMicrophoneCapture()
        }
    }
    
    // MARK: - Browser Audio Methods
    
    func enableBrowserAudioCapture() throws {
        try browserAudioCapture.startCapture()
    }
    
    func disableBrowserAudioCapture() {
        browserAudioCapture.stopCapture()
    }
    
    func selectBrowserApp(_ app: BrowserApp) throws {
        try browserAudioCapture.selectBrowserApp(app)
    }
    
    func getAvailableBrowserApps() -> [BrowserApp] {
        return browserAudioCapture.availableBrowserApps
    }
    
    // MARK: - Monitoring
    
    func startMonitoring() {
        guard !isMonitoring else { return }
        
        isMonitoring = true
        
        levelUpdateTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.updateAudioLevels()
            }
        }
    }
    
    func stopMonitoring() async {
        guard isMonitoring else { return }
        
        isMonitoring = false
        levelUpdateTimer?.invalidate()
        levelUpdateTimer = nil
        
        audioEngine?.stop()
        removeAllTaps()
        browserAudioCapture.stopCapture()
    }
    
    // MARK: - Private Methods
    
    private func setupAudioEngine() {
        audioEngine = AVAudioEngine()
    }
    
    private func setupSystemAudioCapture() throws {
        guard let engine = audioEngine else {
            throw AudioManagerError.engineNotInitialized
        }
        
        // Remove existing tap
        removeSystemAudioTap()
        
        // For system audio, we'll use the browser audio capture
        // which provides better isolation of browser tab audio
        try browserAudioCapture.startCapture()
        
        // Start engine if not running
        if !engine.isRunning {
            try engine.start()
        }
    }
    
    private func setupMicrophoneCapture() throws {
        guard let engine = audioEngine else {
            throw AudioManagerError.engineNotInitialized
        }
        
        // Set microphone device if specified
        if let device = selectedMicrophoneDevice {
            try setAudioInputDevice(device)
        }
        
        // Remove existing microphone tap
        removeMicrophoneTap()
        
        // Setup microphone input tap
        let inputNode = engine.inputNode
        let inputFormat = inputNode.outputFormat(forBus: 0)
        
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: inputFormat) { [weak self] buffer, time in
            Task { @MainActor [weak self] in
                self?.processMicrophoneAudio(buffer, at: time)
            }
        }
        
        // Start engine if not running
        if !engine.isRunning {
            try engine.start()
        }
    }
    
    private func setAudioInputDevice(_ device: AudioDevice) throws {
        // On macOS, we use Core Audio to set the input device
        // This is a simplified implementation - in practice you'd use AudioObjectSetPropertyData
        print("Setting audio input device: \(device.name)")
    }
    
    private func removeSystemAudioTap() {
        browserAudioCapture.stopCapture()
    }
    
    private func removeMicrophoneTap() {
        guard let engine = audioEngine else { return }
        
        engine.inputNode.removeTap(onBus: 0)
    }
    
    private func removeAllTaps() {
        removeSystemAudioTap()
        removeMicrophoneTap()
    }
    
    private func processMicrophoneAudio(_ buffer: AVAudioPCMBuffer, at time: AVAudioTime) {
        let level = calculateAudioLevel(buffer)
        audioLevels.microphoneLevel = level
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
    
    private func updateAudioLevels() {
        // Update system audio level from browser capture
        audioLevels.systemAudioLevel = browserAudioCapture.browserAudioLevel
        
        // Microphone level is updated in real-time via the tap
        // Browser audio level is updated by the BrowserAudioCapture
    }
    
    private func loadAvailableDevices() {
        audioQueue.async { [weak self] in
            guard let self = self else { return }
            
            let devices = self.enumerateAudioDevices()
            
            DispatchQueue.main.async {
                self.availableDevices = devices
            }
        }
    }
    
    private func enumerateAudioDevices() -> [AudioDevice] {
        var devices: [AudioDevice] = []
        
        // On macOS, we'd use Core Audio to enumerate devices
        // For now, add a default built-in microphone
        devices.append(AudioDevice(
            id: "builtin-microphone",
            name: "Built-in Microphone",
            isDefault: true
        ))
        
        // Add external microphone if available
        devices.append(AudioDevice(
            id: "external-microphone",
            name: "External Microphone",
            isDefault: false
        ))
        
        return devices
    }
    
    // MARK: - Audio Buffer Access for Recording
    
    func getCurrentSystemAudioBuffer() -> AVAudioPCMBuffer? {
        return browserAudioCapture.getCurrentAudioBuffer()
    }
    
    func getSystemAudioFormat() -> AVAudioFormat? {
        return browserAudioCapture.getAudioFormat()
    }
}

