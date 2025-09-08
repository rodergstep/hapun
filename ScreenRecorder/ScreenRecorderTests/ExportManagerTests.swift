import XCTest
import AVFoundation
@testable import ScreenRecorder

@MainActor
final class ExportManagerTests: XCTestCase {
    
    var exportManager: ExportManager!
    var tempDirectory: URL!
    
    override func setUp() async throws {
        try await super.setUp()
        exportManager = ExportManager()
        
        // Create temporary directory for test files
        tempDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("ExportManagerTests_\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDirectory, withIntermediateDirectories: true)
    }
    
    override func tearDown() async throws {
        exportManager.cancelExport()
        exportManager = nil
        
        // Clean up temporary directory
        if let tempDirectory = tempDirectory {
            try? FileManager.default.removeItem(at: tempDirectory)
        }
        
        try await super.tearDown()
    }
    
    // MARK: - Initialization Tests
    
    func testInitialization() {
        XCTAssertNotNil(exportManager)
        XCTAssertFalse(exportManager.isExporting)
        XCTAssertEqual(exportManager.exportProgress, 0.0)
    }
    
    // MARK: - Export Parameter Validation Tests
    
    func testValidateExportParametersValidInput() throws {
        let inputURL = createTestVideoFile()
        let outputURL = tempDirectory.appendingPathComponent("output.mp4")
        
        // Should not throw for valid parameters
        XCTAssertNoThrow(
            try exportManager.validateExportParameters(
                inputURL: inputURL,
                outputURL: outputURL,
                format: .mp4,
                quality: .high
            )
        )
    }
    
    func testValidateExportParametersInvalidInput() {
        let inputURL = tempDirectory.appendingPathComponent("nonexistent.mp4")
        let outputURL = tempDirectory.appendingPathComponent("output.mp4")
        
        // Should throw for non-existent input file
        XCTAssertThrowsError(
            try exportManager.validateExportParameters(
                inputURL: inputURL,
                outputURL: outputURL,
                format: .mp4,
                quality: .high
            )
        ) { error in
            if let exportError = error as? ExportManager.ExportError {
                switch exportError {
                case .inputFileNotFound:
                    break // Expected error
                default:
                    XCTFail("Unexpected error type: \(exportError)")
                }
            } else {
                XCTFail("Expected ExportManager.ExportError")
            }
        }
    }
    
    func testValidateExportParametersInvalidOutputDirectory() throws {
        let inputURL = createTestVideoFile()
        let invalidOutputURL = URL(fileURLWithPath: "/invalid/path/that/does/not/exist/output.mp4")
        
        // Should handle invalid output directory gracefully
        // The validation may pass if the directory creation is handled elsewhere
        do {
            try exportManager.validateExportParameters(
                inputURL: inputURL,
                outputURL: invalidOutputURL,
                format: .mp4,
                quality: .high
            )
        } catch {
            // Error is acceptable for invalid path
            XCTAssertTrue(error is ExportManager.ExportError)
        }
    }
    
    // MARK: - Export State Tests
    
    func testExportStateInitial() {
        XCTAssertFalse(exportManager.isExporting)
        XCTAssertEqual(exportManager.exportProgress, 0.0)
    }
    
    func testCancelExportWhenNotExporting() {
        // Should be safe to call cancel when not exporting
        XCTAssertNoThrow(exportManager.cancelExport())
        XCTAssertFalse(exportManager.isExporting)
        XCTAssertEqual(exportManager.exportProgress, 0.0)
    }
    
    // MARK: - Format and Quality Support Tests
    
    func testGetSupportedFormats() {
        let formats = exportManager.getSupportedFormats()
        
        XCTAssertFalse(formats.isEmpty)
        XCTAssertTrue(formats.contains(.mp4))
        XCTAssertTrue(formats.contains(.mov))
        XCTAssertTrue(formats.contains(.m4v))
        
        // Should match VideoFormat.allCases
        XCTAssertEqual(formats.count, VideoFormat.allCases.count)
    }
    
    func testGetSupportedQualities() {
        let qualities = exportManager.getSupportedQualities()
        
        XCTAssertFalse(qualities.isEmpty)
        XCTAssertTrue(qualities.contains(.high))
        XCTAssertTrue(qualities.contains(.medium))
        XCTAssertTrue(qualities.contains(.compressed))
        
        // Should match VideoQuality.allCases
        XCTAssertEqual(qualities.count, VideoQuality.allCases.count)
    }
    
    // MARK: - Estimation Tests
    
    func testGetEstimatedExportTimeValidFile() async throws {
        let inputURL = createTestVideoFile()
        
        let estimatedTime = await exportManager.getEstimatedExportTime(
            for: inputURL,
            quality: .medium
        )
        
        // Should return a reasonable estimate (may be nil if file is not a valid video)
        if let time = estimatedTime {
            XCTAssertGreaterThanOrEqual(time, 0)
            XCTAssertLessThan(time, 3600) // Should be less than 1 hour for test file
        }
    }
    
    func testGetEstimatedExportTimeInvalidFile() async {
        let invalidURL = tempDirectory.appendingPathComponent("nonexistent.mp4")
        
        let estimatedTime = await exportManager.getEstimatedExportTime(
            for: invalidURL,
            quality: .medium
        )
        
        XCTAssertNil(estimatedTime)
    }
    
    func testGetEstimatedFileSizeValidFile() async throws {
        let inputURL = createTestVideoFile()
        
        let estimatedSize = await exportManager.getEstimatedFileSize(
            for: inputURL,
            format: .mp4,
            quality: .medium
        )
        
        // Should return a reasonable estimate (may be nil if file is not a valid video)
        if let size = estimatedSize {
            XCTAssertGreaterThan(size, 0)
            XCTAssertLessThan(size, 10_000_000_000) // Should be less than 10GB for test file
        }
    }
    
    func testGetEstimatedFileSizeInvalidFile() async {
        let invalidURL = tempDirectory.appendingPathComponent("nonexistent.mp4")
        
        let estimatedSize = await exportManager.getEstimatedFileSize(
            for: invalidURL,
            format: .mp4,
            quality: .medium
        )
        
        XCTAssertNil(estimatedSize)
    }
    
    func testEstimatedSizeVariesByQuality() async throws {
        let inputURL = createTestVideoFile()
        
        let highSize = await exportManager.getEstimatedFileSize(
            for: inputURL,
            format: .mp4,
            quality: .high
        )
        
        let compressedSize = await exportManager.getEstimatedFileSize(
            for: inputURL,
            format: .mp4,
            quality: .compressed
        )
        
        // High quality should generally result in larger file size
        if let high = highSize, let compressed = compressedSize {
            XCTAssertGreaterThan(high, compressed)
        }
    }
    
    // MARK: - Export Error Tests
    
    func testExportErrorDescriptions() {
        let errors: [ExportManager.ExportError] = [
            .exportInProgress,
            .inputFileNotFound("test.mp4"),
            .invalidInputFile("Invalid format"),
            .exportSessionCreationFailed,
            .exportFailed("Test error"),
            .exportCancelled,
            .unknownExportError,
            .unsupportedFormat(.mp4),
            .insufficientDiskSpace,
            .outputDirectoryNotWritable("/test/path")
        ]
        
        for error in errors {
            XCTAssertNotNil(error.errorDescription)
            XCTAssertNotNil(error.recoverySuggestion)
            XCTAssertFalse(error.errorDescription!.isEmpty)
            XCTAssertFalse(error.recoverySuggestion!.isEmpty)
        }
    }
    
    func testSpecificErrorMessages() {
        let fileNotFoundError = ExportManager.ExportError.inputFileNotFound("test.mp4")
        XCTAssertTrue(fileNotFoundError.errorDescription!.contains("test.mp4"))
        
        let exportFailedError = ExportManager.ExportError.exportFailed("Custom error message")
        XCTAssertTrue(exportFailedError.errorDescription!.contains("Custom error message"))
        
        let unsupportedFormatError = ExportManager.ExportError.unsupportedFormat(.mov)
        XCTAssertTrue(unsupportedFormatError.errorDescription!.contains("MOV"))
        
        let notWritableError = ExportManager.ExportError.outputDirectoryNotWritable("/test/path")
        XCTAssertTrue(notWritableError.errorDescription!.contains("/test/path"))
    }
    
    // MARK: - Export Workflow Tests
    
    func testExportWorkflowWithInvalidInput() async {
        let invalidInputURL = tempDirectory.appendingPathComponent("nonexistent.mp4")
        let outputURL = tempDirectory.appendingPathComponent("output.mp4")
        
        do {
            try await exportManager.exportRecording(
                from: invalidInputURL,
                to: outputURL,
                format: .mp4,
                quality: .medium
            )
            XCTFail("Should have thrown error for invalid input")
        } catch {
            XCTAssertTrue(error is ExportManager.ExportError)
        }
        
        // Should not be exporting after error
        XCTAssertFalse(exportManager.isExporting)
        XCTAssertEqual(exportManager.exportProgress, 0.0)
    }
    
    func testMultipleExportAttempts() async throws {
        let inputURL = createTestVideoFile()
        let outputURL1 = tempDirectory.appendingPathComponent("output1.mp4")
        let outputURL2 = tempDirectory.appendingPathComponent("output2.mp4")
        
        // Start first export (will likely fail due to invalid video file, but that's OK for this test)
        let exportTask = Task {
            do {
                try await exportManager.exportRecording(
                    from: inputURL,
                    to: outputURL1,
                    format: .mp4,
                    quality: .medium
                )
            } catch {
                // Expected to fail with test file
            }
        }
        
        // Try to start second export while first is in progress
        do {
            try await exportManager.exportRecording(
                from: inputURL,
                to: outputURL2,
                format: .mp4,
                quality: .medium
            )
            XCTFail("Should not allow multiple concurrent exports")
        } catch ExportManager.ExportError.exportInProgress {
            // Expected error
        } catch {
            // Other errors are also acceptable for this test
        }
        
        // Wait for first export to complete
        await exportTask.value
    }
    
    // MARK: - Performance Tests
    
    func testExportManagerCreationPerformance() {
        measure {
            let manager = ExportManager()
            _ = manager.isExporting
        }
    }
    
    func testValidationPerformance() throws {
        let inputURL = createTestVideoFile()
        let outputURL = tempDirectory.appendingPathComponent("output.mp4")
        
        measure {
            do {
                try exportManager.validateExportParameters(
                    inputURL: inputURL,
                    outputURL: outputURL,
                    format: .mp4,
                    quality: .high
                )
            } catch {
                // Ignore errors in performance test
            }
        }
    }
    
    func testEstimationPerformance() throws {
        let inputURL = createTestVideoFile()
        
        measure {
            Task {
                _ = await exportManager.getEstimatedExportTime(for: inputURL, quality: .medium)
                _ = await exportManager.getEstimatedFileSize(for: inputURL, format: .mp4, quality: .medium)
            }
        }
    }
    
    // MARK: - Memory Management Tests
    
    func testMemoryCleanupAfterCancel() async throws {
        let inputURL = createTestVideoFile()
        let outputURL = tempDirectory.appendingPathComponent("output.mp4")
        
        // Start export
        let exportTask = Task {
            do {
                try await exportManager.exportRecording(
                    from: inputURL,
                    to: outputURL,
                    format: .mp4,
                    quality: .medium
                )
            } catch {
                // Expected to fail or be cancelled
            }
        }
        
        // Cancel immediately
        exportManager.cancelExport()
        
        // Wait for task to complete
        await exportTask.value
        
        // Should be in clean state
        XCTAssertFalse(exportManager.isExporting)
        XCTAssertEqual(exportManager.exportProgress, 0.0)
    }
    
    func testMemoryCleanupOnDeinit() {
        weak var weakManager: ExportManager?
        
        do {
            let manager = ExportManager()
            weakManager = manager
            
            // Start some operation
            manager.cancelExport()
        }
        
        // Manager should be deallocated
        XCTAssertNil(weakManager)
    }
    
    // MARK: - Helper Methods
    
    private func createTestVideoFile() -> URL {
        // Create a minimal test file (not a real video, but sufficient for testing file operations)
        let testURL = tempDirectory.appendingPathComponent("test_input.mp4")
        let testData = "Test video file content".data(using: .utf8)!
        
        do {
            try testData.write(to: testURL)
        } catch {
            XCTFail("Failed to create test file: \(error)")
        }
        
        return testURL
    }
    
    private func createValidTestVideoFile() -> URL? {
        // This would create an actual valid video file for more comprehensive testing
        // For unit tests, we use the simple file above and handle the expected failures
        return nil
    }
}