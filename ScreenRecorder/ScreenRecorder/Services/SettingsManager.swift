import Foundation
import Combine
import SwiftUI
import AppKit
import UniformTypeIdentifiers

@MainActor
class SettingsManager: ObservableObject, SettingsManagerProtocol {
    
    // MARK: - Published Properties
    @Published var defaultConfiguration: RecordingConfiguration
    @Published var recentSessions: [RecordingSession] = []
    @Published var keyboardShortcuts: KeyboardShortcuts
    
    // MARK: - Private Properties
    private let userDefaults = UserDefaults.standard
    private let maxRecentSessions = 10
    
    // MARK: - UserDefaults Keys
    private enum Keys {
        static let defaultConfiguration = "defaultRecordingConfiguration"
        static let recentSessions = "recentRecordingSessions"
        static let keyboardShortcuts = "keyboardShortcuts"
        static let outputDirectory = "outputDirectory"
        static let videoQuality = "videoQuality"
        static let videoFormat = "videoFormat"
        static let includeSystemAudio = "includeSystemAudio"
        static let includeMicrophone = "includeMicrophone"
        static let settingsVersion = "settingsVersion"
        static let firstLaunch = "firstLaunch"
    }
    
    // MARK: - Constants
    private let currentSettingsVersion = 1
    private let settingsFileName = "ScreenRecorderSettings.json"
    
    // MARK: - Initialization
    init() {
        self.defaultConfiguration = Self.createDefaultConfiguration()
        self.keyboardShortcuts = KeyboardShortcuts()
        
        performMigrationIfNeeded()
        loadAllSettings()
        validateSettings()
    }
    
    // MARK: - Public Methods
    
    func saveConfiguration(_ configuration: RecordingConfiguration) {
        defaultConfiguration = configuration
        
        // Save individual components for easier access
        if let data = try? JSONEncoder().encode(configuration) {
            userDefaults.set(data, forKey: Keys.defaultConfiguration)
        }
        
        // Save commonly accessed settings separately
        userDefaults.set(configuration.audioSettings.includeSystemAudio, forKey: Keys.includeSystemAudio)
        userDefaults.set(configuration.audioSettings.includeMicrophone, forKey: Keys.includeMicrophone)
        userDefaults.set(configuration.videoSettings.quality.rawValue, forKey: Keys.videoQuality)
        userDefaults.set(configuration.outputSettings.format.rawValue, forKey: Keys.videoFormat)
        userDefaults.set(configuration.outputSettings.outputURL.path, forKey: Keys.outputDirectory)
    }
    
    func loadConfiguration() -> RecordingConfiguration {
        if let data = userDefaults.data(forKey: Keys.defaultConfiguration),
           let configuration = try? JSONDecoder().decode(RecordingConfiguration.self, from: data) {
            return configuration
        }
        
        return Self.createDefaultConfiguration()
    }
    
    func addRecentSession(_ session: RecordingSession) {
        // Add to the beginning of the array
        recentSessions.insert(session, at: 0)
        
        // Keep only the most recent sessions
        if recentSessions.count > maxRecentSessions {
            recentSessions = Array(recentSessions.prefix(maxRecentSessions))
        }
        
        // Save to UserDefaults
        if let data = try? JSONEncoder().encode(recentSessions) {
            userDefaults.set(data, forKey: Keys.recentSessions)
        }
    }
    
    func clearRecentSessions() {
        recentSessions.removeAll()
        userDefaults.removeObject(forKey: Keys.recentSessions)
    }
    
    func saveKeyboardShortcuts(_ shortcuts: KeyboardShortcuts) {
        keyboardShortcuts = shortcuts
        
        if let data = try? JSONEncoder().encode(shortcuts) {
            userDefaults.set(data, forKey: Keys.keyboardShortcuts)
        }
    }
    
    func loadKeyboardShortcuts() -> KeyboardShortcuts {
        if let data = userDefaults.data(forKey: Keys.keyboardShortcuts),
           let shortcuts = try? JSONDecoder().decode(KeyboardShortcuts.self, from: data) {
            return shortcuts
        }
        
        return KeyboardShortcuts()
    }
    
    // MARK: - Convenience Methods
    
    func getOutputDirectory() -> URL {
        if let path = userDefaults.string(forKey: Keys.outputDirectory) {
            return URL(fileURLWithPath: path)
        }
        
        // Default to Desktop/ScreenRecordings
        let desktop = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first!
        let recordingsFolder = desktop.appendingPathComponent("ScreenRecordings")
        
        // Create directory if it doesn't exist
        try? FileManager.default.createDirectory(at: recordingsFolder, withIntermediateDirectories: true)
        
        return recordingsFolder
    }
    
    func setOutputDirectory(_ url: URL) {
        userDefaults.set(url.path, forKey: Keys.outputDirectory)
        
        // Update default configuration
        let newOutputSettings = OutputSettings(
            format: defaultConfiguration.outputSettings.format,
            outputURL: url
        )
        
        let newConfiguration = RecordingConfiguration(
            captureType: defaultConfiguration.captureType,
            audioSettings: defaultConfiguration.audioSettings,
            videoSettings: defaultConfiguration.videoSettings,
            outputSettings: newOutputSettings
        )
        
        saveConfiguration(newConfiguration)
    }
    
    func getVideoQuality() -> VideoQuality {
        if let rawValue = userDefaults.string(forKey: Keys.videoQuality),
           let quality = VideoQuality(rawValue: rawValue) {
            return quality
        }
        return .high
    }
    
    func setVideoQuality(_ quality: VideoQuality) {
        userDefaults.set(quality.rawValue, forKey: Keys.videoQuality)
        
        let newVideoSettings = VideoSettings(
            resolution: defaultConfiguration.videoSettings.resolution,
            frameRate: defaultConfiguration.videoSettings.frameRate,
            quality: quality
        )
        
        let newConfiguration = RecordingConfiguration(
            captureType: defaultConfiguration.captureType,
            audioSettings: defaultConfiguration.audioSettings,
            videoSettings: newVideoSettings,
            outputSettings: defaultConfiguration.outputSettings
        )
        
        saveConfiguration(newConfiguration)
    }
    
    func getVideoFormat() -> VideoFormat {
        if let rawValue = userDefaults.string(forKey: Keys.videoFormat),
           let format = VideoFormat(rawValue: rawValue) {
            return format
        }
        return .mp4
    }
    
    func setVideoFormat(_ format: VideoFormat) {
        userDefaults.set(format.rawValue, forKey: Keys.videoFormat)
        
        let newOutputSettings = OutputSettings(
            format: format,
            outputURL: defaultConfiguration.outputSettings.outputURL
        )
        
        let newConfiguration = RecordingConfiguration(
            captureType: defaultConfiguration.captureType,
            audioSettings: defaultConfiguration.audioSettings,
            videoSettings: defaultConfiguration.videoSettings,
            outputSettings: newOutputSettings
        )
        
        saveConfiguration(newConfiguration)
    }
    
    // MARK: - Settings Validation and Migration
    
    func validateSettings() -> [SettingsValidationError] {
        var errors: [SettingsValidationError] = []
        
        // Validate output directory
        let outputURL = defaultConfiguration.outputSettings.outputURL.deletingLastPathComponent()
        if !FileManager.default.fileExists(atPath: outputURL.path) {
            errors.append(.invalidOutputDirectory(outputURL))
        }
        
        // Validate video settings
        let videoSettings = defaultConfiguration.videoSettings
        if videoSettings.frameRate <= 0 || videoSettings.frameRate > 120 {
            errors.append(.invalidFrameRate(videoSettings.frameRate))
        }
        
        if videoSettings.resolution.width <= 0 || videoSettings.resolution.height <= 0 {
            errors.append(.invalidResolution(videoSettings.resolution))
        }
        
        // Validate keyboard shortcuts for conflicts
        let shortcuts = [keyboardShortcuts.startRecording, keyboardShortcuts.stopRecording, keyboardShortcuts.pauseResume]
        let uniqueShortcuts = Set(shortcuts.map { $0.displayString })
        if uniqueShortcuts.count != shortcuts.count {
            errors.append(.duplicateKeyboardShortcuts)
        }
        
        return errors
    }
    
    func fixValidationErrors(_ errors: [SettingsValidationError]) {
        for error in errors {
            switch error {
            case .invalidOutputDirectory:
                // Reset to default output directory
                let defaultURL = Self.createDefaultOutputDirectory()
                setOutputDirectory(defaultURL)
                
            case .invalidFrameRate:
                // Reset to default frame rate
                let newVideoSettings = VideoSettings(
                    resolution: defaultConfiguration.videoSettings.resolution,
                    frameRate: 30,
                    quality: defaultConfiguration.videoSettings.quality
                )
                updateVideoSettings(newVideoSettings)
                
            case .invalidResolution:
                // Reset to default resolution
                let newVideoSettings = VideoSettings(
                    resolution: CGSize(width: 1920, height: 1080),
                    frameRate: defaultConfiguration.videoSettings.frameRate,
                    quality: defaultConfiguration.videoSettings.quality
                )
                updateVideoSettings(newVideoSettings)
                
            case .duplicateKeyboardShortcuts:
                // Reset to default shortcuts
                keyboardShortcuts = KeyboardShortcuts()
                saveKeyboardShortcuts(keyboardShortcuts)
            }
        }
    }
    
    private func performMigrationIfNeeded() {
        let currentVersion = userDefaults.integer(forKey: Keys.settingsVersion)
        
        if currentVersion == 0 {
            // First launch or pre-versioning
            migrateFromVersion0()
        }
        
        // Update to current version
        userDefaults.set(currentSettingsVersion, forKey: Keys.settingsVersion)
    }
    
    private func migrateFromVersion0() {
        // Migration from version 0 (initial version or pre-versioning)
        
        // Ensure output directory exists
        let outputURL = getOutputDirectory()
        if !FileManager.default.fileExists(atPath: outputURL.path) {
            try? FileManager.default.createDirectory(at: outputURL, withIntermediateDirectories: true)
        }
        
        // Set first launch flag if not set
        if !userDefaults.bool(forKey: Keys.firstLaunch) {
            userDefaults.set(true, forKey: Keys.firstLaunch)
        }
    }
    
    // MARK: - Import/Export Settings
    
    func exportSettings() throws -> URL {
        let settings = ExportableSettings(
            version: currentSettingsVersion,
            defaultConfiguration: defaultConfiguration,
            keyboardShortcuts: keyboardShortcuts,
            exportDate: Date()
        )
        
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = .prettyPrinted
        
        let data = try encoder.encode(settings)
        
        // Save to temporary location
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(settingsFileName)
        
        try data.write(to: tempURL)
        return tempURL
    }
    
    func importSettings(from url: URL) throws {
        let data = try Data(contentsOf: url)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        
        let importedSettings = try decoder.decode(ExportableSettings.self, from: data)
        
        // Validate imported settings
        if importedSettings.version > currentSettingsVersion {
            throw SettingsError.incompatibleVersion(importedSettings.version, currentSettingsVersion)
        }
        
        // Apply imported settings
        saveConfiguration(importedSettings.defaultConfiguration)
        saveKeyboardShortcuts(importedSettings.keyboardShortcuts)
        
        // Validate after import
        let validationErrors = validateSettings()
        if !validationErrors.isEmpty {
            fixValidationErrors(validationErrors)
        }
    }
    
    func resetToDefaults() {
        // Clear all settings
        let keysToRemove = [
            Keys.defaultConfiguration,
            Keys.recentSessions,
            Keys.keyboardShortcuts,
            Keys.outputDirectory,
            Keys.videoQuality,
            Keys.videoFormat,
            Keys.includeSystemAudio,
            Keys.includeMicrophone
        ]
        
        for key in keysToRemove {
            userDefaults.removeObject(forKey: key)
        }
        
        // Reset to defaults
        defaultConfiguration = Self.createDefaultConfiguration()
        keyboardShortcuts = KeyboardShortcuts()
        recentSessions = []
        
        // Save defaults
        saveConfiguration(defaultConfiguration)
        saveKeyboardShortcuts(keyboardShortcuts)
    }
    
    // MARK: - File Browser Integration
    
    func selectOutputLocation() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = getOutputDirectory()
        panel.prompt = "Select Output Folder"
        panel.message = "Choose where to save your screen recordings"
        
        if panel.runModal() == .OK, let selectedURL = panel.url {
            setOutputDirectory(selectedURL)
        }
    }
    
    func selectSettingsImportFile() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.json]
        panel.prompt = "Import Settings"
        panel.message = "Select a settings file to import"
        
        if panel.runModal() == .OK, let selectedURL = panel.url {
            do {
                try importSettings(from: selectedURL)
            } catch {
                // Handle error - could show alert to user
                print("Failed to import settings: \(error)")
            }
        }
    }
    
    func selectSettingsExportLocation() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = settingsFileName
        panel.prompt = "Export Settings"
        panel.message = "Choose where to save your settings backup"
        
        if panel.runModal() == .OK, let selectedURL = panel.url {
            do {
                let tempURL = try exportSettings()
                try FileManager.default.copyItem(at: tempURL, to: selectedURL)
                try FileManager.default.removeItem(at: tempURL)
            } catch {
                // Handle error - could show alert to user
                print("Failed to export settings: \(error)")
            }
        }
    }
    
    // MARK: - Additional Methods for Integration
    
    func saveCurrentState() {
        // Save all current settings to UserDefaults
        saveConfiguration(defaultConfiguration)
        saveKeyboardShortcuts(keyboardShortcuts)
        
        // Save recent sessions
        if let data = try? JSONEncoder().encode(recentSessions) {
            userDefaults.set(data, forKey: Keys.recentSessions)
        }
        
        // Synchronize UserDefaults
        userDefaults.synchronize()
    }
    
    func loadSettings() {
        // Load all settings from UserDefaults
        defaultConfiguration = loadConfiguration()
        recentSessions = loadRecentSessions()
        keyboardShortcuts = loadKeyboardShortcuts()
    }
    
    // MARK: - Private Helper Methods
    
    private func updateVideoSettings(_ videoSettings: VideoSettings) {
        let newConfiguration = RecordingConfiguration(
            captureType: defaultConfiguration.captureType,
            audioSettings: defaultConfiguration.audioSettings,
            videoSettings: videoSettings,
            outputSettings: defaultConfiguration.outputSettings
        )
        saveConfiguration(newConfiguration)
    }
    
    private static func createDefaultOutputDirectory() -> URL {
        let desktop = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first!
        let recordingsFolder = desktop.appendingPathComponent("ScreenRecordings")
        
        // Create directory if it doesn't exist
        try? FileManager.default.createDirectory(at: recordingsFolder, withIntermediateDirectories: true)
        
        return recordingsFolder
    }
    
    // MARK: - Private Methods
    
    private func loadAllSettings() {
        defaultConfiguration = loadConfiguration()
        recentSessions = loadRecentSessions()
        keyboardShortcuts = loadKeyboardShortcuts()
    }
    
    private func loadRecentSessions() -> [RecordingSession] {
        if let data = userDefaults.data(forKey: Keys.recentSessions),
           let sessions = try? JSONDecoder().decode([RecordingSession].self, from: data) {
            return sessions
        }
        return []
    }
    
    private static func createDefaultConfiguration() -> RecordingConfiguration {
        let outputDirectory = createDefaultOutputDirectory()
        let timestamp = DateFormatter.fileNameFormatter.string(from: Date())
        let fileName = "ScreenRecording_\(timestamp).mp4"
        let outputURL = outputDirectory.appendingPathComponent(fileName)
        
        return RecordingConfiguration(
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
                frameRate: 30,
                quality: .high
            ),
            outputSettings: OutputSettings(
                format: .mp4,
                outputURL: outputURL
            )
        )
    }
}

// MARK: - Supporting Types

struct ExportableSettings: Codable {
    let version: Int
    let defaultConfiguration: RecordingConfiguration
    let keyboardShortcuts: KeyboardShortcuts
    let exportDate: Date
}

enum SettingsValidationError: LocalizedError {
    case invalidOutputDirectory(URL)
    case invalidFrameRate(Int)
    case invalidResolution(CGSize)
    case duplicateKeyboardShortcuts
    
    var errorDescription: String? {
        switch self {
        case .invalidOutputDirectory(let url):
            return "Invalid output directory: \(url.path)"
        case .invalidFrameRate(let rate):
            return "Invalid frame rate: \(rate). Must be between 1 and 120."
        case .invalidResolution(let size):
            return "Invalid resolution: \(Int(size.width))x\(Int(size.height))"
        case .duplicateKeyboardShortcuts:
            return "Duplicate keyboard shortcuts detected"
        }
    }
}

enum SettingsError: LocalizedError {
    case incompatibleVersion(Int, Int)
    case corruptedData
    case fileNotFound
    
    var errorDescription: String? {
        switch self {
        case .incompatibleVersion(let imported, let current):
            return "Settings file version \(imported) is not compatible with current version \(current)"
        case .corruptedData:
            return "Settings file is corrupted or invalid"
        case .fileNotFound:
            return "Settings file not found"
        }
    }
}

// MARK: - DateFormatter Extension
private extension DateFormatter {
    static let fileNameFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        return formatter
    }()
}