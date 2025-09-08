import Foundation
import Combine
@testable import ScreenRecorder

// MARK: - Mock Recording Engine
@MainActor
class MockRecordingEngine: ObservableObject, RecordingEngineProtocol {
    @Published private(set) var isRecording: Bool = false
    @Published private(set) var isPaused: Bool = false
    @Published private(set) var currentSession: RecordingSession?
    
    weak var recordingDelegate: RecordingEngineDelegate?
    
    // Mock properties
    var startRecordingCalled = false
    var stopRecordingCalled = false
    var pauseRecordingCalled = false
    var resumeRecordingCalled = false
    var shouldFailStart = false
    var shouldFailStop = false
    var lastConfiguration: RecordingConfiguration?
    
    func startRecording(configuration: RecordingConfiguration) async throws {
        startRecordingCalled = true
        lastConfiguration = configuration
        
        if shouldFailStart {
            throw RecordingError.captureSessionFailed("Mock recording failure")
        }
        
        isRecording = true
        isPaused = false
        currentSession = RecordingSession(configuration: configuration)
        
        if let session = currentSession {
            recordingDelegate?.recordingDidStart(session)
        }
    }
    
    func stopRecording() async throws {
        stopRecordingCalled = true
        
        if shouldFailStop {
            throw RecordingError.captureSessionFailed("Mock stop failure")
        }
        
        isRecording = false
        isPaused = false
        
        if let session = currentSession {
            var completedSession = session
            completedSession.complete(outputURL: URL(fileURLWithPath: "/tmp/test.mp4"))
            currentSession = completedSession
            recordingDelegate?.recordingDidStop(completedSession)
        }
    }
    
    func pauseRecording() async throws {
        pauseRecordingCalled = true
        isPaused = true
        
        if let session = currentSession {
            recordingDelegate?.recordingDidPause(session)
        }
    }
    
    func resumeRecording() async throws {
        resumeRecordingCalled = true
        isPaused = false
        
        if let session = currentSession {
            recordingDelegate?.recordingDidResume(session)
        }
    }
    
    func reset() {
        startRecordingCalled = false
        stopRecordingCalled = false
        pauseRecordingCalled = false
        resumeRecordingCalled = false
        shouldFailStart = false
        shouldFailStop = false
        lastConfiguration = nil
        isRecording = false
        isPaused = false
        currentSession = nil
    }
}

// MARK: - Mock Audio Manager
@MainActor
class MockAudioManager: ObservableObject, AudioManagerProtocol {
    @Published private(set) var audioLevels: AudioLevels = AudioLevels()
    @Published private(set) var availableDevices: [AudioDevice] = []
    @Published private(set) var isMonitoring: Bool = false
    
    // Mock properties
    var configureAudioSourcesCalled = false
    var startMonitoringCalled = false
    var stopMonitoringCalled = false
    var lastSystemAudioEnabled = false
    var lastMicrophoneEnabled = false
    var selectedDevice: AudioDevice?
    var mockAvailableDevices: [AudioDevice] = []
    var deviceDisconnectionHandled = false
    
    init() {
        // Setup default mock devices
        mockAvailableDevices = [
            AudioDevice(id: "default", name: "Default Microphone", isDefault: true),
            AudioDevice(id: "builtin", name: "Built-in Microphone", isDefault: false)
        ]
        availableDevices = mockAvailableDevices
    }
    
    func configureAudioSources(systemAudio: Bool, microphone: Bool) throws {
        configureAudioSourcesCalled = true
        lastSystemAudioEnabled = systemAudio
        lastMicrophoneEnabled = microphone
    }
    
    func getAvailableAudioDevices() -> [AudioDevice] {
        return mockAvailableDevices
    }
    
    func setMicrophoneDevice(_ device: AudioDevice) throws {
        guard mockAvailableDevices.contains(where: { $0.id == device.id }) else {
            throw NSError(domain: "MockAudioManager", code: 1, userInfo: [NSLocalizedDescriptionKey: "Device not found"])
        }
        selectedDevice = device
    }
    
    func startMonitoring() {
        startMonitoringCalled = true
        isMonitoring = true
    }
    
    func stopMonitoring() {
        stopMonitoringCalled = true
        isMonitoring = false
    }
    
    func reset() {
        configureAudioSourcesCalled = false
        startMonitoringCalled = false
        stopMonitoringCalled = false
        lastSystemAudioEnabled = false
        lastMicrophoneEnabled = false
        selectedDevice = nil
        isMonitoring = false
        deviceDisconnectionHandled = false
    }
}

// MARK: - Mock Permissions Manager
@MainActor
class MockPermissionsManager: ObservableObject, PermissionsManagerProtocol {
    @Published private(set) var screenRecordingPermissionStatus: PermissionStatus = .notDetermined
    @Published private(set) var microphonePermissionStatus: PermissionStatus = .notDetermined
    
    // Mock properties
    var screenRecordingPermissionGranted = false
    var microphonePermissionGranted = false
    var requestScreenRecordingPermissionCalled = false
    var requestMicrophonePermissionCalled = false
    
    func requestScreenRecordingPermission() async -> Bool {
        requestScreenRecordingPermissionCalled = true
        screenRecordingPermissionStatus = screenRecordingPermissionGranted ? .authorized : .denied
        return screenRecordingPermissionGranted
    }
    
    func requestMicrophonePermission() async -> Bool {
        requestMicrophonePermissionCalled = true
        microphonePermissionStatus = microphonePermissionGranted ? .authorized : .denied
        return microphonePermissionGranted
    }
    
    nonisolated func checkScreenRecordingPermission() -> Bool {
        return screenRecordingPermissionGranted
    }
    
    nonisolated func checkMicrophonePermission() -> Bool {
        return microphonePermissionGranted
    }
    
    nonisolated func openSystemPreferences(for permission: PermissionType) {
        // Mock implementation - no-op
    }
    
    func reset() {
        screenRecordingPermissionGranted = false
        microphonePermissionGranted = false
        requestScreenRecordingPermissionCalled = false
        requestMicrophonePermissionCalled = false
        screenRecordingPermissionStatus = .notDetermined
        microphonePermissionStatus = .notDetermined
    }
}

// MARK: - Mock Hotkey Manager
@MainActor
class MockHotkeyManager: ObservableObject, HotkeyManagerProtocol {
    @Published var isEnabled: Bool = true
    @Published var shortcuts: KeyboardShortcuts = KeyboardShortcuts()
    
    weak var delegate: HotkeyManagerDelegate?
    
    // Mock properties
    var registerHotkeysCalled = false
    var unregisterHotkeysCalled = false
    var updateShortcutCalled = false
    var lastUpdatedAction: HotkeyAction?
    var lastUpdatedShortcut: KeyboardShortcut?
    
    func registerHotkeys() throws {
        registerHotkeysCalled = true
    }
    
    func unregisterHotkeys() {
        unregisterHotkeysCalled = true
    }
    
    func updateShortcut(for action: HotkeyAction, shortcut: KeyboardShortcut) throws {
        updateShortcutCalled = true
        lastUpdatedAction = action
        lastUpdatedShortcut = shortcut
        
        switch action {
        case .startRecording:
            shortcuts.startRecording = shortcut
        case .stopRecording:
            shortcuts.stopRecording = shortcut
        case .pauseResume:
            shortcuts.pauseResume = shortcut
        }
    }
    
    func reset() {
        registerHotkeysCalled = false
        unregisterHotkeysCalled = false
        updateShortcutCalled = false
        lastUpdatedAction = nil
        lastUpdatedShortcut = nil
        isEnabled = true
        shortcuts = KeyboardShortcuts()
    }
}

// MARK: - Mock Settings Manager
@MainActor
class MockSettingsManager: ObservableObject, SettingsManagerProtocol {
    @Published var defaultConfiguration: RecordingConfiguration = RecordingConfiguration()
    @Published private(set) var recentSessions: [RecordingSession] = []
    @Published var keyboardShortcuts: KeyboardShortcuts = KeyboardShortcuts()
    
    // Mock properties
    var savedConfiguration: RecordingConfiguration?
    var savedKeyboardShortcuts: KeyboardShortcuts?
    var saveConfigurationCalled = false
    var loadConfigurationCalled = false
    var addRecentSessionCalled = false
    var clearRecentSessionsCalled = false
    
    func saveConfiguration(_ configuration: RecordingConfiguration) {
        saveConfigurationCalled = true
        savedConfiguration = configuration
        defaultConfiguration = configuration
    }
    
    func loadConfiguration() -> RecordingConfiguration {
        loadConfigurationCalled = true
        return savedConfiguration ?? defaultConfiguration
    }
    
    func addRecentSession(_ session: RecordingSession) {
        addRecentSessionCalled = true
        recentSessions.append(session)
        
        // Keep only last 10 sessions
        if recentSessions.count > 10 {
            recentSessions.removeFirst()
        }
    }
    
    func clearRecentSessions() {
        clearRecentSessionsCalled = true
        recentSessions.removeAll()
    }
    
    func saveKeyboardShortcuts(_ shortcuts: KeyboardShortcuts) {
        savedKeyboardShortcuts = shortcuts
        keyboardShortcuts = shortcuts
    }
    
    func loadKeyboardShortcuts() -> KeyboardShortcuts {
        return savedKeyboardShortcuts ?? keyboardShortcuts
    }
    
    func reset() {
        savedConfiguration = nil
        savedKeyboardShortcuts = nil
        saveConfigurationCalled = false
        loadConfigurationCalled = false
        addRecentSessionCalled = false
        clearRecentSessionsCalled = false
        defaultConfiguration = RecordingConfiguration()
        recentSessions.removeAll()
        keyboardShortcuts = KeyboardShortcuts()
    }
}

// MARK: - Mock Export Manager
@MainActor
class MockExportManager: ObservableObject, ExportManagerProtocol {
    @Published private(set) var isExporting: Bool = false
    @Published private(set) var exportProgress: Double = 0.0
    
    // Mock properties
    var exportRecordingCalled = false
    var cancelExportCalled = false
    var shouldFailExport = false
    var lastInputURL: URL?
    var lastOutputURL: URL?
    var lastFormat: VideoFormat?
    var lastQuality: VideoQuality?
    
    func exportRecording(
        from inputURL: URL,
        to outputURL: URL,
        format: VideoFormat,
        quality: VideoQuality
    ) async throws {
        exportRecordingCalled = true
        lastInputURL = inputURL
        lastOutputURL = outputURL
        lastFormat = format
        lastQuality = quality
        
        if shouldFailExport {
            throw RecordingError.exportFailed("Mock export failure")
        }
        
        isExporting = true
        
        // Simulate export progress
        for i in 0...10 {
            exportProgress = Double(i) / 10.0
            try await Task.sleep(nanoseconds: 10_000_000) // 0.01 seconds
        }
        
        isExporting = false
        exportProgress = 1.0
    }
    
    func cancelExport() {
        cancelExportCalled = true
        isExporting = false
        exportProgress = 0.0
    }
    
    func reset() {
        exportRecordingCalled = false
        cancelExportCalled = false
        shouldFailExport = false
        lastInputURL = nil
        lastOutputURL = nil
        lastFormat = nil
        lastQuality = nil
        isExporting = false
        exportProgress = 0.0
    }
}

// MARK: - Test Utilities

extension RecordingConfiguration: Equatable {
    public static func == (lhs: RecordingConfiguration, rhs: RecordingConfiguration) -> Bool {
        return lhs.captureType == rhs.captureType &&
               lhs.audioSettings == rhs.audioSettings &&
               lhs.videoSettings == rhs.videoSettings &&
               lhs.outputSettings == rhs.outputSettings
    }
}

extension AudioSettings: Equatable {
    public static func == (lhs: AudioSettings, rhs: AudioSettings) -> Bool {
        return lhs.includeSystemAudio == rhs.includeSystemAudio &&
               lhs.includeMicrophone == rhs.includeMicrophone &&
               lhs.microphoneDevice == rhs.microphoneDevice &&
               lhs.systemAudioVolume == rhs.systemAudioVolume &&
               lhs.microphoneVolume == rhs.microphoneVolume
    }
}

extension VideoSettings: Equatable {
    public static func == (lhs: VideoSettings, rhs: VideoSettings) -> Bool {
        return lhs.resolution == rhs.resolution &&
               lhs.frameRate == rhs.frameRate &&
               lhs.quality == rhs.quality
    }
}

extension OutputSettings: Equatable {
    public static func == (lhs: OutputSettings, rhs: OutputSettings) -> Bool {
        return lhs.format == rhs.format &&
               lhs.outputURL == rhs.outputURL
    }
}

extension CaptureType: Equatable {
    public static func == (lhs: CaptureType, rhs: CaptureType) -> Bool {
        switch (lhs, rhs) {
        case (.fullScreen, .fullScreen):
            return true
        case (.window(let lhsID), .window(let rhsID)):
            return lhsID == rhsID
        case (.area(let lhsRect), .area(let rhsRect)):
            return lhsRect == rhsRect
        default:
            return false
        }
    }
}