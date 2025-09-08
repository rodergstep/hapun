import XCTest
@testable import ScreenRecorder

@MainActor
final class SettingsManagerBasicTests: XCTestCase {
    
    var settingsManager: SettingsManager!
    
    override func setUp() {
        super.setUp()
        settingsManager = SettingsManager()
    }
    
    override func tearDown() {
        settingsManager = nil
        super.tearDown()
    }
    
    func testSettingsManagerInitialization() {
        // Test that SettingsManager initializes properly
        XCTAssertNotNil(settingsManager)
        XCTAssertNotNil(settingsManager.defaultConfiguration)
        XCTAssertNotNil(settingsManager.keyboardShortcuts)
    }
    
    func testDefaultConfiguration() {
        // Test default configuration values
        let config = settingsManager.defaultConfiguration
        
        XCTAssertEqual(config.captureType, .fullScreen)
        XCTAssertTrue(config.audioSettings.includeSystemAudio)
        XCTAssertFalse(config.audioSettings.includeMicrophone)
        XCTAssertEqual(config.videoSettings.quality, .high)
        XCTAssertEqual(config.videoSettings.frameRate, 30)
        XCTAssertEqual(config.outputSettings.format, .mp4)
    }
    
    func testSaveAndLoadConfiguration() {
        // Create a test configuration
        let testConfig = RecordingConfiguration(
            captureType: .area(CGRect(x: 0, y: 0, width: 800, height: 600)),
            audioSettings: AudioSettings(
                includeSystemAudio: false,
                includeMicrophone: true,
                microphoneDevice: nil,
                systemAudioVolume: 0.8,
                microphoneVolume: 0.9
            ),
            videoSettings: VideoSettings(
                resolution: CGSize(width: 1280, height: 720),
                frameRate: 60,
                quality: .medium
            ),
            outputSettings: OutputSettings(
                format: .mov,
                outputURL: URL(fileURLWithPath: "/tmp/test.mov")
            )
        )
        
        // Save and load
        settingsManager.saveConfiguration(testConfig)
        let loadedConfig = settingsManager.loadConfiguration()
        
        // Verify
        XCTAssertEqual(loadedConfig.audioSettings.includeSystemAudio, false)
        XCTAssertEqual(loadedConfig.audioSettings.includeMicrophone, true)
        XCTAssertEqual(loadedConfig.videoSettings.quality, .medium)
        XCTAssertEqual(loadedConfig.videoSettings.frameRate, 60)
        XCTAssertEqual(loadedConfig.outputSettings.format, .mov)
    }
    
    func testValidateValidSettings() {
        // Default settings should be valid
        let errors = settingsManager.validateSettings()
        XCTAssertTrue(errors.isEmpty, "Default settings should be valid")
    }
    
    func testRecentSessions() {
        // Test adding recent sessions
        let session = RecordingSession(
            id: UUID(),
            startTime: Date(),
            configuration: settingsManager.defaultConfiguration
        )
        
        settingsManager.addRecentSession(session)
        XCTAssertEqual(settingsManager.recentSessions.count, 1)
        XCTAssertEqual(settingsManager.recentSessions.first?.id, session.id)
        
        // Test clearing sessions
        settingsManager.clearRecentSessions()
        XCTAssertEqual(settingsManager.recentSessions.count, 0)
    }
    
    func testKeyboardShortcuts() {
        // Test saving and loading keyboard shortcuts
        let testShortcuts = KeyboardShortcuts(
            startRecording: KeyboardShortcut(key: .f1, modifiers: [.command]),
            stopRecording: KeyboardShortcut(key: .f2, modifiers: [.command]),
            pauseResume: KeyboardShortcut(key: .f3, modifiers: [.command])
        )
        
        settingsManager.saveKeyboardShortcuts(testShortcuts)
        let loadedShortcuts = settingsManager.loadKeyboardShortcuts()
        
        XCTAssertEqual(loadedShortcuts.startRecording, testShortcuts.startRecording)
        XCTAssertEqual(loadedShortcuts.stopRecording, testShortcuts.stopRecording)
        XCTAssertEqual(loadedShortcuts.pauseResume, testShortcuts.pauseResume)
    }
}