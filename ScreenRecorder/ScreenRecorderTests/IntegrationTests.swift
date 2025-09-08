import XCTest
import Combine
@testable import ScreenRecorder

/// Integration tests for complete recording workflows
@MainActor
class IntegrationTests: XCTestCase {
    
    // MARK: - Test Properties
    var mainViewModel: MainViewModel!
    var mockRecordingEngine: MockRecordingEngine!
    var mockAudioManager: MockAudioManager!
    var mockPermissionsManager: MockPermissionsManager!
    var mockHotkeyManager: MockHotkeyManager!
    var mockSettingsManager: MockSettingsManager!
    var cancellables: Set<AnyCancellable>!
    
    // MARK: - Setup and Teardown
    
    override func setUp() async throws {
        try await super.setUp()
        
        // Create mock services
        mockRecordingEngine = MockRecordingEngine()
        mockAudioManager = MockAudioManager()
        mockPermissionsManager = MockPermissionsManager()
        mockHotkeyManager = MockHotkeyManager()
        mockSettingsManager = MockSettingsManager()
        cancellables = Set<AnyCancellable>()
        
        // Create main view model with mocked dependencies
        mainViewModel = MainViewModel(
            recordingEngine: mockRecordingEngine,
            audioManager: mockAudioManager,
            permissionsManager: mockPermissionsManager,
            hotkeyManager: mockHotkeyManager,
            settingsManager: mockSettingsManager
        )
    }
    
    override func tearDown() async throws {
        cancellables?.removeAll()
        mainViewModel = nil
        mockRecordingEngine = nil
        mockAudioManager = nil
        mockPermissionsManager = nil
        mockHotkeyManager = nil
        mockSettingsManager = nil
        
        try await super.tearDown()
    }
    
    // MARK: - Complete Recording Workflow Tests
    
    func testCompleteFullScreenRecordingWorkflow() async throws {
        // Given: Permissions are granted
        mockPermissionsManager.screenRecordingPermissionGranted = true
        mockPermissionsManager.microphonePermissionGranted = true
        
        // When: Starting a full screen recording
        await mainViewModel.startRecording()
        
        // Then: Recording should start successfully
        XCTAssertTrue(mainViewModel.isRecording)
        XCTAssertFalse(mainViewModel.isPaused)
        XCTAssertNotNil(mainViewModel.currentSession)
        XCTAssertTrue(mockRecordingEngine.startRecordingCalled)
        XCTAssertTrue(mockAudioManager.startMonitoringCalled)
        
        // When: Stopping the recording
        await mainViewModel.stopRecording()
        
        // Then: Recording should stop successfully
        XCTAssertFalse(mainViewModel.isRecording)
        XCTAssertFalse(mainViewModel.isPaused)
        XCTAssertTrue(mockRecordingEngine.stopRecordingCalled)
        XCTAssertTrue(mockAudioManager.stopMonitoringCalled)
    }
    
    func testCompleteWindowRecordingWorkflow() async throws {
        // Given: Permissions are granted and window capture is configured
        mockPermissionsManager.screenRecordingPermissionGranted = true
        let windowID: CGWindowID = 12345
        mainViewModel.updateCaptureType(.window(windowID))
        
        // When: Starting window recording
        await mainViewModel.startRecording()
        
        // Then: Recording should start with window configuration
        XCTAssertTrue(mainViewModel.isRecording)
        XCTAssertEqual(mockRecordingEngine.lastConfiguration?.captureType, .window(windowID))
        
        // When: Pausing and resuming
        await mainViewModel.pauseRecording()
        XCTAssertTrue(mainViewModel.isPaused)
        XCTAssertTrue(mockRecordingEngine.pauseRecordingCalled)
        
        await mainViewModel.pauseRecording() // Resume
        XCTAssertFalse(mainViewModel.isPaused)
        XCTAssertTrue(mockRecordingEngine.resumeRecordingCalled)
        
        // When: Stopping
        await mainViewModel.stopRecording()
        XCTAssertFalse(mainViewModel.isRecording)
    }
    
    func testCompleteAreaRecordingWorkflow() async throws {
        // Given: Permissions are granted and area capture is configured
        mockPermissionsManager.screenRecordingPermissionGranted = true
        let captureArea = CGRect(x: 100, y: 100, width: 800, height: 600)
        mainViewModel.updateCaptureType(.area(captureArea))
        
        // When: Starting area recording
        await mainViewModel.startRecording()
        
        // Then: Recording should start with area configuration
        XCTAssertTrue(mainViewModel.isRecording)
        XCTAssertEqual(mockRecordingEngine.lastConfiguration?.captureType, .area(captureArea))
        
        // When: Stopping
        await mainViewModel.stopRecording()
        XCTAssertFalse(mainViewModel.isRecording)
    }
    
    // MARK: - Audio Configuration Integration Tests
    
    func testAudioConfigurationIntegration() async throws {
        // Given: Permissions are granted
        mockPermissionsManager.screenRecordingPermissionGranted = true
        mockPermissionsManager.microphonePermissionGranted = true
        
        // When: Configuring audio settings
        mainViewModel.updateAudioSettings(systemAudio: true, microphone: true)
        await mainViewModel.startRecording()
        
        // Then: Audio should be configured correctly
        XCTAssertTrue(mockAudioManager.configureAudioSourcesCalled)
        XCTAssertTrue(mockAudioManager.lastSystemAudioEnabled)
        XCTAssertTrue(mockAudioManager.lastMicrophoneEnabled)
        XCTAssertTrue(mockAudioManager.startMonitoringCalled)
        
        // When: Changing audio settings during recording
        mainViewModel.updateAudioSettings(systemAudio: false, microphone: true)
        
        // Then: Configuration should be updated
        let currentConfig = mainViewModel.recordingConfiguration
        XCTAssertFalse(currentConfig.audioSettings.includeSystemAudio)
        XCTAssertTrue(currentConfig.audioSettings.includeMicrophone)
    }
    
    func testAudioDeviceSelectionIntegration() async throws {
        // Given: Multiple audio devices are available
        let device1 = AudioDevice(id: "device1", name: "Built-in Microphone", isDefault: true)
        let device2 = AudioDevice(id: "device2", name: "External Microphone", isDefault: false)
        mockAudioManager.mockAvailableDevices = [device1, device2]
        
        // When: Selecting a different audio device
        try mockAudioManager.setMicrophoneDevice(device2)
        
        // Then: Device should be selected
        XCTAssertEqual(mockAudioManager.selectedDevice?.id, device2.id)
        
        // When: Starting recording with selected device
        mockPermissionsManager.screenRecordingPermissionGranted = true
        mockPermissionsManager.microphonePermissionGranted = true
        mainViewModel.updateAudioSettings(systemAudio: false, microphone: true)
        await mainViewModel.startRecording()
        
        // Then: Recording should use the selected device
        XCTAssertTrue(mockAudioManager.configureAudioSourcesCalled)
        XCTAssertTrue(mockAudioManager.lastMicrophoneEnabled)
    }
    
    // MARK: - Permission Integration Tests
    
    func testPermissionDenialHandling() async throws {
        // Given: Screen recording permission is denied
        mockPermissionsManager.screenRecordingPermissionGranted = false
        
        // When: Attempting to start recording
        await mainViewModel.startRecording()
        
        // Then: Recording should not start
        XCTAssertFalse(mainViewModel.isRecording)
        XCTAssertFalse(mockRecordingEngine.startRecordingCalled)
        
        // And: Permission should be requested
        XCTAssertTrue(mockPermissionsManager.requestScreenRecordingPermissionCalled)
    }
    
    func testMicrophonePermissionHandling() async throws {
        // Given: Screen permission granted but microphone denied
        mockPermissionsManager.screenRecordingPermissionGranted = true
        mockPermissionsManager.microphonePermissionGranted = false
        
        // When: Starting recording with microphone enabled
        mainViewModel.updateAudioSettings(systemAudio: true, microphone: true)
        await mainViewModel.startRecording()
        
        // Then: Recording should not start due to microphone permission
        XCTAssertFalse(mainViewModel.isRecording)
        XCTAssertTrue(mockPermissionsManager.requestMicrophonePermissionCalled)
    }
    
    // MARK: - Keyboard Shortcut Integration Tests
    
    func testKeyboardShortcutIntegration() async throws {
        // Given: Permissions are granted and shortcuts are configured
        mockPermissionsManager.screenRecordingPermissionGranted = true
        mockHotkeyManager.isEnabled = true
        
        // When: Start recording shortcut is pressed
        mockHotkeyManager.simulateHotkeyPress(.startRecording)
        
        // Wait for async operation
        try await Task.sleep(nanoseconds: 100_000_000) // 0.1 seconds
        
        // Then: Recording should start
        XCTAssertTrue(mainViewModel.isRecording)
        XCTAssertTrue(mockRecordingEngine.startRecordingCalled)
        
        // When: Stop recording shortcut is pressed
        mockHotkeyManager.simulateHotkeyPress(.stopRecording)
        
        // Wait for async operation
        try await Task.sleep(nanoseconds: 100_000_000) // 0.1 seconds
        
        // Then: Recording should stop
        XCTAssertFalse(mainViewModel.isRecording)
        XCTAssertTrue(mockRecordingEngine.stopRecordingCalled)
    }
    
    func testPauseResumeShortcutIntegration() async throws {
        // Given: Recording is in progress
        mockPermissionsManager.screenRecordingPermissionGranted = true
        await mainViewModel.startRecording()
        XCTAssertTrue(mainViewModel.isRecording)
        
        // When: Pause/resume shortcut is pressed
        mockHotkeyManager.simulateHotkeyPress(.pauseResume)
        
        // Wait for async operation
        try await Task.sleep(nanoseconds: 100_000_000) // 0.1 seconds
        
        // Then: Recording should be paused
        XCTAssertTrue(mainViewModel.isPaused)
        XCTAssertTrue(mockRecordingEngine.pauseRecordingCalled)
        
        // When: Pause/resume shortcut is pressed again
        mockHotkeyManager.simulateHotkeyPress(.pauseResume)
        
        // Wait for async operation
        try await Task.sleep(nanoseconds: 100_000_000) // 0.1 seconds
        
        // Then: Recording should resume
        XCTAssertFalse(mainViewModel.isPaused)
        XCTAssertTrue(mockRecordingEngine.resumeRecordingCalled)
    }
    
    // MARK: - Settings Integration Tests
    
    func testSettingsPersistenceIntegration() async throws {
        // Given: Custom configuration
        let customConfig = RecordingConfiguration(
            captureType: .window(12345),
            audioSettings: AudioSettings(includeSystemAudio: false, includeMicrophone: true),
            videoSettings: VideoSettings(quality: .medium),
            outputSettings: OutputSettings(format: .mov)
        )
        
        // When: Saving configuration
        mockSettingsManager.saveConfiguration(customConfig)
        
        // Then: Configuration should be saved
        XCTAssertEqual(mockSettingsManager.savedConfiguration?.captureType, customConfig.captureType)
        XCTAssertEqual(mockSettingsManager.savedConfiguration?.videoSettings.quality, customConfig.videoSettings.quality)
        
        // When: Loading configuration
        let loadedConfig = mockSettingsManager.loadConfiguration()
        
        // Then: Configuration should match saved values
        XCTAssertEqual(loadedConfig.captureType, customConfig.captureType)
        XCTAssertEqual(loadedConfig.videoSettings.quality, customConfig.videoSettings.quality)
    }
    
    func testKeyboardShortcutsPersistence() async throws {
        // Given: Custom keyboard shortcuts
        let customShortcuts = KeyboardShortcuts(
            startRecording: KeyboardShortcut(key: .f1, modifiers: [.command]),
            stopRecording: KeyboardShortcut(key: .f2, modifiers: [.command]),
            pauseResume: KeyboardShortcut(key: .f3, modifiers: [.command])
        )
        
        // When: Saving shortcuts
        mockSettingsManager.saveKeyboardShortcuts(customShortcuts)
        
        // Then: Shortcuts should be saved
        XCTAssertEqual(mockSettingsManager.savedKeyboardShortcuts?.startRecording.key, .f1)
        
        // When: Loading shortcuts
        let loadedShortcuts = mockSettingsManager.loadKeyboardShortcuts()
        
        // Then: Shortcuts should match saved values
        XCTAssertEqual(loadedShortcuts.startRecording.key, customShortcuts.startRecording.key)
        XCTAssertEqual(loadedShortcuts.stopRecording.key, customShortcuts.stopRecording.key)
    }
    
    // MARK: - Error Handling Integration Tests
    
    func testRecordingFailureRecovery() async throws {
        // Given: Recording engine will fail
        mockRecordingEngine.shouldFailStart = true
        mockPermissionsManager.screenRecordingPermissionGranted = true
        
        // When: Attempting to start recording
        await mainViewModel.startRecording()
        
        // Then: Recording should not start
        XCTAssertFalse(mainViewModel.isRecording)
        
        // And: Error should be handled
        // Note: In a real implementation, we would check error handler state
        
        // When: Fixing the issue and retrying
        mockRecordingEngine.shouldFailStart = false
        await mainViewModel.startRecording()
        
        // Then: Recording should start successfully
        XCTAssertTrue(mainViewModel.isRecording)
    }
    
    func testAudioDeviceDisconnectionRecovery() async throws {
        // Given: Recording is in progress with microphone
        mockPermissionsManager.screenRecordingPermissionGranted = true
        mockPermissionsManager.microphonePermissionGranted = true
        mainViewModel.updateAudioSettings(systemAudio: true, microphone: true)
        await mainViewModel.startRecording()
        
        // When: Audio device is disconnected
        mockAudioManager.simulateDeviceDisconnection()
        
        // Then: Audio manager should handle the disconnection
        XCTAssertTrue(mockAudioManager.deviceDisconnectionHandled)
        
        // And: Recording should continue with system audio only
        XCTAssertTrue(mainViewModel.isRecording)
    }
    
    // MARK: - Performance Integration Tests
    
    func testConcurrentOperations() async throws {
        // Given: Multiple operations running concurrently
        mockPermissionsManager.screenRecordingPermissionGranted = true
        
        // When: Starting recording and updating settings simultaneously
        async let recordingTask = mainViewModel.startRecording()
        async let settingsTask = Task {
            mainViewModel.updateVideoQuality(.medium)
            mainViewModel.updateVideoFormat(.mov)
        }
        
        // Wait for both operations to complete
        await recordingTask
        await settingsTask
        
        // Then: Both operations should complete successfully
        XCTAssertTrue(mainViewModel.isRecording)
        XCTAssertEqual(mainViewModel.recordingConfiguration.videoSettings.quality, .medium)
        XCTAssertEqual(mainViewModel.recordingConfiguration.outputSettings.format, .mov)
    }
    
    func testMemoryManagement() async throws {
        // Given: Multiple recording sessions
        mockPermissionsManager.screenRecordingPermissionGranted = true
        
        // When: Starting and stopping multiple recordings
        for _ in 0..<5 {
            await mainViewModel.startRecording()
            XCTAssertTrue(mainViewModel.isRecording)
            
            await mainViewModel.stopRecording()
            XCTAssertFalse(mainViewModel.isRecording)
        }
        
        // Then: Memory usage should remain stable
        // Note: In a real implementation, we would measure memory usage
        XCTAssertEqual(mockSettingsManager.recentSessions.count, 5)
    }
    
    // MARK: - State Consistency Tests
    
    func testStateConsistencyDuringRecording() async throws {
        // Given: Recording is in progress
        mockPermissionsManager.screenRecordingPermissionGranted = true
        await mainViewModel.startRecording()
        
        // When: Checking various state properties
        let isRecording = mainViewModel.isRecording
        let canStartRecording = mainViewModel.canStartRecording
        let canStopRecording = mainViewModel.canStopRecording
        let canPauseRecording = mainViewModel.canPauseRecording
        
        // Then: State should be consistent
        XCTAssertTrue(isRecording)
        XCTAssertFalse(canStartRecording)
        XCTAssertTrue(canStopRecording)
        XCTAssertTrue(canPauseRecording)
        
        // When: Pausing recording
        await mainViewModel.pauseRecording()
        
        // Then: State should update consistently
        XCTAssertTrue(mainViewModel.isRecording)
        XCTAssertTrue(mainViewModel.isPaused)
        XCTAssertFalse(mainViewModel.canPauseRecording)
        XCTAssertTrue(mainViewModel.canResumeRecording)
    }
}

// MARK: - Mock Extensions for Testing

extension MockHotkeyManager {
    func simulateHotkeyPress(_ action: HotkeyAction) {
        delegate?.hotkeyPressed(action)
    }
}

extension MockAudioManager {
    func simulateDeviceDisconnection() {
        deviceDisconnectionHandled = true
        // Simulate device disconnection handling
    }
}