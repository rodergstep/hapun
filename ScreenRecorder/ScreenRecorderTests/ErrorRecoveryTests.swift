import XCTest
@testable import ScreenRecorder

@MainActor
final class ErrorRecoveryTests: XCTestCase {
    
    var recoveryManager: RecoveryManager!
    var errorHandler: ErrorHandler!
    
    override func setUp() async throws {
        try await super.setUp()
        recoveryManager = RecoveryManager.shared
        errorHandler = ErrorHandler.shared
        
        // Reset state
        recoveryManager.resetAllRetryCounts()
        errorHandler.clearError()
    }
    
    override func tearDown() async throws {
        recoveryManager.cancelAllRecovery()
        try await super.tearDown()
    }
    
    // MARK: - Permission Recovery Tests
    
    func testPermissionRecoveryTimeout() async {
        // Given
        let permissionType = PermissionType.screenRecording
        
        // When
        let recovered = await recoveryManager.recoverFromPermissionDenial(permissionType)
        
        // Then
        // Should timeout since we can't actually grant permissions in tests
        XCTAssertFalse(recovered)
    }
    
    func testPermissionRecoveryRespectsRetryLimit() async {
        // Given
        let permissionType = PermissionType.microphone
        
        // When - Attempt recovery multiple times
        var results: [Bool] = []
        for _ in 0..<5 {
            let result = await recoveryManager.recoverFromPermissionDenial(permissionType)
            results.append(result)
        }
        
        // Then - Should eventually stop retrying
        let lastResults = Array(results.suffix(2))
        XCTAssertTrue(lastResults.allSatisfy { !$0 })
    }
    
    // MARK: - Audio Device Recovery Tests
    
    func testAudioDeviceRecoveryWithReconnectedDevice() async {
        // Given
        let mockAudioManager = MockAudioManagerWithReconnection()
        let deviceName = "Test Microphone"
        
        // When
        let recovered = await recoveryManager.recoverFromAudioDeviceDisconnection(
            deviceName: deviceName,
            audioManager: mockAudioManager
        )
        
        // Then
        XCTAssertTrue(recovered)
        XCTAssertTrue(mockAudioManager.setMicrophoneDeviceCalled)
    }
    
    func testAudioDeviceRecoveryWithDefaultDevice() async {
        // Given
        let mockAudioManager = MockAudioManagerWithDefault()
        let deviceName = "Disconnected Microphone"
        
        // When
        let recovered = await recoveryManager.recoverFromAudioDeviceDisconnection(
            deviceName: deviceName,
            audioManager: mockAudioManager
        )
        
        // Then
        XCTAssertTrue(recovered)
        XCTAssertTrue(mockAudioManager.setMicrophoneDeviceCalled)
    }
    
    func testAudioDeviceRecoveryFailsWithNoDevices() async {
        // Given
        let mockAudioManager = MockAudioManagerWithNoDevices()
        let deviceName = "Test Microphone"
        
        // When
        let recovered = await recoveryManager.recoverFromAudioDeviceDisconnection(
            deviceName: deviceName,
            audioManager: mockAudioManager
        )
        
        // Then
        XCTAssertFalse(recovered)
    }
    
    // MARK: - Export Recovery Tests
    
    func testExportRecoveryWithSufficientSpace() async {
        // Given
        let mockExportManager = MockExportManager()
        let inputURL = createTestFile(size: 1024) // 1KB
        let outputURL = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("test_output.mp4")
        
        // When
        let recovered = await recoveryManager.recoverFromExportFailure(
            inputURL: inputURL,
            outputURL: outputURL,
            format: .mp4,
            quality: .high,
            exportManager: mockExportManager
        )
        
        // Then
        XCTAssertTrue(recovered)
        XCTAssertTrue(mockExportManager.exportRecordingCalled)
        
        // Cleanup
        try? FileManager.default.removeItem(at: inputURL)
    }
    
    func testExportRecoveryFailsWithInsufficientSpace() async {
        // Given
        let mockExportManager = MockFailingExportManager()
        let inputURL = createTestFile(size: 1024)
        let outputURL = URL(fileURLWithPath: "/nonexistent/path/test_output.mp4")
        
        // When
        let recovered = await recoveryManager.recoverFromExportFailure(
            inputURL: inputURL,
            outputURL: outputURL,
            format: .mp4,
            quality: .high,
            exportManager: mockExportManager
        )
        
        // Then
        XCTAssertFalse(recovered)
        
        // Cleanup
        try? FileManager.default.removeItem(at: inputURL)
    }
    
    func testExportRecoveryRemovesExistingFile() async {
        // Given
        let mockExportManager = MockExportManager()
        let inputURL = createTestFile(size: 1024)
        let outputURL = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("existing_output.mp4")
        
        // Create existing output file
        try? "existing".write(to: outputURL, atomically: true, encoding: .utf8)
        XCTAssertTrue(FileManager.default.fileExists(atPath: outputURL.path))
        
        // When
        let recovered = await recoveryManager.recoverFromExportFailure(
            inputURL: inputURL,
            outputURL: outputURL,
            format: .mp4,
            quality: .high,
            exportManager: mockExportManager
        )
        
        // Then
        XCTAssertTrue(recovered)
        
        // Cleanup
        try? FileManager.default.removeItem(at: inputURL)
        try? FileManager.default.removeItem(at: outputURL)
    }
    
    // MARK: - Recording Recovery Tests
    
    func testRecordingRecoveryWithSuccessfulRestart() async {
        // Given
        let mockRecordingEngine = MockRecordingEngineWithDelay()
        let configuration = RecordingConfiguration()
        let error = RecordingError.captureSessionFailed("Temporary failure")
        
        // When
        let recovered = await recoveryManager.recoverFromRecordingFailure(
            error,
            recordingEngine: mockRecordingEngine,
            configuration: configuration
        )
        
        // Then
        XCTAssertTrue(recovered)
        XCTAssertTrue(mockRecordingEngine.stopRecordingCalled)
        XCTAssertTrue(mockRecordingEngine.startRecordingCalled)
    }
    
    func testRecordingRecoveryWithPersistentFailure() async {
        // Given
        let mockRecordingEngine = MockPersistentlyFailingRecordingEngine()
        let configuration = RecordingConfiguration()
        let error = RecordingError.captureSessionFailed("Persistent failure")
        
        // When
        let recovered = await recoveryManager.recoverFromRecordingFailure(
            error,
            recordingEngine: mockRecordingEngine,
            configuration: configuration
        )
        
        // Then
        XCTAssertFalse(recovered)
    }
    
    func testRecordingRecoveryExponentialBackoff() async {
        // Given
        let mockRecordingEngine = MockRecordingEngineWithDelay()
        let configuration = RecordingConfiguration()
        let error = RecordingError.captureSessionFailed("Test failure")
        
        // When - Measure time for multiple recovery attempts
        let startTime = Date()
        
        for _ in 0..<3 {
            _ = await recoveryManager.recoverFromRecordingFailure(
                error,
                recordingEngine: mockRecordingEngine,
                configuration: configuration
            )
        }
        
        let elapsedTime = Date().timeIntervalSince(startTime)
        
        // Then - Should take progressively longer due to exponential backoff
        XCTAssertGreaterThan(elapsedTime, 6.0) // 1 + 2 + 5 seconds minimum
    }
    
    // MARK: - Recovery Progress Tests
    
    func testRecoveryProgressUpdates() async {
        // Given
        let mockRecordingEngine = MockSlowRecordingEngine()
        let configuration = RecordingConfiguration()
        let error = RecordingError.captureSessionFailed("Test failure")
        
        var progressValues: [Double] = []
        
        // Monitor progress updates
        let expectation = XCTestExpectation(description: "Progress updates")
        let cancellable = recoveryManager.$recoveryProgress
            .sink { progress in
                progressValues.append(progress)
                if progress >= 1.0 {
                    expectation.fulfill()
                }
            }
        
        // When
        _ = await recoveryManager.recoverFromRecordingFailure(
            error,
            recordingEngine: mockRecordingEngine,
            configuration: configuration
        )
        
        // Then
        await fulfillment(of: [expectation], timeout: 10.0)
        XCTAssertGreaterThan(progressValues.count, 1)
        XCTAssertEqual(progressValues.last, 1.0)
        
        cancellable.cancel()
    }
    
    func testRecoveryMessageUpdates() async {
        // Given
        let mockRecordingEngine = MockRecordingEngine()
        let configuration = RecordingConfiguration()
        let error = RecordingError.captureSessionFailed("Test failure")
        
        var messages: [String] = []
        
        // Monitor message updates
        let cancellable = recoveryManager.$recoveryMessage
            .sink { message in
                if !message.isEmpty {
                    messages.append(message)
                }
            }
        
        // When
        _ = await recoveryManager.recoverFromRecordingFailure(
            error,
            recordingEngine: mockRecordingEngine,
            configuration: configuration
        )
        
        // Then
        XCTAssertGreaterThan(messages.count, 0)
        XCTAssertTrue(messages.contains { $0.contains("recover") })
        
        cancellable.cancel()
    }
    
    // MARK: - Helper Methods
    
    private func createTestFile(size: Int) -> URL {
        let tempURL = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("test_input_\(UUID().uuidString).mov")
        
        let data = Data(repeating: 0, count: size)
        try? data.write(to: tempURL)
        
        return tempURL
    }
}

// MARK: - Additional Mock Objects

class MockAudioManagerWithReconnection: MockAudioManager {
    override func getAvailableAudioDevices() -> [AudioDevice] {
        return [
            AudioDevice(id: "test", name: "Test Microphone", isDefault: false),
            AudioDevice(id: "default", name: "Default Device", isDefault: true)
        ]
    }
}

class MockAudioManagerWithDefault: MockAudioManager {
    override func getAvailableAudioDevices() -> [AudioDevice] {
        return [
            AudioDevice(id: "default", name: "Default Device", isDefault: true)
        ]
    }
}

class MockAudioManagerWithNoDevices: MockAudioManager {
    override func getAvailableAudioDevices() -> [AudioDevice] {
        return []
    }
}

class MockFailingExportManager: MockExportManager {
    override func exportRecording(
        from inputURL: URL,
        to outputURL: URL,
        format: VideoFormat,
        quality: VideoQuality
    ) async throws {
        exportRecordingCalled = true
        throw AppError.exportFailed("Mock export failure")
    }
}

class MockRecordingEngineWithDelay: MockRecordingEngine {
    override func startRecording(configuration: RecordingConfiguration) async throws {
        // Simulate delay
        try await Task.sleep(nanoseconds: 100_000_000) // 0.1 seconds
        try await super.startRecording(configuration: configuration)
    }
    
    override func stopRecording() async throws {
        try await Task.sleep(nanoseconds: 100_000_000) // 0.1 seconds
        try await super.stopRecording()
    }
}

class MockPersistentlyFailingRecordingEngine: MockRecordingEngine {
    override func startRecording(configuration: RecordingConfiguration) async throws {
        startRecordingCalled = true
        throw RecordingError.captureSessionFailed("Persistent failure")
    }
}

class MockSlowRecordingEngine: MockRecordingEngine {
    override func startRecording(configuration: RecordingConfiguration) async throws {
        // Simulate slow operation with progress
        for i in 1...5 {
            try await Task.sleep(nanoseconds: 200_000_000) // 0.2 seconds
            // Progress would be updated by the recovery manager
        }
        try await super.startRecording(configuration: configuration)
    }
}