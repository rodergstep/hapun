import Foundation
import AVFoundation
import CoreAudio
import AudioToolbox

@MainActor
class AudioManager: ObservableObject, AudioManagerProtocol {
    
    // MARK: - Published Properties
    @Published private(set) var audioLevels: AudioLevels = AudioLevels()
    @Published private(set) var availableDevices: [AudioDevice] = []
    @Published private(set) var isMonitoring: Bool = false
    
    // MARK: - Private Properties
    private var audioEngine: AVAudioEngine?
    private var inputNode: AVAudioInputNode?
    private var levelTimer: Timer?
    private var currentMicrophoneDevice: AudioDevice?
    private var systemAudioEnabled: Bool = false
    private var microphoneEnabled: Bool = false
    
    // Audio level monitoring
    private var microphoneLevelMeter: AVAudioUnitEQFilterParameters?
    private var systemAudioLevelMeter: AVAudioUnitEQFilterParameters?
    
    // MARK: - Initialization
    init() {
        setupAudioEngine()
        updateAvailableDevices()
        setupAudioSessionNotifications()
    }
    
    deinit {
        // Note: We can't call async methods in deinit
        // The monitoring will be stopped when the object is deallocated
        NotificationCenter.default.removeObserver(self)
    }
    
    // MARK: - Public Methods
    
    func configureAudioSources(systemAudio: Bool, microphone: Bool) throws {
        systemAudioEnabled = systemAudio
        microphoneEnabled = microphone
        
        if microphoneEnabled && !checkMicrophonePermission() {
            throw AudioError.microphonePermissionDenied
        }
        
        try setupAudioConfiguration()
    }
    
    func getAvailableAudioDevices() -> [AudioDevice] {
        return availableDevices
    }
    
    func setMicrophoneDevice(_ device: AudioDevice) throws {
        guard availableDevices.contains(where: { $0.id == device.id }) else {
            throw AudioError.deviceNotFound(device.name)
        }
        
        currentMicrophoneDevice = device
        
        // If we're currently monitoring, restart with the new device
        if isMonitoring {
            stopMonitoring()
            try configureAudioSources(systemAudio: systemAudioEnabled, microphone: microphoneEnabled)
            startMonitoring()
        }
    }
    
    func startMonitoring() {
        guard !isMonitoring else { return }
        
        do {
            try startAudioEngine()
            startLevelMonitoring()
            isMonitoring = true
        } catch {
            print("Failed to start audio monitoring: \(error)")
        }
    }
    
    func stopMonitoring() {
        guard isMonitoring else { return }
        
        stopLevelMonitoring()
        stopAudioEngine()
        isMonitoring = false
    }
    
    // MARK: - Private Methods
    
    private func setupAudioEngine() {
        audioEngine = AVAudioEngine()
    }
    
    private func setupAudioConfiguration() throws {
        guard let engine = audioEngine else {
            throw AudioError.engineNotInitialized
        }
        
        // Stop engine if running
        if engine.isRunning {
            engine.stop()
        }
        
        // Reset engine
        engine.reset()
        
        if microphoneEnabled {
            try setupMicrophoneInput()
        }
        
        // System audio will be handled by ScreenCaptureKit during recording
        // Here we just validate the configuration
        if systemAudioEnabled {
            try validateSystemAudioConfiguration()
        }
    }
    
    private func setupMicrophoneInput() throws {
        guard let engine = audioEngine else {
            throw AudioError.engineNotInitialized
        }
        
        // On macOS, we don't need to configure AVAudioSession like on iOS
        // The audio engine will handle the audio session automatically
        
        // Set preferred input device if specified
        if let device = currentMicrophoneDevice {
            try setPreferredInputDevice(device)
        }
        
        // Get input node
        inputNode = engine.inputNode
        guard let inputNode = inputNode else {
            throw AudioError.noInputDevice
        }
        
        // Configure input format
        let inputFormat = inputNode.outputFormat(forBus: 0)
        
        // Install tap for level monitoring
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: inputFormat) { [weak self] buffer, _ in
            Task { @MainActor [weak self] in
                self?.processMicrophoneBuffer(buffer)
            }
        }
    }
    
    private func setPreferredInputDevice(_ device: AudioDevice) throws {
        // On macOS, we would typically use Core Audio APIs to set the input device
        // For now, we'll just validate that the device exists
        // In a full implementation, you would use AudioObjectSetPropertyData
        // to set the default input device
        
        if !availableDevices.contains(where: { $0.id == device.id }) {
            throw AudioError.deviceNotFound(device.name)
        }
        
        // Store the current device selection
        currentMicrophoneDevice = device
    }
    
    private func validateSystemAudioConfiguration() throws {
        // System audio capture is handled by ScreenCaptureKit
        // Here we just validate that the system supports it
        if #available(macOS 13.0, *) {
            // ScreenCaptureKit supports system audio capture
        } else {
            throw AudioError.systemAudioNotSupported
        }
    }
    
    private func startAudioEngine() throws {
        guard let engine = audioEngine else {
            throw AudioError.engineNotInitialized
        }
        
        if !engine.isRunning {
            try engine.start()
        }
    }
    
    private func stopAudioEngine() {
        guard let engine = audioEngine else { return }
        
        if engine.isRunning {
            engine.stop()
        }
        
        // Remove taps
        inputNode?.removeTap(onBus: 0)
    }
    
    private func startLevelMonitoring() {
        levelTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.updateAudioLevels()
            }
        }
    }
    
    private func stopLevelMonitoring() {
        levelTimer?.invalidate()
        levelTimer = nil
    }
    
    private func processMicrophoneBuffer(_ buffer: AVAudioPCMBuffer) {
        guard let channelData = buffer.floatChannelData else { return }
        
        let channelCount = Int(buffer.format.channelCount)
        let frameCount = Int(buffer.frameLength)
        
        var sum: Float = 0.0
        
        for channel in 0..<channelCount {
            let samples = channelData[channel]
            for frame in 0..<frameCount {
                sum += abs(samples[frame])
            }
        }
        
        let averageLevel = sum / Float(frameCount * channelCount)
        let dbLevel = 20 * log10(max(averageLevel, 0.000001)) // Avoid log(0)
        let normalizedLevel = max(0.0, min(1.0, (dbLevel + 60) / 60)) // Normalize -60dB to 0dB range
        
        // Update audio levels on main thread
        Task { @MainActor in
            self.audioLevels = AudioLevels(
                systemAudioLevel: self.audioLevels.systemAudioLevel,
                microphoneLevel: normalizedLevel
            )
        }
    }
    
    private func updateAudioLevels() {
        // System audio levels will be updated during recording
        // For now, we maintain the current system audio level
        // Microphone levels are updated in processMicrophoneBuffer
    }
    
    private func updateAvailableDevices() {
        var devices: [AudioDevice] = []
        
        // On macOS, we would use Core Audio APIs to enumerate audio devices
        // For now, we'll provide a basic implementation with common device types
        
        // Add default device
        let defaultDevice = AudioDevice(
            id: "default",
            name: "Default Microphone",
            isDefault: true
        )
        devices.append(defaultDevice)
        
        // Add built-in microphone
        let builtInDevice = AudioDevice(
            id: "builtin",
            name: "Built-in Microphone",
            isDefault: false
        )
        devices.append(builtInDevice)
        
        availableDevices = devices
        
        // Set current device to default if none selected
        if currentMicrophoneDevice == nil {
            currentMicrophoneDevice = devices.first { $0.isDefault }
        }
    }
    
    private func setupAudioSessionNotifications() {
        // On macOS, we would listen for Core Audio property changes
        // For now, we'll skip this and rely on manual device refresh
        // In a full implementation, you would register for kAudioHardwarePropertyDevices
        // and other Core Audio notifications
    }
    
    @objc private func audioSessionRouteChanged(_ notification: Notification) {
        Task { @MainActor in
            updateAvailableDevices()
            
            // Restart monitoring if device changed
            if isMonitoring {
                stopMonitoring()
                do {
                    try configureAudioSources(systemAudio: systemAudioEnabled, microphone: microphoneEnabled)
                    startMonitoring()
                } catch {
                    print("Failed to restart audio monitoring after route change: \(error)")
                }
            }
        }
    }
    
    @objc private func audioSessionInterrupted(_ notification: Notification) {
        // macOS doesn't have the same interruption model as iOS
        // Audio interruptions are handled differently on macOS
    }
    
    private func checkMicrophonePermission() -> Bool {
        return AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
    }
}

// MARK: - Audio Error Types
extension AudioManager {
    enum AudioError: LocalizedError {
        case engineNotInitialized
        case microphonePermissionDenied
        case noInputDevice
        case deviceNotFound(String)
        case systemAudioNotSupported
        case configurationFailed(String)
        case monitoringFailed(String)
        
        var errorDescription: String? {
            switch self {
            case .engineNotInitialized:
                return "Audio engine is not initialized"
            case .microphonePermissionDenied:
                return "Microphone permission is required for audio recording"
            case .noInputDevice:
                return "No audio input device is available"
            case .deviceNotFound(let name):
                return "Audio device '\(name)' was not found"
            case .systemAudioNotSupported:
                return "System audio capture is not supported on this macOS version"
            case .configurationFailed(let message):
                return "Audio configuration failed: \(message)"
            case .monitoringFailed(let message):
                return "Audio monitoring failed: \(message)"
            }
        }
        
        var recoverySuggestion: String? {
            switch self {
            case .engineNotInitialized:
                return "Restart the application or contact support"
            case .microphonePermissionDenied:
                return "Grant microphone permission in System Preferences > Security & Privacy > Privacy > Microphone"
            case .noInputDevice:
                return "Connect a microphone or audio input device"
            case .deviceNotFound:
                return "Check that the audio device is connected and try again"
            case .systemAudioNotSupported:
                return "Update to macOS 13.0 or later for system audio capture support"
            case .configurationFailed, .monitoringFailed:
                return "Check audio device connections and try again"
            }
        }
    }
}

// MARK: - Audio Manager Extensions
extension AudioManager {
    
    var hasValidMicrophoneDevice: Bool {
        return currentMicrophoneDevice != nil && microphoneEnabled
    }
    
    var isSystemAudioEnabled: Bool {
        return systemAudioEnabled
    }
    
    var isMicrophoneEnabled: Bool {
        return microphoneEnabled
    }
    
    var currentMicrophone: AudioDevice? {
        return currentMicrophoneDevice
    }
    
    func getMicrophoneLevel() -> Float {
        return audioLevels.microphoneLevel
    }
    
    func getSystemAudioLevel() -> Float {
        return audioLevels.systemAudioLevel
    }
    
    func resetAudioLevels() {
        audioLevels = AudioLevels()
    }
    
    func validateAudioConfiguration() throws {
        if microphoneEnabled && !checkMicrophonePermission() {
            throw AudioError.microphonePermissionDenied
        }
        
        if microphoneEnabled && currentMicrophoneDevice == nil {
            throw AudioError.noInputDevice
        }
        
        if systemAudioEnabled {
            try validateSystemAudioConfiguration()
        }
    }
    
    func getAudioConfigurationSummary() -> String {
        var summary: [String] = []
        
        if systemAudioEnabled {
            summary.append("System Audio")
        }
        
        if microphoneEnabled {
            let deviceName = currentMicrophoneDevice?.name ?? "Unknown Device"
            summary.append("Microphone (\(deviceName))")
        }
        
        if summary.isEmpty {
            return "No audio sources configured"
        }
        
        return summary.joined(separator: " + ")
    }
}