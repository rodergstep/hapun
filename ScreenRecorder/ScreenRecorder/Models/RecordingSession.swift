import Foundation
import CoreGraphics

// MARK: - Recording Session
struct RecordingSession: Identifiable, Codable {
    let id: UUID
    let startTime: Date
    let configuration: RecordingConfiguration
    var endTime: Date?
    var outputURL: URL?
    var fileSize: Int64?
    var duration: TimeInterval {
        guard let endTime = endTime else {
            return Date().timeIntervalSince(startTime)
        }
        return endTime.timeIntervalSince(startTime)
    }
    
    var isCompleted: Bool {
        return endTime != nil && outputURL != nil
    }
    
    var formattedDuration: String {
        let totalSeconds = Int(duration)
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let seconds = totalSeconds % 60
        
        if hours > 0 {
            return String(format: "%02d:%02d:%02d", hours, minutes, seconds)
        } else {
            return String(format: "%02d:%02d", minutes, seconds)
        }
    }
    
    var formattedFileSize: String {
        guard let fileSize = fileSize else { return "Unknown" }
        return ByteCountFormatter.string(fromByteCount: fileSize, countStyle: .file)
    }
    
    init(configuration: RecordingConfiguration) {
        self.id = UUID()
        self.startTime = Date()
        self.configuration = configuration
        self.endTime = nil
        self.outputURL = nil
        self.fileSize = nil
    }
    
    mutating func complete(outputURL: URL) {
        self.endTime = Date()
        self.outputURL = outputURL
        
        // Calculate file size
        do {
            let attributes = try FileManager.default.attributesOfItem(atPath: outputURL.path)
            self.fileSize = attributes[.size] as? Int64
        } catch {
            print("Failed to get file size: \(error)")
        }
    }
}

// MARK: - Recording Session Codable Implementation
extension RecordingSession {
    enum CodingKeys: String, CodingKey {
        case id, startTime, endTime, outputURL, fileSize
        case captureType, audioSettings, videoSettings, outputSettings
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        
        id = try container.decode(UUID.self, forKey: .id)
        startTime = try container.decode(Date.self, forKey: .startTime)
        endTime = try container.decodeIfPresent(Date.self, forKey: .endTime)
        outputURL = try container.decodeIfPresent(URL.self, forKey: .outputURL)
        fileSize = try container.decodeIfPresent(Int64.self, forKey: .fileSize)
        
        // Decode configuration components
        let captureType = try container.decode(CaptureTypeWrapper.self, forKey: .captureType).captureType
        let audioSettings = try container.decode(AudioSettingsWrapper.self, forKey: .audioSettings).audioSettings
        let videoSettings = try container.decode(VideoSettingsWrapper.self, forKey: .videoSettings).videoSettings
        let outputSettings = try container.decode(OutputSettingsWrapper.self, forKey: .outputSettings).outputSettings
        
        configuration = RecordingConfiguration(
            captureType: captureType,
            audioSettings: audioSettings,
            videoSettings: videoSettings,
            outputSettings: outputSettings
        )
    }
    
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        
        try container.encode(id, forKey: .id)
        try container.encode(startTime, forKey: .startTime)
        try container.encodeIfPresent(endTime, forKey: .endTime)
        try container.encodeIfPresent(outputURL, forKey: .outputURL)
        try container.encodeIfPresent(fileSize, forKey: .fileSize)
        
        // Encode configuration components
        try container.encode(CaptureTypeWrapper(captureType: configuration.captureType), forKey: .captureType)
        try container.encode(AudioSettingsWrapper(audioSettings: configuration.audioSettings), forKey: .audioSettings)
        try container.encode(VideoSettingsWrapper(videoSettings: configuration.videoSettings), forKey: .videoSettings)
        try container.encode(OutputSettingsWrapper(outputSettings: configuration.outputSettings), forKey: .outputSettings)
    }
}

// MARK: - Codable Wrappers for Configuration Components
private struct CaptureTypeWrapper: Codable {
    let captureType: CaptureType
    
    enum CodingKeys: String, CodingKey {
        case type, windowID, area
    }
    
    init(captureType: CaptureType) {
        self.captureType = captureType
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let type = try container.decode(String.self, forKey: .type)
        
        switch type {
        case "fullScreen":
            captureType = .fullScreen
        case "window":
            let windowID = try container.decode(CGWindowID.self, forKey: .windowID)
            captureType = .window(windowID)
        case "area":
            let area = try container.decode(CGRectWrapper.self, forKey: .area)
            captureType = .area(area.rect)
        default:
            captureType = .fullScreen
        }
    }
    
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        
        switch captureType {
        case .fullScreen:
            try container.encode("fullScreen", forKey: .type)
        case .window(let windowID):
            try container.encode("window", forKey: .type)
            try container.encode(windowID, forKey: .windowID)
        case .area(let rect):
            try container.encode("area", forKey: .type)
            try container.encode(CGRectWrapper(rect: rect), forKey: .area)
        }
    }
}

private struct CGRectWrapper: Codable {
    let rect: CGRect
    
    init(rect: CGRect) {
        self.rect = rect
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let values = try container.decode([CGFloat].self)
        guard values.count == 4 else {
            throw DecodingError.dataCorrupted(DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "Invalid CGRect data"))
        }
        rect = CGRect(x: values[0], y: values[1], width: values[2], height: values[3])
    }
    
    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode([rect.origin.x, rect.origin.y, rect.size.width, rect.size.height])
    }
}

private struct AudioSettingsWrapper: Codable {
    let audioSettings: AudioSettings
    
    enum CodingKeys: String, CodingKey {
        case includeSystemAudio, includeMicrophone, microphoneDeviceID, microphoneDeviceName
        case systemAudioVolume, microphoneVolume
    }
    
    init(audioSettings: AudioSettings) {
        self.audioSettings = audioSettings
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        
        let includeSystemAudio = try container.decode(Bool.self, forKey: .includeSystemAudio)
        let includeMicrophone = try container.decode(Bool.self, forKey: .includeMicrophone)
        let systemAudioVolume = try container.decode(Float.self, forKey: .systemAudioVolume)
        let microphoneVolume = try container.decode(Float.self, forKey: .microphoneVolume)
        
        var microphoneDevice: AudioDevice?
        if let deviceID = try container.decodeIfPresent(String.self, forKey: .microphoneDeviceID),
           let deviceName = try container.decodeIfPresent(String.self, forKey: .microphoneDeviceName) {
            microphoneDevice = AudioDevice(id: deviceID, name: deviceName)
        }
        
        audioSettings = AudioSettings(
            includeSystemAudio: includeSystemAudio,
            includeMicrophone: includeMicrophone,
            microphoneDevice: microphoneDevice,
            systemAudioVolume: systemAudioVolume,
            microphoneVolume: microphoneVolume
        )
    }
    
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        
        try container.encode(audioSettings.includeSystemAudio, forKey: .includeSystemAudio)
        try container.encode(audioSettings.includeMicrophone, forKey: .includeMicrophone)
        try container.encode(audioSettings.systemAudioVolume, forKey: .systemAudioVolume)
        try container.encode(audioSettings.microphoneVolume, forKey: .microphoneVolume)
        
        if let device = audioSettings.microphoneDevice {
            try container.encode(device.id, forKey: .microphoneDeviceID)
            try container.encode(device.name, forKey: .microphoneDeviceName)
        }
    }
}

private struct VideoSettingsWrapper: Codable {
    let videoSettings: VideoSettings
    
    enum CodingKeys: String, CodingKey {
        case width, height, frameRate, quality
    }
    
    init(videoSettings: VideoSettings) {
        self.videoSettings = videoSettings
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        
        let width = try container.decode(CGFloat.self, forKey: .width)
        let height = try container.decode(CGFloat.self, forKey: .height)
        let frameRate = try container.decode(Int.self, forKey: .frameRate)
        let qualityRawValue = try container.decode(String.self, forKey: .quality)
        let quality = VideoQuality(rawValue: qualityRawValue) ?? .high
        
        videoSettings = VideoSettings(
            resolution: CGSize(width: width, height: height),
            frameRate: frameRate,
            quality: quality
        )
    }
    
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        
        try container.encode(videoSettings.resolution.width, forKey: .width)
        try container.encode(videoSettings.resolution.height, forKey: .height)
        try container.encode(videoSettings.frameRate, forKey: .frameRate)
        try container.encode(videoSettings.quality.rawValue, forKey: .quality)
    }
}

private struct OutputSettingsWrapper: Codable {
    let outputSettings: OutputSettings
    
    enum CodingKeys: String, CodingKey {
        case format, outputURL
    }
    
    init(outputSettings: OutputSettings) {
        self.outputSettings = outputSettings
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        
        let formatRawValue = try container.decode(String.self, forKey: .format)
        let format = VideoFormat(rawValue: formatRawValue) ?? .mp4
        let outputURL = try container.decode(URL.self, forKey: .outputURL)
        
        outputSettings = OutputSettings(format: format, outputURL: outputURL)
    }
    
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        
        try container.encode(outputSettings.format.rawValue, forKey: .format)
        try container.encode(outputSettings.outputURL, forKey: .outputURL)
    }
}