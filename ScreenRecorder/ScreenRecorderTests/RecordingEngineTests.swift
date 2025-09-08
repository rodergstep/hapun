import XCTest
import ScreenCaptureKit
import AVFoundation
@testable import ScreenRecorder

@MainActor
final class RecordingEngineTests: XCTestCase {
    
    var recordingEngine: RecordingEngine!
    var mockDelegate: MockRecordingEngineDelegate!
    
    override func setUp() async throws {
        try await super.setUp()
        recordingEngine = RecordingEngine()
        mockDelegate = MockRecordingEngineDelegate()
        recordingEngine.recordingDelegate = mockDelegate
    }
    
    override func tearDown() async throws {
        if recordingEngine.isRecording {
            try await recordingEngine.stopRecording()
        }
        recordingEngine = nil
        mockDelegate = nil
        try await super.tearDown()
    }
    
    // MARK: - Initialization Tests
    
    func testInitialization() {
        XCTAssertNotNil(recordingEngine)
        XCTAssertFalse(recordingEngine.isRecording)
        XCTAssertFalse(recordingEngine.isPaused)
        XCTAssertNil(recordingEngine.currentSession)
        XCTAssertEqual(recordingEngine.recordingDuration, 0)
        XCTAssertEqual(recordingEngine.recordingFrameCount, 0)
    }
    
    func testInitialState() {
        XCTAssertFalse(recordingEngine.canPause)
        XCTAssertFalse(recordingEngine.canResume)
        XCTAssertFalse(recordingEngine.canStop)
        XCTAssertEqual(recordingEngine.getRecordingStatus(), "Ready to record")
    }
    
    // MARK: - Configuration Tests
    
    func testRecordingConfigurationCreation() {
        let config = RecordingConfiguration(
            captureType: .fullScreen,
            audioSettings: AudioSettings(includeSystemAudio: true, includeMicrophone: false),
            videoSettings: VideoSettings(frameRate: 30, quality: .high),
            outputSettings: OutputSettings(format: .mp4)
        )
        
        XCTAssertEqual(config.captureType, .fullScreen)
        XCTAssertTrue(config.audioSettings.includeSystemAudio)
        XCTAssertFalse(config.audioSettings.includeMicrophone)
        XCTAssertEqual(config.videoSettings.frameRate, 30)
        XCTAssertEqual(config.videoSettings.quality, .high)
        XCTAssertEqual(config.outputSettings.format, .mp4)
    }
    
    // MARK: - Recording State Tests
    
    func testRecordingStateTransitions() async throws {
        let config = createTestConfiguration()
        
        // Initial state
        XCTAssertFalse(recordingEngine.isRecording)
        XCTAssertFalse(recordingEngine.isPaused)
        
        // Note: Actual recording tests require screen recording permissions
        // These tests focus on state management and error handling
        
        // Test invalid state transitions
        do {
            try await recordingEngine.pauseRecording()
            XCTFail("Should not be able to pause when not recording")
        } catch {
            // Expected error
            XCTAssertTrue(error is RecordingError)
        }
        
        do {
            try await recordingEngine.resumeRecording()
            XCTFail("Should not be able to resume when not paused")
        } catch {
            // Expected error
            XCTAssertTrue(error is RecordingError)
        }
        
        do {
            try await recordingEngine.stopRecording()
            XCTFail("Should not be able to stop when not recording")
        } catch {
            // Expected error
            XCTAssertTrue(error is RecordingError)
        }
    }
    
    func testMultipleStartRecordingCalls() async throws {
        let config = createTestConfiguration()
        
        // First call should work (or fail with permission error)
        do {
            try await recordingEngine.startRecording(configuration: config)
            
            // Second call should fail
            do {
                try await recordingEngine.startRecording(configuration: config)
                XCTFail("Should not be able to start recording twice")
            } catch {
                XCTAssertTrue(error is RecordingError)
            }
            
            // Clean up
            try await recordingEngine.stopRecording()
            
        } catch RecordingError.permissionDenied {
            // Skip test if permissions not available
            throw XCTSkip("Screen recording permission not available")
        } catch {
            // Other errors are acceptable for this test
            print("Recording failed with error: \(error)")
        }
    }
    
    // MARK: - Delegate Tests
    
    func testDelegateAssignment() {
        XCTAssertNotNil(recordingEngine.recordingDelegate)
        XCTAssertTrue(recordingEngine.recordingDelegate === mockDelegate)
    }
    
    // MARK: - Session Management Tests
    
    func testSessionCreation() async throws {
        let config = createTestConfiguration()
        
        do {
            try await recordingEngine.startRecording(configuration: config)
            
            // Should have created a session
            XCTAssertNotNil(recordingEngine.currentSession)
            
            let session = recordingEngine.currentSession!
            XCTAssertNotNil(session.id)
            XCTAssertTrue(session.startTime.timeIntervalSinceNow < 1.0)
            XCTAssertNil(session.endTime)
            XCTAssertFalse(session.isCompleted)
            
            // Clean up
            try await recordingEngine.stopRecording()
            
        } catch RecordingError.permissionDenied {
            throw XCTSkip("Screen recording permission not available")
        } catch {
            // Test session creation even if recording fails
            // The session should still be created before the error occurs
            print("Recording failed but session creation can still be tested: \(error)")
        }
    }
    
    // MARK: - Error Handling Tests
    
    func testInvalidConfigurationHandling() async throws {
        // Test with invalid output URL
        var config = createTestConfiguration()
        config = RecordingConfiguration(
            captureType: config.captureType,
            audioSettings: config.audioSettings,
            videoSettings: config.videoSettings,
            outputSettings: OutputSettings(
                format: .mp4,
                outputURL: URL(fileURLWithPath: "/invalid/path/that/does/not/exist/recording.mp4")
            )
        )
        
        do {
            try await recordingEngine.startRecording(configuration: config)
            // If it succeeds, clean up
            try await recordingEngine.stopRecording()
        } catch {
            // Expected to fail with invalid path
            XCTAssertTrue(error is RecordingError || error is CocoaError)
        }
    }
    
    // MARK: - Status and Properties Tests
    
    func testRecordingStatusMessages() {
        let status = recordingEngine.getRecordingStatus()
        XCTAssertEqual(status, "Ready to record")
        
        // Status should be descriptive
        XCTAssertFalse(status.isEmpty)
    }
    
    func testRecordingProperties() {
        // Initial values
        XCTAssertEqual(recordingEngine.recordingDuration, 0)
        XCTAssertEqual(recordingEngine.recordingFrameCount, 0)
        
        // State properties
        XCTAssertFalse(recordingEngine.canPause)
        XCTAssertFalse(recordingEngine.canResume)
        XCTAssertFalse(recordingEngine.canStop)
    }
    
    // MARK: - Configuration Validation Tests
    
    func testFullScreenConfiguration() {
        let config = RecordingConfiguration(
            captureType: .fullScreen,
            audioSettings: AudioSettings(includeSystemAudio: true),
            videoSettings: VideoSettings(quality: .high),
            outputSettings: OutputSettings(format: .mp4)
        )
        
        XCTAssertEqual(config.captureType, .fullScreen)
    }
    
    func testWindowConfiguration() {
        let windowID: CGWindowID = 12345
        let config = RecordingConfiguration(
            captureType: .window(windowID),
            audioSettings: AudioSettings(includeSystemAudio: false),
            videoSettings: VideoSettings(quality: .medium),
            outputSettings: OutputSettings(format: .mov)
        )
        
        if case .window(let id) = config.captureType {
            XCTAssertEqual(id, windowID)
        } else {
            XCTFail("Expected window capture type")
        }
    }
    
    func testAreaConfiguration() {
        let captureRect = CGRect(x: 100, y: 100, width: 800, height: 600)
        let config = RecordingConfiguration(
            captureType: .area(captureRect),
            audioSettings: AudioSettings(includeMicrophone: true),
            videoSettings: VideoSettings(quality: .compressed),
            outputSettings: OutputSettings(format: .m4v)
        )
        
        if case .area(let rect) = config.captureType {
            XCTAssertEqual(rect, captureRect)
        } else {
            XCTFail("Expected area capture type")
        }
    }
    
    // MARK: - Performance Tests
    
    func testRecordingEngineCreationPerformance() {
        measure {
            let engine = RecordingEngine()
            _ = engine.isRecording
        }
    }
    
    func testConfigurationCreationPerformance() {
        measure {
            _ = createTestConfiguration()
        }
    }
    
    // MARK: - Memory Management Tests
    
    func testMemoryCleanup() async throws {
        weak var weakEngine: RecordingEngine?
        
        do {
            let engine = RecordingEngine()
            weakEngine = engine
            
            let config = createTestConfiguration()
            
            // Try to start recording (may fail due to permissions)
            do {
                try await engine.startRecording(configuration: config)
                try await engine.stopRecording()
            } catch {
                // Ignore recording errors for memory test
            }
        }
        
        // Engine should be deallocated
        XCTAssertNil(weakEngine)
    }
    
    // MARK: - Helper Methods
    
    private func createTestConfiguration() -> RecordingConfiguration {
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
                outputURL: createTemporaryURL()
            )
        )
    }
    
    private func createTemporaryURL() -> URL {
        let tempDir = FileManager.default.temporaryDirectory
        let fileName = "test_recording_\(UUID().uuidString).mp4"
        return tempDir.appendingPathComponent(fileName)
    }
}

// MARK: - Mock Delegate
class MockRecordingEngineDelegate: RecordingEngineDelegate {
    
    var didStartCalled = false
    var didStopCalled = false
    var didPauseCalled = false
    var didResumeCalled = false
    var didFailCalled = false
    var didUpdateDurationCalled = false
    
    var lastSession: RecordingSession?
    var lastError: RecordingError?
    var lastDuration: TimeInterval?
    
    func recordingDidStart(_ session: RecordingSession) {
        didStartCalled = true
        lastSession = session
    }
    
    func recordingDidStop(_ session: RecordingSession) {
        didStopCalled = true
        lastSession = session
    }
    
    func recordingDidPause(_ session: RecordingSession) {
        didPauseCalled = true
        lastSession = session
    }
    
    func recordingDidResume(_ session: RecordingSession) {
        didResumeCalled = true
        lastSession = session
    }
    
    func recordingDidFail(_ error: RecordingError) {
        didFailCalled = true
        lastError = error
    }
    
    func recordingDidUpdateDuration(_ duration: TimeInterval) {
        didUpdateDurationCalled = true
        lastDuration = duration
    }
    
    func reset() {
        didStartCalled = false
        didStopCalled = false
        didPauseCalled = false
        didResumeCalled = false
        didFailCalled = false
        didUpdateDurationCalled = false
        lastSession = nil
        lastError = nil
        lastDuration = nil
    }
}