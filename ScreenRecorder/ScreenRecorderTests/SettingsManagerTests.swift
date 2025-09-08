import XCTest
@testable import ScreenRecorder

@MainActor
final class SettingsManagerTests: XCTestCase {
    
    var settingsManager: SettingsManager!
    var testUserDefaults: UserDefaults!
    
    override func setUp() {
        super.setUp()
        
        // Use a test suite name to avoid conflicts with real app data
        testUserDefaults = UserDefaults(suiteName: "SettingsManagerTests")!
        
        // Clear any existing test data
        testUserDefaults.removePersistentDomain(forName: "SettingsManagerTests")
        
        settingsManager = SettingsManager()
    }
    
    override func tearDown() {
        // Clean up test data
        testUserDefaults.removePersistentDomain(forName: "SettingsManagerTests")
        testUserDefaults = nil
        settingsManager = nil
        
        super.tearDown()
    }
    
    // MARK: - Configuration Tests
    
    func testSaveAndLoadConfiguration() {
        // Given
        let testConfiguration = createTestConfiguration()
        
        // When
        settingsManager.saveConfiguration(testConfiguration)
        let loadedConfiguration = settingsManager.loadConfiguration()
        
        // Then
        XCTAssertEqual(loadedConfiguration.captureType, testConfiguration.captureType)
        XCTAssertEqual(loadedConfiguration.audioSettings.includeSystemAudio, testConfiguration.audioSettings.includeSystemAudio)
        XCTAssertEqual(loadedConfiguration.audioSettings.includeMicrophone, testConfiguration.audioSettings.includeMicrophone)
        XCTAssertEqual(loadedConfiguration.videoSettings.quality, testConfiguration.videoSettings.quality)
        XCTAssertEqual(loadedConfiguration.videoSettings.frameRate, testConfiguration.videoSettings.frameRate)
        XCTAssertEqual(loadedConfiguration.outputSettings.format, testConfiguration.outputSettings.format)
    }
    
    func testDefaultConfiguration() {
        // When
        let defaultConfig = settingsManager.loadConfiguration()
        
        // Then
        XCTAssertEqual(defaultConfig.captureType, .fullScreen)
        XCTAssertTrue(defaultConfig.audioSettings.includeSystemAudio)
        XCTAssertFalse(defaultConfig.audioSettings.includeMicrophone)
        XCTAssertEqual(defaultConfig.videoSettings.quality, .high)
        XCTAssertEqual(defaultConfig.videoSettings.frameRate, 30)
        XCTAssertEqual(defaultConfig.outputSettings.format, .mp4)
    }
    
    // MARK: - Recent Sessions Tests
    
    func testAddRecentSession() {
        // Given
        let session = createTestSession()
        
        // When
        settingsManager.addRecentSession(session)
        
        // Then
        XCTAssertEqual(settingsManager.recentSessions.count, 1)
        XCTAssertEqual(settingsManager.recentSessions.first?.id, session.id)
    }
    
    func testRecentSessionsLimit() {
        // Given - Add more than the maximum number of sessions
        for i in 0..<15 {
            let session = RecordingSession(
                id: UUID(),
                startTime: Date().addingTimeInterval(TimeInterval(i)),
                configuration: createTestConfiguration()
            )
            settingsManager.addRecentSession(session)
        }
        
        // Then - Should only keep the most recent 10
        XCTAssertEqual(settingsManager.recentSessions.count, 10)
        
        // The most recent session should be first
        XCTAssertTrue(settingsManager.recentSessions.first!.startTime > settingsManager.recentSessions.last!.startTime)
    }
    
    func testClearRecentSessions() {
        // Given
        settingsManager.addRecentSession(createTestSession())
        XCTAssertEqual(settingsManager.recentSessions.count, 1)
        
        // When
        settingsManager.clearRecentSessions()
        
        // Then
        XCTAssertEqual(settingsManager.recentSessions.count, 0)
    }
    
    // MARK: - Keyboard Shortcuts Tests
    
    func testSaveAndLoadKeyboardShortcuts() {
        // Given
        let testShortcuts = KeyboardShortcuts(
            startRecording: KeyboardShortcut(key: .f1, modifiers: [.command]),
            stopRecording: KeyboardShortcut(key: .f2, modifiers: [.command]),
            pauseResume: KeyboardShortcut(key: .f3, modifiers: [.command])
        )
        
        // When
        settingsManager.saveKeyboardShortcuts(testShortcuts)
        let loadedShortcuts = settingsManager.loadKeyboardShortcuts()
        
        // Then
        XCTAssertEqual(loadedShortcuts.startRecording, testShortcuts.startRecording)
        XCTAssertEqual(loadedShortcuts.stopRecording, testShortcuts.stopRecording)
        XCTAssertEqual(loadedShortcuts.pauseResume, testShortcuts.pauseResume)
    }
    
    // MARK: - Settings Validation Tests
    
    func testValidateValidSettings() {
        // Given - Default settings should be valid
        let errors = settingsManager.validateSettings()
        
        // Then
        XCTAssertTrue(errors.isEmpty, "Default settings should be valid")
    }
    
    func testValidateInvalidFrameRate() {
        // Given - Configuration with invalid frame rate
        let invalidConfig = RecordingConfiguration(
            captureType: .fullScreen,
            audioSettings: AudioSettings(
                includeSystemAudio: true,
                includeMicrophone: false,
                microphoneDevice: nil,
                systemAudioVolume: 1.0,
                microphoneVolume: 1.0
            ),
            videoSettings: VideoSettings(
                resolution: CGSize(width: 1920, height: 1080),
                frameRate: -1, // Invalid frame rate
                quality: .high
            ),
            outputSettings: OutputSettings(
                format: .mp4,
                outputURL: URL(fileURLWithPath: "/tmp/test.mp4")
            )
        )
        
        settingsManager.saveConfiguration(invalidConfig)
        
        // When
        let errors = settingsManager.validateSettings()
        
        // Then
        XCTAssertFalse(errors.isEmpty)
        XCTAssertTrue(errors.contains { error in
            if case .invalidFrameRate = error {
                return true
            }
            return false
        })
    }
    
    func testValidateInvalidResolution() {
        // Given - Configuration with invalid resolution
        let invalidConfig = RecordingConfiguration(
            captureType: .fullScreen,
            audioSettings: AudioSettings(
                includeSystemAudio: true,
                includeMicrophone: false,
                microphoneDevice: nil,
                systemAudioVolume: 1.0,
                microphoneVolume: 1.0
            ),
            videoSettings: VideoSettings(
                resolution: CGSize(width: 0, height: 0), // Invalid resolution
                frameRate: 30,
                quality: .high
            ),
            outputSettings: OutputSettings(
                format: .mp4,
                outputURL: URL(fileURLWithPath: "/tmp/test.mp4")
            )
        )
        
        settingsManager.saveConfiguration(invalidConfig)
        
        // When
        let errors = settingsManager.validateSettings()
        
        // Then
        XCTAssertFalse(errors.isEmpty)
        XCTAssertTrue(errors.contains { error in
            if case .invalidResolution = error {
                return true
            }
            return false
        })
    }
    
    func testValidateDuplicateKeyboardShortcuts() {
        // Given - Shortcuts with duplicates
        let duplicateShortcuts = KeyboardShortcuts(
            startRecording: KeyboardShortcut(key: .r, modifiers: [.command]),
            stopRecording: KeyboardShortcut(key: .r, modifiers: [.command]), // Duplicate
            pauseResume: KeyboardShortcut(key: .p, modifiers: [.command])
        )
        
        settingsManager.saveKeyboardShortcuts(duplicateShortcuts)
        
        // When
        let errors = settingsManager.validateSettings()
        
        // Then
        XCTAssertFalse(errors.isEmpty)
        XCTAssertTrue(errors.contains { error in
            if case .duplicateKeyboardShortcuts = error {
                return true
            }
            return false
        })
    }
    
    func testFixValidationErrors() {
        // Given - Configuration with multiple errors
        let invalidConfig = RecordingConfiguration(
            captureType: .fullScreen,
            audioSettings: AudioSettings(
                includeSystemAudio: true,
                includeMicrophone: false,
                microphoneDevice: nil,
                systemAudioVolume: 1.0,
                microphoneVolume: 1.0
            ),
            videoSettings: VideoSettings(
                resolution: CGSize(width: -100, height: -100), // Invalid
                frameRate: 200, // Invalid
                quality: .high
            ),
            outputSettings: OutputSettings(
                format: .mp4,
                outputURL: URL(fileURLWithPath: "/nonexistent/path/test.mp4") // Invalid path
            )
        )
        
        settingsManager.saveConfiguration(invalidConfig)
        
        let duplicateShortcuts = KeyboardShortcuts(
            startRecording: KeyboardShortcut(key: .r, modifiers: [.command]),
            stopRecording: KeyboardShortcut(key: .r, modifiers: [.command]), // Duplicate
            pauseResume: KeyboardShortcut(key: .r, modifiers: [.command]) // Duplicate
        )
        settingsManager.saveKeyboardShortcuts(duplicateShortcuts)
        
        // When
        let errors = settingsManager.validateSettings()
        XCTAssertFalse(errors.isEmpty, "Should have validation errors")
        
        settingsManager.fixValidationErrors(errors)
        
        // Then
        let errorsAfterFix = settingsManager.validateSettings()
        XCTAssertTrue(errorsAfterFix.isEmpty, "All errors should be fixed")
        
        // Verify settings are now valid
        let fixedConfig = settingsManager.loadConfiguration()
        XCTAssertGreaterThan(fixedConfig.videoSettings.frameRate, 0)
        XCTAssertLessThanOrEqual(fixedConfig.videoSettings.frameRate, 120)
        XCTAssertGreaterThan(fixedConfig.videoSettings.resolution.width, 0)
        XCTAssertGreaterThan(fixedConfig.videoSettings.resolution.height, 0)
        
        let fixedShortcuts = settingsManager.loadKeyboardShortcuts()
        let shortcutStrings = [
            fixedShortcuts.startRecording.displayString,
            fixedShortcuts.stopRecording.displayString,
            fixedShortcuts.pauseResume.displayString
        ]
        let uniqueShortcuts = Set(shortcutStrings)
        XCTAssertEqual(shortcutStrings.count, uniqueShortcuts.count, "Shortcuts should be unique")
    }
    
    // MARK: - Import/Export Tests
    
    func testExportSettings() throws {
        // Given
        let testConfig = createTestConfiguration()
        let testShortcuts = KeyboardShortcuts(
            startRecording: KeyboardShortcut(key: .f1, modifiers: [.command]),
            stopRecording: KeyboardShortcut(key: .f2, modifiers: [.command]),
            pauseResume: KeyboardShortcut(key: .f3, modifiers: [.command])
        )
        
        settingsManager.saveConfiguration(testConfig)
        settingsManager.saveKeyboardShortcuts(testShortcuts)
        
        // When
        let exportURL = try settingsManager.exportSettings()
        
        // Then
        XCTAssertTrue(FileManager.default.fileExists(atPath: exportURL.path))
        
        // Verify the exported data is valid JSON
        let data = try Data(contentsOf: exportURL)
        let exportedSettings = try JSONDecoder().decode(ExportableSettings.self, from: data)
        
        XCTAssertEqual(exportedSettings.defaultConfiguration.videoSettings.quality, testConfig.videoSettings.quality)
        XCTAssertEqual(exportedSettings.keyboardShortcuts.startRecording, testShortcuts.startRecording)
        
        // Clean up
        try FileManager.default.removeItem(at: exportURL)
    }
    
    func testImportSettings() throws {
        // Given - Create a test settings file
        let testConfig = createTestConfiguration()
        let testShortcuts = KeyboardShortcuts(
            startRecording: KeyboardShortcut(key: .f1, modifiers: [.command]),
            stopRecording: KeyboardShortcut(key: .f2, modifiers: [.command]),
            pauseResume: KeyboardShortcut(key: .f3, modifiers: [.command])
        )
        
        let exportableSettings = ExportableSettings(
            version: 1,
            defaultConfiguration: testConfig,
            keyboardShortcuts: testShortcuts,
            exportDate: Date()
        )
        
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(exportableSettings)
        
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("test_settings.json")
        try data.write(to: tempURL)
        
        // When
        try settingsManager.importSettings(from: tempURL)
        
        // Then
        let importedConfig = settingsManager.loadConfiguration()
        let importedShortcuts = settingsManager.loadKeyboardShortcuts()
        
        XCTAssertEqual(importedConfig.videoSettings.quality, testConfig.videoSettings.quality)
        XCTAssertEqual(importedShortcuts.startRecording, testShortcuts.startRecording)
        
        // Clean up
        try FileManager.default.removeItem(at: tempURL)
    }
    
    func testImportIncompatibleVersion() throws {
        // Given - Settings with future version
        let futureSettings = ExportableSettings(
            version: 999, // Future version
            defaultConfiguration: createTestConfiguration(),
            keyboardShortcuts: KeyboardShortcuts(),
            exportDate: Date()
        )
        
        let data = try JSONEncoder().encode(futureSettings)
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("future_settings.json")
        try data.write(to: tempURL)
        
        // When/Then
        XCTAssertThrowsError(try settingsManager.importSettings(from: tempURL)) { error in
            XCTAssertTrue(error is SettingsError)
            if case .incompatibleVersion(let imported, let current) = error as? SettingsError {
                XCTAssertEqual(imported, 999)
                XCTAssertEqual(current, 1)
            } else {
                XCTFail("Expected incompatibleVersion error")
            }
        }
        
        // Clean up
        try FileManager.default.removeItem(at: tempURL)
    }
    
    func testResetToDefaults() {
        // Given - Modified settings
        let customConfig = createTestConfiguration()
        let customShortcuts = KeyboardShortcuts(
            startRecording: KeyboardShortcut(key: .f1, modifiers: [.command]),
            stopRecording: KeyboardShortcut(key: .f2, modifiers: [.command]),
            pauseResume: KeyboardShortcut(key: .f3, modifiers: [.command])
        )
        
        settingsManager.saveConfiguration(customConfig)
        settingsManager.saveKeyboardShortcuts(customShortcuts)
        settingsManager.addRecentSession(createTestSession())
        
        // When
        settingsManager.resetToDefaults()
        
        // Then
        let resetConfig = settingsManager.loadConfiguration()
        let resetShortcuts = settingsManager.loadKeyboardShortcuts()
        
        // Should be back to defaults
        XCTAssertEqual(resetConfig.captureType, .fullScreen)
        XCTAssertEqual(resetConfig.videoSettings.quality, .high)
        XCTAssertEqual(resetShortcuts.startRecording.key, .r)
        XCTAssertTrue(settingsManager.recentSessions.isEmpty)
    }
    
    // MARK: - Helper Methods
    
    private func createTestConfiguration() -> RecordingConfiguration {
        return RecordingConfiguration(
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
                outputURL: URL(fileURLWithPath: "/tmp/test_recording.mov")
            )
        )
    }
    
    private func createTestSession() -> RecordingSession {
        return RecordingSession(
            id: UUID(),
            startTime: Date(),
            configuration: createTestConfiguration()
        )
    }
}