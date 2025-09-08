import XCTest
@testable import ScreenRecorder

final class ModelTests: XCTestCase {
    
    // MARK: - RecordingConfiguration Tests
    
    func testRecordingConfigurationDefaults() {
        let config = RecordingConfiguration()
        
        XCTAssertEqual(config.captureType, .fullScreen)
        XCTAssertTrue(config.audioSettings.includeSystemAudio)
        XCTAssertFalse(config.audioSettings.includeMicrophone)
        XCTAssertEqual(config.videoSettings.frameRate, 30)
        XCTAssertEqual(config.videoSettings.quality, .high)
        XCTAssertEqual(config.outputSettings.format, .mp4)
    }
    
    func testCaptureTypeDescription() {
        XCTAssertEqual(CaptureType.fullScreen.description, "Full Screen")
        XCTAssertEqual(CaptureType.window(123).description, "Window")
        XCTAssertEqual(CaptureType.area(CGRect.zero).description, "Custom Area")
    }
    
    func testCaptureTypeEquality() {
        XCTAssertEqual(CaptureType.fullScreen, CaptureType.fullScreen)
        XCTAssertEqual(CaptureType.window(123), CaptureType.window(123))
        XCTAssertNotEqual(CaptureType.window(123), CaptureType.window(456))
        XCTAssertEqual(CaptureType.area(CGRect(x: 0, y: 0, width: 100, height: 100)), 
                      CaptureType.area(CGRect(x: 0, y: 0, width: 100, height: 100)))
    }
    
    // MARK: - AudioSettings Tests
    
    func testAudioSettingsVolumeValidation() {
        let settings1 = AudioSettings(systemAudioVolume: 1.5, microphoneVolume: -0.5)
        XCTAssertEqual(settings1.systemAudioVolume, 1.0)
        XCTAssertEqual(settings1.microphoneVolume, 0.0)
        
        let settings2 = AudioSettings(systemAudioVolume: 0.5, microphoneVolume: 0.8)
        XCTAssertEqual(settings2.systemAudioVolume, 0.5)
        XCTAssertEqual(settings2.microphoneVolume, 0.8)
    }
    
    func testAudioDevice() {
        let device = AudioDevice(id: "test-id", name: "Test Device", isDefault: true)
        XCTAssertEqual(device.id, "test-id")
        XCTAssertEqual(device.name, "Test Device")
        XCTAssertTrue(device.isDefault)
    }
    
    func testAudioLevels() {
        let levels = AudioLevels(systemAudioLevel: 1.5, microphoneLevel: -0.5)
        XCTAssertEqual(levels.systemAudioLevel, 1.0)
        XCTAssertEqual(levels.microphoneLevel, 0.0)
        XCTAssertTrue(levels.timestamp.timeIntervalSinceNow < 1.0)
    }
    
    // MARK: - VideoSettings Tests
    
    func testVideoSettingsFrameRateValidation() {
        let settings1 = VideoSettings(frameRate: 0)
        XCTAssertEqual(settings1.frameRate, 1)
        
        let settings2 = VideoSettings(frameRate: 120)
        XCTAssertEqual(settings2.frameRate, 60)
        
        let settings3 = VideoSettings(frameRate: 30)
        XCTAssertEqual(settings3.frameRate, 30)
    }
    
    func testVideoQualityBitRates() {
        XCTAssertEqual(VideoQuality.high.bitRate, 8_000_000)
        XCTAssertEqual(VideoQuality.medium.bitRate, 4_000_000)
        XCTAssertEqual(VideoQuality.compressed.bitRate, 2_000_000)
    }
    
    func testVideoQualityCompressionProperties() {
        let highProps = VideoQuality.high.compressionProperties
        XCTAssertEqual(highProps["AVVideoAverageBitRateKey"] as? Int, 8_000_000)
        
        let mediumProps = VideoQuality.medium.compressionProperties
        XCTAssertEqual(mediumProps["AVVideoAverageBitRateKey"] as? Int, 4_000_000)
        
        let compressedProps = VideoQuality.compressed.compressionProperties
        XCTAssertEqual(compressedProps["AVVideoAverageBitRateKey"] as? Int, 2_000_000)
    }
    
    // MARK: - VideoFormat Tests
    
    func testVideoFormatExtensions() {
        XCTAssertEqual(VideoFormat.mp4.fileExtension, "mp4")
        XCTAssertEqual(VideoFormat.mov.fileExtension, "mov")
        XCTAssertEqual(VideoFormat.m4v.fileExtension, "m4v")
    }
    
    func testVideoFormatUTTypes() {
        XCTAssertEqual(VideoFormat.mp4.utType, "public.mpeg-4")
        XCTAssertEqual(VideoFormat.mov.utType, "com.apple.quicktime-movie")
        XCTAssertEqual(VideoFormat.m4v.utType, "com.apple.m4v-video")
    }
    
    // MARK: - OutputSettings Tests
    
    func testOutputSettingsDefaultURL() {
        let settings = OutputSettings()
        XCTAssertTrue(settings.outputURL.path.contains("ScreenRecording_"))
        XCTAssertTrue(settings.outputURL.path.hasSuffix(".mp4"))
    }
    
    func testOutputSettingsCustomURL() {
        let customURL = URL(fileURLWithPath: "/tmp/test.mov")
        let settings = OutputSettings(format: .mov, outputURL: customURL)
        XCTAssertEqual(settings.outputURL, customURL)
        XCTAssertEqual(settings.format, .mov)
    }
    
    // MARK: - RecordingSession Tests
    
    func testRecordingSessionInitialization() {
        let config = RecordingConfiguration()
        let session = RecordingSession(configuration: config)
        
        XCTAssertNotNil(session.id)
        XCTAssertTrue(session.startTime.timeIntervalSinceNow < 1.0)
        XCTAssertNil(session.endTime)
        XCTAssertNil(session.outputURL)
        XCTAssertNil(session.fileSize)
        XCTAssertFalse(session.isCompleted)
    }
    
    func testRecordingSessionDuration() {
        let config = RecordingConfiguration()
        var session = RecordingSession(configuration: config)
        
        // Test ongoing duration
        let ongoingDuration = session.duration
        XCTAssertTrue(ongoingDuration >= 0)
        
        // Test completed duration
        let outputURL = URL(fileURLWithPath: "/tmp/test.mp4")
        session.complete(outputURL: outputURL)
        
        let completedDuration = session.duration
        XCTAssertTrue(completedDuration >= ongoingDuration)
        XCTAssertTrue(session.isCompleted)
        XCTAssertEqual(session.outputURL, outputURL)
    }
    
    func testRecordingSessionFormattedDuration() {
        let config = RecordingConfiguration()
        var session = RecordingSession(configuration: config)
        
        // Simulate a 1 hour, 23 minutes, 45 seconds recording
        session.endTime = session.startTime.addingTimeInterval(5025) // 1:23:45
        
        XCTAssertEqual(session.formattedDuration, "01:23:45")
        
        // Simulate a 5 minutes, 30 seconds recording
        session.endTime = session.startTime.addingTimeInterval(330) // 5:30
        
        XCTAssertEqual(session.formattedDuration, "05:30")
    }
    
    // MARK: - KeyboardShortcut Tests
    
    func testKeyboardShortcutDisplayString() {
        let shortcut = KeyboardShortcut(key: .r, modifiers: [.command, .shift])
        XCTAssertEqual(shortcut.displayString, "⌘⇧R")
        
        let shortcut2 = KeyboardShortcut(key: .f1, modifiers: [.control, .option])
        XCTAssertEqual(shortcut2.displayString, "⌃⌥F1")
    }
    
    func testKeyboardShortcutEquality() {
        let shortcut1 = KeyboardShortcut(key: .r, modifiers: [.command, .shift])
        let shortcut2 = KeyboardShortcut(key: .r, modifiers: [.shift, .command])
        let shortcut3 = KeyboardShortcut(key: .s, modifiers: [.command, .shift])
        
        XCTAssertEqual(shortcut1, shortcut2) // Order of modifiers shouldn't matter
        XCTAssertNotEqual(shortcut1, shortcut3)
    }
    
    func testKeyboardShortcutsDefaults() {
        let shortcuts = KeyboardShortcuts()
        
        XCTAssertEqual(shortcuts.startRecording.key, .r)
        XCTAssertTrue(shortcuts.startRecording.modifiers.contains(.command))
        XCTAssertTrue(shortcuts.startRecording.modifiers.contains(.shift))
        
        XCTAssertEqual(shortcuts.stopRecording.key, .s)
        XCTAssertEqual(shortcuts.pauseResume.key, .p)
    }
    
    // MARK: - KeyCode Tests
    
    func testKeyCodeDisplayStrings() {
        XCTAssertEqual(KeyCode.a.displayString, "A")
        XCTAssertEqual(KeyCode.space.displayString, "Space")
        XCTAssertEqual(KeyCode.enter.displayString, "⏎")
        XCTAssertEqual(KeyCode.escape.displayString, "⎋")
        XCTAssertEqual(KeyCode.f1.displayString, "F1")
        XCTAssertEqual(KeyCode.up.displayString, "↑")
    }
    
    func testKeyCodeCarbonKeyCodes() {
        XCTAssertEqual(KeyCode.a.carbonKeyCode, 0x00)
        XCTAssertEqual(KeyCode.r.carbonKeyCode, 0x0F)
        XCTAssertEqual(KeyCode.space.carbonKeyCode, 0x31)
        XCTAssertEqual(KeyCode.f1.carbonKeyCode, 0x7A)
    }
    
    // MARK: - ModifierKey Tests
    
    func testModifierKeySymbols() {
        XCTAssertEqual(ModifierKey.command.symbol, "⌘")
        XCTAssertEqual(ModifierKey.option.symbol, "⌥")
        XCTAssertEqual(ModifierKey.control.symbol, "⌃")
        XCTAssertEqual(ModifierKey.shift.symbol, "⇧")
    }
    
    func testModifierKeyCarbonModifiers() {
        XCTAssertEqual(ModifierKey.command.carbonModifier, 0x0100)
        XCTAssertEqual(ModifierKey.option.carbonModifier, 0x0800)
        XCTAssertEqual(ModifierKey.control.carbonModifier, 0x1000)
        XCTAssertEqual(ModifierKey.shift.carbonModifier, 0x0200)
    }
    
    // MARK: - PermissionStatus Tests
    
    func testPermissionStatusAuthorization() {
        XCTAssertTrue(PermissionStatus.authorized.isAuthorized)
        XCTAssertFalse(PermissionStatus.denied.isAuthorized)
        XCTAssertFalse(PermissionStatus.notDetermined.isAuthorized)
        XCTAssertFalse(PermissionStatus.restricted.isAuthorized)
    }
    
    // MARK: - RecordingError Tests
    
    func testRecordingErrorDescriptions() {
        let permissionError = RecordingError.permissionDenied(.screenRecording)
        XCTAssertTrue(permissionError.errorDescription?.contains("Permission denied") == true)
        
        let configError = RecordingError.configurationInvalid("Test message")
        XCTAssertTrue(configError.errorDescription?.contains("Invalid configuration") == true)
        
        let captureError = RecordingError.captureSessionFailed("Test message")
        XCTAssertTrue(captureError.errorDescription?.contains("Screen capture failed") == true)
    }
    
    func testRecordingErrorRecoverySuggestions() {
        let permissionError = RecordingError.permissionDenied(.microphone)
        XCTAssertTrue(permissionError.recoverySuggestion?.contains("System Preferences") == true)
        
        let exportError = RecordingError.exportFailed("Test message")
        XCTAssertTrue(exportError.recoverySuggestion?.contains("disk space") == true)
    }
    
    // MARK: - HotkeyAction Tests
    
    func testHotkeyActionDisplayNames() {
        XCTAssertEqual(HotkeyAction.startRecording.displayName, "Start Recording")
        XCTAssertEqual(HotkeyAction.stopRecording.displayName, "Stop Recording")
        XCTAssertEqual(HotkeyAction.pauseResume.displayName, "Pause/Resume")
    }
}