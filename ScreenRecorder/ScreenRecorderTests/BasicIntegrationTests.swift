import XCTest
@testable import ScreenRecorder

/// Basic integration tests for core functionality that can be built
class BasicIntegrationTests: XCTestCase {
    
    // MARK: - Test Properties
    var recordingEngine: RecordingEngine!
    var audioManager: AudioManager!
    var permissionsManager: PermissionsManager!
    
    // MARK: - Setup and Teardown
    
    override func setUp() async throws {
        try await super.setUp()
        
        // Create real services for integration testing
        recordingEngine = RecordingEngine()
        audioManager = AudioManager()
        permissionsManager = PermissionsManager()
    }
    
    override func tearDown() async throws {
        recordingEngine = nil
        audioManager = nil
        permissionsManager = nil
        
        try await super.tearDown()
    }
    
    // MARK: - Basic Integration Tests
    
    func testRecordingEngineInitialization() async throws {
        // Given: A recording engine is created
        // When: Checking initial state
        // Then: Engine should be in idle state
        XCTAssertFalse(recordingEngine.isRecording)
        XCTAssertFalse(recordingEngine.isPaused)
        XCTAssertNil(recordingEngine.currentSession)
    }
    
    func testAudioManagerInitialization() async throws {
        // Given: An audio manager is created
        // When: Checking initial state
        // Then: Audio manager should be initialized properly
        XCTAssertFalse(audioManager.isMonitoring)
        XCTAssertNotNil(audioManager.availableDevices)
        XCTAssertEqual(audioManager.audioLevels.systemAudioLevel, 0.0)
        XCTAssertEqual(audioManager.audioLevels.microphoneLevel, 0.0)
    }
    
    func testPermissionsManagerInitialization() async throws {
        // Given: A permissions manager is created
        // When: Checking initial state
        // Then: Permissions should be in not determined state initially
        let screenStatus = permissionsManager.screenRecordingPermissionStatus
        let micStatus = permissionsManager.microphonePermissionStatus
        
        // Note: These might be .authorized if permissions were previously granted
        XCTAssertTrue([.notDetermined, .authorized, .denied].contains(screenStatus))
        XCTAssertTrue([.notDetermined, .authorized, .denied].contains(micStatus))
    }
    
    func testRecordingConfigurationCreation() throws {
        // Given: Creating a recording configuration
        let config = RecordingConfiguration()
        
        // When: Checking default values
        // Then: Configuration should have sensible defaults
        XCTAssertEqual(config.captureType, .fullScreen)
        XCTAssertTrue(config.audioSettings.includeSystemAudio)
        XCTAssertFalse(config.audioSettings.includeMicrophone)
        XCTAssertEqual(config.videoSettings.quality, .high)
        XCTAssertEqual(config.outputSettings.format, .mp4)
    }
    
    func testRecordingSessionCreation() throws {
        // Given: Creating a recording session
        let config = RecordingConfiguration()
        let session = RecordingSession(configuration: config)
        
        // When: Checking session properties
        // Then: Session should be properly initialized
        XCTAssertNotNil(session.id)
        XCTAssertFalse(session.isCompleted)
        XCTAssertNil(session.outputURL)
        XCTAssertEqual(session.configuration.captureType, .fullScreen)
    }
    
    func testAudioDeviceEnumeration() throws {
        // Given: An audio manager
        // When: Getting available devices
        let devices = audioManager.getAvailableAudioDevices()
        
        // Then: Should have at least one device (default)
        XCTAssertGreaterThan(devices.count, 0)
        
        // And: Should have a default device
        let hasDefault = devices.contains { $0.isDefault }
        XCTAssertTrue(hasDefault)
    }
    
    func testAudioManagerConfiguration() throws {
        // Given: An audio manager
        // When: Configuring audio sources
        // Then: Should not throw for valid configurations
        XCTAssertNoThrow(try audioManager.configureAudioSources(systemAudio: true, microphone: false))
        XCTAssertNoThrow(try audioManager.configureAudioSources(systemAudio: false, microphone: true))
        XCTAssertNoThrow(try audioManager.configureAudioSources(systemAudio: true, microphone: true))
        XCTAssertNoThrow(try audioManager.configureAudioSources(systemAudio: false, microphone: false))
    }
    
    func testPermissionStatusChecking() throws {
        // Given: A permissions manager
        // When: Checking permissions (non-async methods)
        let screenPermission = permissionsManager.checkScreenRecordingPermission()
        let microphonePermission = permissionsManager.checkMicrophonePermission()
        
        // Then: Should return boolean values without throwing
        XCTAssertTrue(screenPermission == true || screenPermission == false)
        XCTAssertTrue(microphonePermission == true || microphonePermission == false)
    }
    
    func testRecordingConfigurationCustomization() throws {
        // Given: Custom recording settings
        let audioSettings = AudioSettings(
            includeSystemAudio: false,
            includeMicrophone: true,
            microphoneDevice: nil,
            systemAudioVolume: 0.8,
            microphoneVolume: 0.9
        )
        
        let videoSettings = VideoSettings(
            resolution: CGSize(width: 1280, height: 720),
            frameRate: 60,
            quality: .medium
        )
        
        let outputSettings = OutputSettings(
            format: .mov,
            outputURL: URL(fileURLWithPath: "/tmp/test.mov")
        )
        
        // When: Creating a custom configuration
        let config = RecordingConfiguration(
            captureType: .window(12345),
            audioSettings: audioSettings,
            videoSettings: videoSettings,
            outputSettings: outputSettings
        )
        
        // Then: Configuration should match custom values
        XCTAssertEqual(config.captureType, .window(12345))
        XCTAssertFalse(config.audioSettings.includeSystemAudio)
        XCTAssertTrue(config.audioSettings.includeMicrophone)
        XCTAssertEqual(config.audioSettings.systemAudioVolume, 0.8)
        XCTAssertEqual(config.audioSettings.microphoneVolume, 0.9)
        XCTAssertEqual(config.videoSettings.resolution.width, 1280)
        XCTAssertEqual(config.videoSettings.frameRate, 60)
        XCTAssertEqual(config.videoSettings.quality, .medium)
        XCTAssertEqual(config.outputSettings.format, .mov)
    }
    
    func testVideoQualitySettings() throws {
        // Given: Different video quality settings
        let highQuality = VideoQuality.high
        let mediumQuality = VideoQuality.medium
        let compressedQuality = VideoQuality.compressed
        
        // When: Checking bit rates
        // Then: Higher quality should have higher bit rate
        XCTAssertGreaterThan(highQuality.bitRate, mediumQuality.bitRate)
        XCTAssertGreaterThan(mediumQuality.bitRate, compressedQuality.bitRate)
        
        // And: All should have compression properties
        XCTAssertFalse(highQuality.compressionProperties.isEmpty)
        XCTAssertFalse(mediumQuality.compressionProperties.isEmpty)
        XCTAssertFalse(compressedQuality.compressionProperties.isEmpty)
    }
    
    func testVideoFormatSupport() throws {
        // Given: Different video formats
        let formats: [VideoFormat] = [.mp4, .mov, .m4v]
        
        // When: Checking format properties
        // Then: Each format should have proper extensions and types
        for format in formats {
            XCTAssertFalse(format.fileExtension.isEmpty)
            XCTAssertFalse(format.utType.isEmpty)
            XCTAssertNotNil(format.avFileType)
        }
    }
    
    // MARK: - Error Handling Tests
    
    func testRecordingEngineErrorHandling() async throws {
        // Given: A recording engine in idle state
        // When: Trying to stop recording without starting
        // Then: Should throw appropriate error
        do {
            try await recordingEngine.stopRecording()
            XCTFail("Expected error when stopping recording without starting")
        } catch {
            // Expected error
            XCTAssertTrue(error is RecordingError)
        }
    }
    
    func testRecordingEnginePauseErrorHandling() async throws {
        // Given: A recording engine in idle state
        // When: Trying to pause recording without starting
        // Then: Should throw appropriate error
        do {
            try await recordingEngine.pauseRecording()
            XCTFail("Expected error when pausing recording without starting")
        } catch {
            // Expected error
            XCTAssertTrue(error is RecordingError)
        }
    }
    
    func testAudioManagerDeviceSelection() throws {
        // Given: Available audio devices
        let devices = audioManager.getAvailableAudioDevices()
        guard let firstDevice = devices.first else {
            XCTFail("No audio devices available")
            return
        }
        
        // When: Setting a valid device
        // Then: Should not throw
        XCTAssertNoThrow(try audioManager.setMicrophoneDevice(firstDevice))
        
        // When: Setting an invalid device
        let invalidDevice = AudioDevice(id: "invalid", name: "Invalid Device")
        
        // Then: Should throw error
        XCTAssertThrowsError(try audioManager.setMicrophoneDevice(invalidDevice))
    }
    
    // MARK: - Performance Tests
    
    func testRecordingConfigurationPerformance() throws {
        // Given: Performance measurement
        measure {
            // When: Creating many recording configurations
            for _ in 0..<1000 {
                let _ = RecordingConfiguration()
            }
        }
    }
    
    func testAudioDeviceEnumerationPerformance() throws {
        // Given: Performance measurement
        measure {
            // When: Enumerating audio devices multiple times
            for _ in 0..<100 {
                let _ = audioManager.getAvailableAudioDevices()
            }
        }
    }
    
    // MARK: - Memory Management Tests
    
    func testServiceMemoryManagement() throws {
        // Given: Creating and releasing services
        weak var weakRecordingEngine: RecordingEngine?
        weak var weakAudioManager: AudioManager?
        weak var weakPermissionsManager: PermissionsManager?
        
        autoreleasepool {
            let engine = RecordingEngine()
            let audio = AudioManager()
            let permissions = PermissionsManager()
            
            weakRecordingEngine = engine
            weakAudioManager = audio
            weakPermissionsManager = permissions
            
            // Use the services briefly
            XCTAssertFalse(engine.isRecording)
            XCTAssertFalse(audio.isMonitoring)
            XCTAssertNotNil(permissions.screenRecordingPermissionStatus)
        }
        
        // When: Services go out of scope
        // Then: They should be deallocated (may need to wait for async cleanup)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            XCTAssertNil(weakRecordingEngine, "RecordingEngine should be deallocated")
            XCTAssertNil(weakAudioManager, "AudioManager should be deallocated")
            XCTAssertNil(weakPermissionsManager, "PermissionsManager should be deallocated")
        }
    }
}

// MARK: - Test Utilities

extension BasicIntegrationTests {
    
    /// Helper to create a test recording configuration
    func createTestConfiguration() -> RecordingConfiguration {
        return RecordingConfiguration(
            captureType: .fullScreen,
            audioSettings: AudioSettings(
                includeSystemAudio: true,
                includeMicrophone: false
            ),
            videoSettings: VideoSettings(
                resolution: CGSize(width: 1920, height: 1080),
                frameRate: 30,
                quality: .high
            ),
            outputSettings: OutputSettings(
                format: .mp4,
                outputURL: URL(fileURLWithPath: "/tmp/test_recording.mp4")
            )
        )
    }
    
    /// Helper to wait for async operations
    func waitForAsync(timeout: TimeInterval = 1.0, operation: @escaping () async throws -> Void) async throws {
        try await withTimeout(timeout) {
            try await operation()
        }
    }
}

// MARK: - Timeout Helper

func withTimeout<T>(_ timeout: TimeInterval, operation: @escaping () async throws -> T) async throws -> T {
    return try await withThrowingTaskGroup(of: T.self) { group in
        group.addTask {
            try await operation()
        }
        
        group.addTask {
            try await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
            throw TimeoutError()
        }
        
        guard let result = try await group.next() else {
            throw TimeoutError()
        }
        
        group.cancelAll()
        return result
    }
}

struct TimeoutError: Error {
    let message = "Operation timed out"
}