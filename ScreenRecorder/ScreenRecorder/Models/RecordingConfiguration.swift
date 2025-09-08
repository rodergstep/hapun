import Foundation
import CoreGraphics
import AVFoundation

// MARK: - Recording Configuration
struct RecordingConfiguration: Codable {
    let captureType: CaptureType
    let audioSettings: AudioSettings
    let videoSettings: VideoSettings
    let outputSettings: OutputSettings
    
    init(
        captureType: CaptureType = .fullScreen,
        audioSettings: AudioSettings = AudioSettings(),
        videoSettings: VideoSettings = VideoSettings(),
        outputSettings: OutputSettings = OutputSettings()
    ) {
        self.captureType = captureType
        self.audioSettings = audioSettings
        self.videoSettings = videoSettings
        self.outputSettings = outputSettings
    }
}

// MARK: - Capture Type
enum CaptureType: Codable, Equatable {
    case fullScreen
    case window(CGWindowID)
    case area(CGRect)
    
    var description: String {
        switch self {
        case .fullScreen:
            return "Full Screen"
        case .window:
            return "Window"
        case .area:
            return "Custom Area"
        }
    }
}

// MARK: - Audio Settings
struct AudioSettings: Codable {
    let includeSystemAudio: Bool
    let includeMicrophone: Bool
    let microphoneDevice: AudioDevice?
    let systemAudioVolume: Float
    let microphoneVolume: Float
    
    init(
        includeSystemAudio: Bool = true,
        includeMicrophone: Bool = false,
        microphoneDevice: AudioDevice? = nil,
        systemAudioVolume: Float = 1.0,
        microphoneVolume: Float = 1.0
    ) {
        self.includeSystemAudio = includeSystemAudio
        self.includeMicrophone = includeMicrophone
        self.microphoneDevice = microphoneDevice
        self.systemAudioVolume = max(0.0, min(1.0, systemAudioVolume))
        self.microphoneVolume = max(0.0, min(1.0, microphoneVolume))
    }
}

// MARK: - Audio Device
struct AudioDevice: Identifiable, Equatable, Codable {
    let id: String
    let name: String
    let isDefault: Bool
    
    init(id: String, name: String, isDefault: Bool = false) {
        self.id = id
        self.name = name
        self.isDefault = isDefault
    }
}

// MARK: - Audio Levels
struct AudioLevels {
    let systemAudioLevel: Float
    let microphoneLevel: Float
    let timestamp: Date
    
    init(systemAudioLevel: Float = 0.0, microphoneLevel: Float = 0.0) {
        self.systemAudioLevel = max(0.0, min(1.0, systemAudioLevel))
        self.microphoneLevel = max(0.0, min(1.0, microphoneLevel))
        self.timestamp = Date()
    }
}

// MARK: - Video Settings
struct VideoSettings: Codable {
    let resolution: CGSize
    let frameRate: Int
    let quality: VideoQuality
    
    init(
        resolution: CGSize = CGSize(width: 1920, height: 1080),
        frameRate: Int = 30,
        quality: VideoQuality = .high
    ) {
        self.resolution = resolution
        self.frameRate = max(1, min(60, frameRate))
        self.quality = quality
    }
}

// MARK: - Video Quality
enum VideoQuality: String, CaseIterable, Codable {
    case high = "High Quality"
    case medium = "Medium Quality"
    case compressed = "Compressed"
    
    var displayName: String {
        return self.rawValue
    }
    
    var bitRate: Int {
        switch self {
        case .high:
            return 8_000_000 // 8 Mbps
        case .medium:
            return 4_000_000 // 4 Mbps
        case .compressed:
            return 2_000_000 // 2 Mbps
        }
    }
    
    var compressionProperties: [String: Any] {
        switch self {
        case .high:
            return [
                AVVideoAverageBitRateKey: bitRate,
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel
            ]
        case .medium:
            return [
                AVVideoAverageBitRateKey: bitRate,
                AVVideoProfileLevelKey: AVVideoProfileLevelH264MainAutoLevel
            ]
        case .compressed:
            return [
                AVVideoAverageBitRateKey: bitRate,
                AVVideoProfileLevelKey: AVVideoProfileLevelH264BaselineAutoLevel
            ]
        }
    }
}

// MARK: - Output Settings
struct OutputSettings: Codable {
    let format: VideoFormat
    let outputURL: URL
    
    init(format: VideoFormat = .mp4, outputURL: URL? = nil) {
        self.format = format
        self.outputURL = outputURL ?? Self.defaultOutputURL(for: format)
    }
    
    private static func defaultOutputURL(for format: VideoFormat) -> URL {
        let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let timestamp = DateFormatter.fileNameFormatter.string(from: Date())
        let fileName = "ScreenRecording_\(timestamp).\(format.fileExtension)"
        return documentsPath.appendingPathComponent(fileName)
    }
}

// MARK: - Video Format
enum VideoFormat: String, CaseIterable, Codable {
    case mp4 = "MP4"
    case mov = "MOV"
    case m4v = "M4V"
    
    var displayName: String {
        return self.rawValue
    }
    
    var fileExtension: String {
        switch self {
        case .mp4:
            return "mp4"
        case .mov:
            return "mov"
        case .m4v:
            return "m4v"
        }
    }
    
    var avFileType: AVFileType {
        switch self {
        case .mp4:
            return .mp4
        case .mov:
            return .mov
        case .m4v:
            return .m4v
        }
    }
    
    var utType: String {
        switch self {
        case .mp4:
            return "public.mpeg-4"
        case .mov:
            return "com.apple.quicktime-movie"
        case .m4v:
            return "com.apple.m4v-video"
        }
    }
}

// MARK: - Date Formatter Extension
private extension DateFormatter {
    static let fileNameFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        return formatter
    }()
}