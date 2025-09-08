import XCTest
import SwiftUI
@testable import ScreenRecorder

@MainActor
final class MainViewUITests: XCTestCase {
    
    var viewModel: MainViewModel!
    var audioManager: AudioManager!
    
    override func setUp() async throws {
        try await super.setUp()
        viewModel = MainViewModel()
        audioManager = AudioManager()
    }
    
    override func tearDown() async throws {
        viewModel = nil
        audioManager = nil
        try await super.tearDown()
    }
    
    // MARK: - Recording Controls Tests
    
    func testRecordingControlsInitialState() throws {
        // Given: Fresh view model
        
        // Then: Initial state should be correct
        XCTAssertFalse(viewModel.isRecording, "Should not be recording initially")
        XCTAssertFalse(viewModel.isPaused, "Should not be paused initially")
        XCTAssertTrue(viewModel.canStartRecording, "Should be able to start recording initially")
        XCTAssertFalse(viewModel.canStopRecording, "Should not be able to stop recording initially")
        XCTAssertEqual(viewModel.recordingStatusText, "Ready", "Status should be 'Ready' initially")
        XCTAssertEqual(viewModel.formattedDuration, "00:00", "Duration should be 00:00 initially")
    }
    
    func testRecordingStatusIndicatorStates() throws {
        // Test Ready state
        XCTAssertEqual(viewModel.recordingStatusText, "Ready")
        
        // Simulate recording state
        viewModel.isRecording = true
        viewModel.isPaused = false
        XCTAssertEqual(viewModel.recordingStatusText, "Recording")
        
        // Simulate paused state
        viewModel.isPaused = true
        XCTAssertEqual(viewModel.recordingStatusText, "Paused")
    }
    
    func testDurationFormatting() throws {
        // Test various duration formats
        viewModel.recordingDuration = 0
        XCTAssertEqual(viewModel.formattedDuration, "00:00")
        
        viewModel.recordingDuration = 65 // 1 minute 5 seconds
        XCTAssertEqual(viewModel.formattedDuration, "01:05")
        
        viewModel.recordingDuration = 3661 // 1 hour 1 minute 1 second (should show as 61:01)
        XCTAssertEqual(viewModel.formattedDuration, "61:01")
    }
    
    // MARK: - Capture Mode Tests
    
    func testCaptureModeSelection() throws {
        // Test initial capture mode
        XCTAssertEqual(
            CaptureMode.from(viewModel.recordingConfiguration.captureType),
            .fullScreen,
            "Initial capture mode should be full screen"
        )
        
        // Test updating capture type
        viewModel.updateCaptureType(.window(123))
        if case .window(let windowID) = viewModel.recordingConfiguration.captureType {
            XCTAssertEqual(windowID, 123, "Window ID should be updated")
        } else {
            XCTFail("Capture type should be window")
        }
        
        // Test area capture
        let testRect = CGRect(x: 100, y: 100, width: 800, height: 600)
        viewModel.updateCaptureType(.area(testRect))
        if case .area(let rect) = viewModel.recordingConfiguration.captureType {
            XCTAssertEqual(rect, testRect, "Area rect should be updated")
        } else {
            XCTFail("Capture type should be area")
        }
    }
    
    func testCaptureModeDescriptions() throws {
        XCTAssertEqual(CaptureMode.fullScreen.displayName, "Full Screen")
        XCTAssertEqual(CaptureMode.window.displayName, "Window")
        XCTAssertEqual(CaptureMode.area.displayName, "Area")
        
        XCTAssertFalse(CaptureMode.fullScreen.description.isEmpty)
        XCTAssertFalse(CaptureMode.window.description.isEmpty)
        XCTAssertFalse(CaptureMode.area.description.isEmpty)
    }
    
    // MARK: - Audio Configuration Tests
    
    func testAudioSettingsUpdate() throws {
        // Test initial audio settings
        let initialSettings = viewModel.recordingConfiguration.audioSettings
        XCTAssertTrue(initialSettings.includeSystemAudio, "System audio should be enabled by default")
        XCTAssertFalse(initialSettings.includeMicrophone, "Microphone should be disabled by default")
        
        // Test updating audio settings
        viewModel.updateAudioSettings(systemAudio: false, microphone: true)
        let updatedSettings = viewModel.recordingConfiguration.audioSettings
        XCTAssertFalse(updatedSettings.includeSystemAudio, "System audio should be disabled")
        XCTAssertTrue(updatedSettings.includeMicrophone, "Microphone should be enabled")
    }
    
    func testAudioLevelMeterValues() throws {
        // Test audio level normalization
        let levels = AudioLevels(systemAudioLevel: 1.5, microphoneLevel: -0.5)
        XCTAssertEqual(levels.systemAudioLevel, 1.0, "System audio level should be clamped to 1.0")
        XCTAssertEqual(levels.microphoneLevel, 0.0, "Microphone level should be clamped to 0.0")
        
        let normalLevels = AudioLevels(systemAudioLevel: 0.7, microphoneLevel: 0.3)
        XCTAssertEqual(normalLevels.systemAudioLevel, 0.7, accuracy: 0.01)
        XCTAssertEqual(normalLevels.microphoneLevel, 0.3, accuracy: 0.01)
    }
    
    // MARK: - Settings Panel Tests
    
    func testVideoQualityUpdate() throws {
        // Test initial quality
        XCTAssertEqual(viewModel.recordingConfiguration.videoSettings.quality, .high)
        
        // Test updating quality
        viewModel.updateVideoQuality(.compressed)
        XCTAssertEqual(viewModel.recordingConfiguration.videoSettings.quality, .compressed)
        
        // Test quality properties
        XCTAssertGreaterThan(VideoQuality.high.bitRate, VideoQuality.medium.bitRate)
        XCTAssertGreaterThan(VideoQuality.medium.bitRate, VideoQuality.compressed.bitRate)
    }
    
    func testVideoFormatUpdate() throws {
        // Test initial format
        XCTAssertEqual(viewModel.recordingConfiguration.outputSettings.format, .mp4)
        
        // Test updating format
        viewModel.updateVideoFormat(.mov)
        XCTAssertEqual(viewModel.recordingConfiguration.outputSettings.format, .mov)
        
        // Test format properties
        XCTAssertEqual(VideoFormat.mp4.fileExtension, "mp4")
        XCTAssertEqual(VideoFormat.mov.fileExtension, "mov")
        XCTAssertEqual(VideoFormat.m4v.fileExtension, "m4v")
    }
    
    func testResolutionPresets() throws {
        let hd720 = ResolutionPreset.hd720
        XCTAssertEqual(hd720.size.width, 1280)
        XCTAssertEqual(hd720.size.height, 720)
        
        let hd1080 = ResolutionPreset.hd1080
        XCTAssertEqual(hd1080.size.width, 1920)
        XCTAssertEqual(hd1080.size.height, 1080)
        
        let uhd4k = ResolutionPreset.uhd4k
        XCTAssertEqual(uhd4k.size.width, 3840)
        XCTAssertEqual(uhd4k.size.height, 2160)
    }
    
    func testResolutionPresetFromSize() throws {
        let hd720Size = CGSize(width: 1280, height: 720)
        XCTAssertEqual(ResolutionPreset.from(hd720Size), .hd720)
        
        let hd1080Size = CGSize(width: 1920, height: 1080)
        XCTAssertEqual(ResolutionPreset.from(hd1080Size), .hd1080)
        
        let customSize = CGSize(width: 1600, height: 900)
        XCTAssertEqual(ResolutionPreset.from(customSize), .custom)
    }
    
    // MARK: - Error Handling Tests
    
    func testErrorMessageHandling() throws {
        // Test initial error state
        XCTAssertFalse(viewModel.showingError, "Should not be showing error initially")
        XCTAssertNil(viewModel.errorMessage, "Error message should be nil initially")
        
        // Simulate error through delegate
        let testError = RecordingError.permissionDenied(.screenRecording)
        viewModel.recordingDidFail(testError)
        
        XCTAssertTrue(viewModel.showingError, "Should be showing error after failure")
        XCTAssertNotNil(viewModel.errorMessage, "Error message should not be nil after failure")
        XCTAssertTrue(
            viewModel.errorMessage?.contains("Permission denied") == true,
            "Error message should contain permission denied text"
        )
    }
    
    // MARK: - Configuration Validation Tests
    
    func testRecordingConfigurationValidation() throws {
        let config = viewModel.recordingConfiguration
        
        // Test video settings validation
        XCTAssertGreaterThan(config.videoSettings.resolution.width, 0)
        XCTAssertGreaterThan(config.videoSettings.resolution.height, 0)
        XCTAssertGreaterThan(config.videoSettings.frameRate, 0)
        XCTAssertLessThanOrEqual(config.videoSettings.frameRate, 60)
        
        // Test audio settings validation
        XCTAssertGreaterThanOrEqual(config.audioSettings.systemAudioVolume, 0.0)
        XCTAssertLessThanOrEqual(config.audioSettings.systemAudioVolume, 1.0)
        XCTAssertGreaterThanOrEqual(config.audioSettings.microphoneVolume, 0.0)
        XCTAssertLessThanOrEqual(config.audioSettings.microphoneVolume, 1.0)
        
        // Test output settings validation
        XCTAssertFalse(config.outputSettings.outputURL.path.isEmpty)
        XCTAssertTrue(config.outputSettings.outputURL.pathExtension == config.outputSettings.format.fileExtension)
    }
    
    // MARK: - Integration Tests
    
    func testViewModelServiceIntegration() throws {
        // Test that view model properly coordinates with services
        XCTAssertNotNil(viewModel, "View model should be initialized")
        
        // Test permission checking
        XCTAssertFalse(viewModel.canStartRecording || viewModel.canStopRecording, 
                      "Should not be able to record without proper setup")
    }
    
    func testAudioManagerIntegration() throws {
        // Test audio manager initialization
        XCTAssertNotNil(audioManager, "Audio manager should be initialized")
        XCTAssertFalse(audioManager.isMonitoring, "Should not be monitoring initially")
        XCTAssertNotNil(audioManager.audioLevels, "Audio levels should be initialized")
    }
    
    // MARK: - Performance Tests
    
    func testViewModelPerformance() throws {
        measure {
            // Test configuration updates performance
            for i in 0..<100 {
                viewModel.updateVideoQuality(i % 2 == 0 ? .high : .compressed)
                viewModel.updateVideoFormat(i % 2 == 0 ? .mp4 : .mov)
                viewModel.updateAudioSettings(
                    systemAudio: i % 2 == 0,
                    microphone: i % 3 == 0
                )
            }
        }
    }
    
    func testAudioLevelUpdatesPerformance() throws {
        measure {
            // Simulate rapid audio level updates
            for i in 0..<1000 {
                let level = Float(i % 100) / 100.0
                _ = AudioLevels(systemAudioLevel: level, microphoneLevel: level)
            }
        }
    }
}

// MARK: - Test Helpers

extension MainViewUITests {
    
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
                format: .mp4
            )
        )
    }
    
    func simulateRecordingSession() -> RecordingSession {
        let config = createTestConfiguration()
        return RecordingSession(configuration: config)
    }
}