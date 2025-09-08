import XCTest
@testable import ScreenRecorder

@MainActor
final class ErrorHandlingTests: XCTestCase {
    
    var errorHandler: ErrorHandler!
    var recoveryManager: RecoveryManager!
    var notificationManager: NotificationManager!
    var logger: Logger!
    
    override func setUp() async throws {
        try await super.setUp()
        errorHandler = ErrorHandler.shared
        recoveryManager = RecoveryManager.shared
        notificationManager = NotificationManager.shared
        logger = Logger.shared
        
        // Clear any existing state
        errorHandler.clearError()
        recoveryManager.resetAllRetryCounts()
        logger.clearLogs()
    }
    
    override func tearDown() async throws {
        errorHandler.clearError()
        recoveryManager.cancelAllRecovery()
        try await super.tearDown()
    }
    
    // MARK: - Error Handler Tests
    
    func testErrorHandlerHandlesPermissionDenial() {
        // Given
        let permissionType = PermissionType.screenRecording
        
        // When
        errorHandler.handlePermissionDenial(permissionType)
        
        // Then
        XCTAssertNotNil(errorHandler.currentError)
        XCTAssertTrue(errorHandler.showingErrorAlert)
        
        if case .permissionDenied(let type) = errorHandler.currentError {
            XCTAssertEqual(type, permissionType)
        } else {
            XCTFail("Expected permission denied error")
        }
    }
    
    func testErrorHandlerHandlesRecordingFailure() {
        // Given
        let recordingError = RecordingError.captureSessionFailed("Test failure")
        
        // When
        let shouldRetry = errorHandler.handleRecordingFailure(recordingError, shouldRetry: true)
        
        // Then
        XCTAssertTrue(shouldRetry)
        XCTAssertFalse(errorHandler.errorHistory.isEmpty)
        
        // Test retry limit
        _ = errorHandler.handleRecordingFailure(recordingError, shouldRetry: true)
        _ = errorHandler.handleRecordingFailure(recordingError, shouldRetry: true)
        let shouldNotRetry = errorHandler.handleRecordingFailure(recordingError, shouldRetry: true)
        
        XCTAssertFalse(shouldNotRetry)
    }
    
    func testErrorHandlerClearsError() {
        // Given
        errorHandler.handlePermissionDenial(.microphone)
        XCTAssertNotNil(errorHandler.currentError)
        
        // When
        errorHandler.clearError()
        
        // Then
        XCTAssertNil(errorHandler.currentError)
        XCTAssertFalse(errorHandler.showingErrorAlert)
    }
    
    func testErrorHandlerCreatesErrorMessage() {
        // Given
        let error = AppError.permissionDenied(.screenRecording)
        
        // When
        let errorMessage = errorHandler.getErrorMessage(for: error)
        
        // Then
        XCTAssertEqual(errorMessage.title, "Permission Required")
        XCTAssertNotNil(errorMessage.recoverySuggestion)
        XCTAssertFalse(errorMessage.actions.isEmpty)
    }
    
    func testErrorHandlerExportsLogs() {
        // Given
        errorHandler.handleError(AppError.unknownError("Test error"), context: .general)
        
        // When
        let exportURL = errorHandler.exportErrorLogs()
        
        // Then
        XCTAssertNotNil(exportURL)
        if let url = exportURL {
            XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
        }
    }
    
    // MARK: - Recovery Manager Tests
    
    func testRecoveryManagerCanAttemptRecovery() async {
        // Given
        let mockRecordingEngine = MockRecordingEngine()
        let configuration = RecordingConfiguration()
        let error = RecordingError.captureSessionFailed("Test failure")
        
        // When
        let recovered = await recoveryManager.recoverFromRecordingFailure(
            error,
            recordingEngine: mockRecordingEngine,
            configuration: configuration
        )
        
        // Then
        XCTAssertTrue(recovered)
        XCTAssertTrue(mockRecordingEngine.startRecordingCalled)
    }
    
    func testRecoveryManagerRespectsRetryLimit() async {
        // Given
        let mockRecordingEngine = MockFailingRecordingEngine()
        let configuration = RecordingConfiguration()
        let error = RecordingError.captureSessionFailed("Test failure")
        
        // When - Attempt recovery multiple times
        var results: [Bool] = []
        for _ in 0..<5 {
            let result = await recoveryManager.recoverFromRecordingFailure(
                error,
                recordingEngine: mockRecordingEngine,
                configuration: configuration
            )
            results.append(result)
        }
        
        // Then - Should eventually stop retrying
        let successCount = results.filter { $0 }.count
        XCTAssertLessThan(successCount, 5)
    }
    
    func testRecoveryManagerHandlesAudioDeviceDisconnection() async {
        // Given
        let mockAudioManager = MockAudioManager()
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
    
    func testRecoveryManagerHandlesExportFailure() async {
        // Given
        let mockExportManager = MockExportManager()
        let inputURL = URL(fileURLWithPath: "/tmp/test_input.mov")
        let outputURL = URL(fileURLWithPath: "/tmp/test_output.mp4")
        
        // Create test input file
        try? "test data".write(to: inputURL, atomically: true, encoding: .utf8)
        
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
    
    func testRecoveryManagerCancelsAllRecovery() {
        // Given
        recoveryManager.isRecovering = true
        
        // When
        recoveryManager.cancelAllRecovery()
        
        // Then
        XCTAssertFalse(recoveryManager.isRecovering)
        XCTAssertEqual(recoveryManager.recoveryProgress, 0.0)
        XCTAssertEqual(recoveryManager.recoveryMessage, "")
    }
    
    // MARK: - Notification Manager Tests
    
    func testNotificationManagerRequestsPermissions() async {
        // When
        let granted = await notificationManager.requestPermissions()
        
        // Then
        // Note: In a real test environment, this might not grant permissions
        // This test mainly ensures the method doesn't crash
        XCTAssertNotNil(granted)
    }
    
    func testNotificationManagerShowsRecordingNotifications() {
        // Given
        let session = RecordingSession(configuration: RecordingConfiguration())
        
        // When/Then - These should not crash
        notificationManager.showRecordingStartedNotification()
        notificationManager.showRecordingCompletedNotification(session: session)
        notificationManager.showRecordingPausedNotification()
        notificationManager.showRecordingResumedNotification()
    }
    
    func testNotificationManagerShowsErrorNotification() {
        // Given
        let error = AppError.recordingFailed(.captureSessionFailed("Test error"))
        
        // When/Then - Should not crash
        notificationManager.showErrorNotification(error)
    }
    
    func testNotificationManagerClearsNotifications() {
        // When/Then - Should not crash
        notificationManager.clearAllNotifications()
        notificationManager.clearNotifications(for: .recording)
    }
    
    // MARK: - Logger Tests
    
    func testLoggerLogsErrors() {
        // Given
        let error = AppError.configurationError("Test configuration error")
        
        // When
        logger.logError(error, context: .configuration)
        
        // Then
        let recentLogs = logger.getRecentLogs(limit: 10)
        XCTAssertFalse(recentLogs.isEmpty)
    }
    
    func testLoggerLogsPerformanceMetrics() {
        // Given
        let metric = PerformanceMetric(name: "Test Metric", value: 42.0, unit: "ms")
        
        // When
        logger.logPerformanceMetric(metric)
        
        // Then
        let recentLogs = logger.getRecentLogs(limit: 10)
        let hasMetricLog = recentLogs.contains { $0.message.contains("Test Metric") }
        XCTAssertTrue(hasMetricLog)
    }
    
    func testLoggerExportsLogs() {
        // Given
        logger.logInfo("Test log entry")
        
        // When
        let exportURL = logger.exportLogs()
        
        // Then
        XCTAssertNotNil(exportURL)
        if let url = exportURL {
            XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
        }
    }
    
    func testLoggerClearsLogs() {
        // Given
        logger.logInfo("Test log entry")
        XCTAssertFalse(logger.getRecentLogs().isEmpty)
        
        // When
        logger.clearLogs()
        
        // Then
        let logs = logger.getRecentLogs()
        XCTAssertTrue(logs.isEmpty)
    }
    
    func testLoggerRotatesLogs() {
        // Given - Log many entries to trigger rotation
        for i in 0..<1000 {
            logger.logInfo("Test log entry \(i)")
        }
        
        // When
        let fileSize = logger.getLogFileSize()
        
        // Then
        XCTAssertGreaterThan(fileSize, 0)
    }
    
    // MARK: - Integration Tests
    
    func testErrorHandlingIntegration() async {
        // Given
        let mockRecordingEngine = MockFailingRecordingEngine()
        let configuration = RecordingConfiguration()
        
        // When
        errorHandler.handleError(
            AppError.recordingFailed(.captureSessionFailed("Integration test")),
            context: .recording
        )
        
        // Then
        XCTAssertNotNil(errorHandler.currentError)
        XCTAssertFalse(errorHandler.errorHistory.isEmpty)
        
        let logEntries = logger.getRecentLogs(limit: 10)
        let hasErrorLog = logEntries.contains { $0.level == .error }
        XCTAssertTrue(hasErrorLog)
    }
    
    func testRecoveryIntegration() async {
        // Given
        let mockRecordingEngine = MockRecordingEngine()
        let configuration = RecordingConfiguration()
        let error = RecordingError.captureSessionFailed("Integration test")
        
        // When
        let recovered = await recoveryManager.recoverFromRecordingFailure(
            error,
            recordingEngine: mockRecordingEngine,
            configuration: configuration
        )
        
        // Then
        XCTAssertTrue(recovered)
        
        let logEntries = logger.getRecentLogs(limit: 10)
        let hasRecoveryLog = logEntries.contains { $0.message.contains("recover") }
        XCTAssertTrue(hasRecoveryLog)
    }
}

// MARK: - Mock Objects

class MockRecordingEngine: RecordingEngineProtocol {
    @Published var isRecording = false
    @Published var isPaused = false
    @Published var currentSession: RecordingSession?
    
    weak var recordingDelegate: RecordingEngineDelegate?
    
    var startRecordingCalled = false
    var stopRecordingCalled = false
    var pauseRecordingCalled = false
    var resumeRecordingCalled = false
    
    func startRecording(configuration: RecordingConfiguration) async throws {
        startRecordingCalled = true
        isRecording = true
        currentSession = RecordingSession(configuration: configuration)
    }
    
    func stopRecording() async throws {
        stopRecordingCalled = true
        isRecording = false
        currentSession = nil
    }
    
    func pauseRecording() async throws {
        pauseRecordingCalled = true
        isPaused = true
    }
    
    func resumeRecording() async throws {
        resumeRecordingCalled = true
        isPaused = false
    }
}

class MockFailingRecordingEngine: RecordingEngineProtocol {
    @Published var isRecording = false
    @Published var isPaused = false
    @Published var currentSession: RecordingSession?
    
    weak var recordingDelegate: RecordingEngineDelegate?
    
    func startRecording(configuration: RecordingConfiguration) async throws {
        throw RecordingError.captureSessionFailed("Mock failure")
    }
    
    func stopRecording() async throws {
        throw RecordingError.captureSessionFailed("Mock failure")
    }
    
    func pauseRecording() async throws {
        throw RecordingError.captureSessionFailed("Mock failure")
    }
    
    func resumeRecording() async throws {
        throw RecordingError.captureSessionFailed("Mock failure")
    }
}

class MockAudioManager: AudioManagerProtocol {
    @Published var audioLevels = AudioLevels()
    @Published var availableDevices: [AudioDevice] = []
    @Published var isMonitoring = false
    
    var setMicrophoneDeviceCalled = false
    
    func configureAudioSources(systemAudio: Bool, microphone: Bool) throws {
        // Mock implementation
    }
    
    func getAvailableAudioDevices() -> [AudioDevice] {
        return [AudioDevice(id: "test", name: "Test Microphone", isDefault: true)]
    }
    
    func setMicrophoneDevice(_ device: AudioDevice) throws {
        setMicrophoneDeviceCalled = true
    }
    
    func startMonitoring() {
        isMonitoring = true
    }
    
    func stopMonitoring() {
        isMonitoring = false
    }
}

class MockExportManager: ExportManagerProtocol {
    @Published var isExporting = false
    @Published var exportProgress: Double = 0.0
    
    var exportRecordingCalled = false
    
    func exportRecording(
        from inputURL: URL,
        to outputURL: URL,
        format: VideoFormat,
        quality: VideoQuality
    ) async throws {
        exportRecordingCalled = true
        // Mock successful export
    }
    
    func cancelExport() {
        isExporting = false
    }
}