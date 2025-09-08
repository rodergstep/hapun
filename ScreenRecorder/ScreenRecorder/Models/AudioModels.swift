import Foundation
import AVFoundation

// MARK: - Audio Manager Protocol
protocol AudioManagerProtocol: AnyObject {
    func configureAudioSources(systemAudio: Bool, microphone: Bool) throws
    func getAvailableAudioDevices() -> [AudioDevice]
    func setMicrophoneDevice(_ device: AudioDevice) throws
    var audioLevels: AudioLevels { get }
}

// MARK: - Audio Device
struct AudioDevice: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let isDefault: Bool
}

// MARK: - Audio Levels
struct AudioLevels: Sendable {
    var systemAudioLevel: Float = 0.0
    var microphoneLevel: Float = 0.0
    var browserAudioLevel: Float = 0.0
}

// MARK: - Browser App
struct BrowserApp: Identifiable, Equatable, Sendable {
    let id = UUID()
    let name: String
    let bundleIdentifier: String
    let processIdentifier: pid_t
    let type: BrowserType
    let isActive: Bool
}

// MARK: - Browser Type
enum BrowserType: Sendable {
    case chrome
    case safari
    case firefox
    case edge
    case unknown
    
    static func from(bundleIdentifier: String) -> BrowserType {
        let lowercased = bundleIdentifier.lowercased()
        
        if lowercased.contains("chrome") {
            return .chrome
        } else if lowercased.contains("safari") {
            return .safari
        } else if lowercased.contains("firefox") {
            return .firefox
        } else if lowercased.contains("edge") {
            return .edge
        } else {
            return .unknown
        }
    }
    
    var displayName: String {
        switch self {
        case .chrome: return "Google Chrome"
        case .safari: return "Safari"
        case .firefox: return "Firefox"
        case .edge: return "Microsoft Edge"
        case .unknown: return "Unknown Browser"
        }
    }
}

// MARK: - Browser Process
struct BrowserProcess: Sendable {
    let pid: pid_t
    let name: String
    let bundleIdentifier: String
}

// MARK: - Audio Manager Error
enum AudioManagerError: LocalizedError {
    case engineNotInitialized
    case deviceNotFound
    case configurationFailed
    case permissionDenied
    
    var errorDescription: String? {
        switch self {
        case .engineNotInitialized:
            return "Audio engine not initialized"
        case .deviceNotFound:
            return "Audio device not found"
        case .configurationFailed:
            return "Failed to configure audio"
        case .permissionDenied:
            return "Audio permission denied"
        }
    }
}

// MARK: - Browser Audio Error
enum BrowserAudioError: LocalizedError {
    case engineNotInitialized
    case invalidAudioFormat
    case captureSetupFailed
    case browserNotFound
    case permissionDenied
    
    var errorDescription: String? {
        switch self {
        case .engineNotInitialized:
            return "Audio engine not initialized"
        case .invalidAudioFormat:
            return "Invalid audio format"
        case .captureSetupFailed:
            return "Failed to setup browser audio capture"
        case .browserNotFound:
            return "Browser application not found"
        case .permissionDenied:
            return "Audio capture permission denied"
        }
    }
}