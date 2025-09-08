import XCTest
import AVFoundation
@testable import ScreenRecorder

@MainActor
final class AudioManagerTests: XCTestCase {
    
    var audioManager: AudioManager!
    
    override func setUp() async throws {
        try await super.setUp()
        audioManager = AudioManager()
    }
    
    override func tearDown() async throws {
        audioManager.stopMonitoring()
        audioManager = nil
        try await super.tearDown()
    }
    
    // MARK: - Initialization Tests
    
    func testInitialization() {
        XCTAssertNotNil(audioManager)
        XCTAssertFalse(audioManager.isMonitoring)
        XCTAssertEqual(audioManager.audioLevels.systemAudioLevel, 0.0)
        XCTAssertEqual(audioManager.audioLevels.microphoneLevel, 0.0)
    }
    
    func testInitialAudioLevels() {
        let levels = audioManager.audioLevels
        XCTAssertEqual(levels.systemAudioLevel, 0.0)
        XCTAssertEqual(levels.microphoneLevel, 0.0)
        XCTAssertTrue(levels.timestamp.timeIntervalSinceNow < 1.0)
    }
    
    // MARK: - Device Enumeration Tests
    
    func testGetAvailableAudioDevices() {
        let devices = audioManager.getAvailableAudioDevices()
        
        // Should have at least one device (default)
        XCTAssertFalse(devices.isEmpty)
        
        // Should have a default device
        XCTAssertTrue(devices.contains { $0.isDefault })
        
        // All devices should have valid IDs and names
        for device in devices {
            XCTAssertFalse(device.id.isEmpty)
            XCTAssertFalse(device.name.isEmpty)
        }
    }
    
    func testAvailableDevicesProperty() {
        let devices = audioManager.availableDevices
        XCTAssertFalse(devices.isEmpty)
        
        // Should match the result from getAvailableAudioDevices
        let methodDevices = audioManager.getAvailableAudioDevices()
        XCTAssertEqual(devices.count, methodDevices.count)
    }
    
    // MARK: - Device Selection Tests
    
    func testSetMicrophoneDevice() throws {
        let devices = audioManager.availableDevices
        guard let firstDevice = devices.first else {
            XCTFail("No audio devices available for testing")
            return
        }
        
        // Should be able to set a valid device
        XCTAssertNoThrow(try audioManager.setMicrophoneDevice(firstDevice))
        XCTAssertEqual(audioManager.currentMicrophone?.id, firstDevice.id)
    }
    
    func testSetInvalidMicrophoneDevice() {
        let invalidDevice = AudioDevice(id: "invalid-id", name: "Invalid Device")
        
        // Should throw error for invalid device
        XCTAssertThrowsError(try audioManager.setMicrophoneDevice(invalidDevice)) { error in
            if let audioError = error as? AudioManager.AudioError {
                switch audioError {
                case .deviceNotFound:
                    break // Expected error
                default:
                    XCTFail("Unexpected error type: \(audioError)")
                }
            } else {
                XCTFail("Expected AudioManager.AudioError")
            }
        }
    }
    
    // MARK: - Audio Configuration Tests
    
    func testConfigureAudioSourcesSystemOnly() throws {
        // Configure system audio only
        try audioManager.configureAudioSources(systemAudio: true, microphone: false)
        
        XCTAssertTrue(audioManager.isSystemAudioEnabled)
        XCTAssertFalse(audioManager.isMicrophoneEnabled)
    }
    
    func testConfigureAudioSourcesMicrophoneOnly() throws {
        // This test may fail if microphone permission is not granted
        // We'll catch the permission error and skip the test
        do {
            try audioManager.configureAudioSources(systemAudio: false, microphone: true)
            XCTAssertFalse(audioManager.isSystemAudioEnabled)
            XCTAssertTrue(audioManager.isMicrophoneEnabled)
        } catch AudioManager.AudioError.microphonePermissionDenied {
            // Skip test if permission not granted
            throw XCTSkip("Microphone permission not granted - skipping test")
        }
    }
    
    func testConfigureAudioSourcesBoth() throws {
        do {
            try audioManager.configureAudioSources(systemAudio: true, microphone: true)
            XCTAssertTrue(audioManager.isSystemAudioEnabled)
            XCTAssertTrue(audioManager.isMicrophoneEnabled)
        } catch AudioManager.AudioError.microphonePermissionDenied {
            throw XCTSkip("Microphone permission not granted - skipping test")
        }
    }
    
    func testConfigureAudioSourcesNeither() throws {
        try audioManager.configureAudioSources(systemAudio: false, microphone: false)
        
        XCTAssertFalse(audioManager.isSystemAudioEnabled)
        XCTAssertFalse(audioManager.isMicrophoneEnabled)
    }
    
    // MARK: - Monitoring Tests
    
    func testStartStopMonitoring() {
        XCTAssertFalse(audioManager.isMonitoring)
        
        // Start monitoring
        audioManager.startMonitoring()
        
        // Note: Monitoring may not start if audio configuration is invalid
        // We test that the method doesn't crash
        
        // Stop monitoring
        audioManager.stopMonitoring()
        XCTAssertFalse(audioManager.isMonitoring)
    }
    
    func testMultipleStartMonitoring() {
        // Starting monitoring multiple times should be safe
        audioManager.startMonitoring()
        audioManager.startMonitoring()
        audioManager.startMonitoring()
        
        // Should still be able to stop
        audioManager.stopMonitoring()
        XCTAssertFalse(audioManager.isMonitoring)
    }
    
    func testMultipleStopMonitoring() {
        // Stopping monitoring multiple times should be safe
        audioManager.stopMonitoring()
        audioManager.stopMonitoring()
        audioManager.stopMonitoring()
        
        XCTAssertFalse(audioManager.isMonitoring)
    }
    
    // MARK: - Audio Level Tests
    
    func testInitialAudioLevelValues() {
        let levels = audioManager.audioLevels
        XCTAssertEqual(levels.systemAudioLevel, 0.0)
        XCTAssertEqual(levels.microphoneLevel, 0.0)
    }
    
    func testGetMicrophoneLevel() {
        let level = audioManager.getMicrophoneLevel()
        XCTAssertGreaterThanOrEqual(level, 0.0)
        XCTAssertLessThanOrEqual(level, 1.0)
    }
    
    func testGetSystemAudioLevel() {
        let level = audioManager.getSystemAudioLevel()
        XCTAssertGreaterThanOrEqual(level, 0.0)
        XCTAssertLessThanOrEqual(level, 1.0)
    }
    
    func testResetAudioLevels() {
        audioManager.resetAudioLevels()
        
        let levels = audioManager.audioLevels
        XCTAssertEqual(levels.systemAudioLevel, 0.0)
        XCTAssertEqual(levels.microphoneLevel, 0.0)
    }
    
    // MARK: - Validation Tests
    
    func testValidateAudioConfigurationNoSources() throws {
        // Configure no audio sources
        try audioManager.configureAudioSources(systemAudio: false, microphone: false)
        
        // Validation should succeed with no sources
        XCTAssertNoThrow(try audioManager.validateAudioConfiguration())
    }
    
    func testValidateAudioConfigurationSystemOnly() throws {
        try audioManager.configureAudioSources(systemAudio: true, microphone: false)
        
        // Should validate successfully
        XCTAssertNoThrow(try audioManager.validateAudioConfiguration())
    }
    
    func testValidateAudioConfigurationMicrophoneWithoutPermission() throws {
        // This test simulates the case where microphone is enabled but permission is denied
        // The actual behavior depends on system permissions
        do {
            try audioManager.configureAudioSources(systemAudio: false, microphone: true)
            try audioManager.validateAudioConfiguration()
        } catch AudioManager.AudioError.microphonePermissionDenied {
            // Expected if permission not granted
        }
    }
    
    // MARK: - Configuration Summary Tests
    
    func testGetAudioConfigurationSummaryNoSources() throws {
        try audioManager.configureAudioSources(systemAudio: false, microphone: false)
        
        let summary = audioManager.getAudioConfigurationSummary()
        XCTAssertEqual(summary, "No audio sources configured")
    }
    
    func testGetAudioConfigurationSummarySystemOnly() throws {
        try audioManager.configureAudioSources(systemAudio: true, microphone: false)
        
        let summary = audioManager.getAudioConfigurationSummary()
        XCTAssertEqual(summary, "System Audio")
    }
    
    func testGetAudioConfigurationSummaryMicrophoneOnly() throws {
        do {
            try audioManager.configureAudioSources(systemAudio: false, microphone: true)
            
            let summary = audioManager.getAudioConfigurationSummary()
            XCTAssertTrue(summary.contains("Microphone"))
        } catch AudioManager.AudioError.microphonePermissionDenied {
            throw XCTSkip("Microphone permission not granted - skipping test")
        }
    }
    
    func testGetAudioConfigurationSummaryBothSources() throws {
        do {
            try audioManager.configureAudioSources(systemAudio: true, microphone: true)
            
            let summary = audioManager.getAudioConfigurationSummary()
            XCTAssertTrue(summary.contains("System Audio"))
            XCTAssertTrue(summary.contains("Microphone"))
            XCTAssertTrue(summary.contains("+"))
        } catch AudioManager.AudioError.microphonePermissionDenied {
            throw XCTSkip("Microphone permission not granted - skipping test")
        }
    }
    
    // MARK: - Error Handling Tests
    
    func testAudioErrorDescriptions() {
        let errors: [AudioManager.AudioError] = [
            .engineNotInitialized,
            .microphonePermissionDenied,
            .noInputDevice,
            .deviceNotFound("Test Device"),
            .systemAudioNotSupported,
            .configurationFailed("Test message"),
            .monitoringFailed("Test message")
        ]
        
        for error in errors {
            XCTAssertNotNil(error.errorDescription)
            XCTAssertNotNil(error.recoverySuggestion)
            XCTAssertFalse(error.errorDescription!.isEmpty)
            XCTAssertFalse(error.recoverySuggestion!.isEmpty)
        }
    }
    
    func testSpecificErrorMessages() {
        let deviceError = AudioManager.AudioError.deviceNotFound("Test Device")
        XCTAssertTrue(deviceError.errorDescription!.contains("Test Device"))
        
        let configError = AudioManager.AudioError.configurationFailed("Test config message")
        XCTAssertTrue(configError.errorDescription!.contains("Test config message"))
        
        let monitorError = AudioManager.AudioError.monitoringFailed("Test monitor message")
        XCTAssertTrue(monitorError.errorDescription!.contains("Test monitor message"))
    }
    
    // MARK: - Property Tests
    
    func testHasValidMicrophoneDevice() throws {
        // Initially should be false
        XCTAssertFalse(audioManager.hasValidMicrophoneDevice)
        
        // Should be true after configuring microphone
        do {
            try audioManager.configureAudioSources(systemAudio: false, microphone: true)
            // May be true if device is available and permission granted
        } catch AudioManager.AudioError.microphonePermissionDenied {
            // Expected if permission not granted
        }
    }
    
    func testCurrentMicrophone() {
        let currentMic = audioManager.currentMicrophone
        // May be nil initially or set to default device
        
        if let mic = currentMic {
            XCTAssertFalse(mic.id.isEmpty)
            XCTAssertFalse(mic.name.isEmpty)
        }
    }
    
    // MARK: - Performance Tests
    
    func testDeviceEnumerationPerformance() {
        measure {
            _ = audioManager.getAvailableAudioDevices()
        }
    }
    
    func testAudioConfigurationPerformance() {
        measure {
            do {
                try audioManager.configureAudioSources(systemAudio: true, microphone: false)
            } catch {
                // Ignore errors in performance test
            }
        }
    }
    
    func testAudioLevelAccessPerformance() {
        measure {
            _ = audioManager.getMicrophoneLevel()
            _ = audioManager.getSystemAudioLevel()
            _ = audioManager.audioLevels
        }
    }
    
    // MARK: - Integration Tests
    
    func testCompleteAudioWorkflow() throws {
        // Test a complete workflow: configure -> start monitoring -> stop monitoring
        
        // 1. Configure audio sources
        try audioManager.configureAudioSources(systemAudio: true, microphone: false)
        
        // 2. Validate configuration
        try audioManager.validateAudioConfiguration()
        
        // 3. Start monitoring
        audioManager.startMonitoring()
        
        // 4. Check levels (should not crash)
        _ = audioManager.getMicrophoneLevel()
        _ = audioManager.getSystemAudioLevel()
        
        // 5. Stop monitoring
        audioManager.stopMonitoring()
        
        XCTAssertFalse(audioManager.isMonitoring)
    }
    
    func testDeviceChangeHandling() throws {
        let devices = audioManager.availableDevices
        guard devices.count > 1 else {
            throw XCTSkip("Need multiple audio devices for this test")
        }
        
        // Set first device
        try audioManager.setMicrophoneDevice(devices[0])
        XCTAssertEqual(audioManager.currentMicrophone?.id, devices[0].id)
        
        // Change to second device
        try audioManager.setMicrophoneDevice(devices[1])
        XCTAssertEqual(audioManager.currentMicrophone?.id, devices[1].id)
    }
}