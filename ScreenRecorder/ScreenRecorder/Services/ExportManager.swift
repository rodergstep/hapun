import Foundation
@preconcurrency import AVFoundation
import CoreMedia

@MainActor
class ExportManager: ObservableObject, ExportManagerProtocol {
    
    // MARK: - Published Properties
    @Published private(set) var isExporting: Bool = false
    @Published private(set) var exportProgress: Double = 0.0
    
    // MARK: - Private Properties
    private var currentExportSession: AVAssetExportSession?
    private var progressTimer: Timer?
    private var exportTask: Task<Void, Error>?
    
    // MARK: - Initialization
    init() {}
    
    deinit {
        // Cancel export synchronously in deinit
        exportTask?.cancel()
        currentExportSession?.cancelExport()
        progressTimer?.invalidate()
        progressTimer = nil
        currentExportSession = nil
        exportTask = nil
    }
    
    // MARK: - Public Methods
    
    func exportRecording(
        from inputURL: URL,
        to outputURL: URL,
        format: VideoFormat,
        quality: VideoQuality
    ) async throws {
        
        guard !isExporting else {
            throw ExportError.exportInProgress
        }
        
        // Validate input file
        guard FileManager.default.fileExists(atPath: inputURL.path) else {
            throw ExportError.inputFileNotFound(inputURL.path)
        }
        
        // Remove existing output file if it exists
        if FileManager.default.fileExists(atPath: outputURL.path) {
            try FileManager.default.removeItem(at: outputURL)
        }
        
        // Create output directory if needed
        let outputDirectory = outputURL.deletingLastPathComponent()
        if !FileManager.default.fileExists(atPath: outputDirectory.path) {
            try FileManager.default.createDirectory(
                at: outputDirectory,
                withIntermediateDirectories: true,
                attributes: nil
            )
        }
        
        isExporting = true
        exportProgress = 0.0
        
        do {
            try await performExport(
                from: inputURL,
                to: outputURL,
                format: format,
                quality: quality
            )
            
            exportProgress = 1.0
            isExporting = false
            
        } catch {
            isExporting = false
            exportProgress = 0.0
            throw error
        }
    }
    
    func cancelExport() {
        exportTask?.cancel()
        currentExportSession?.cancelExport()
        progressTimer?.invalidate()
        progressTimer = nil
        currentExportSession = nil
        exportTask = nil
        
        isExporting = false
        exportProgress = 0.0
    }
    
    // MARK: - Private Methods
    
    private func performExport(
        from inputURL: URL,
        to outputURL: URL,
        format: VideoFormat,
        quality: VideoQuality
    ) async throws {
        
        // Create asset from input file
        let asset = AVAsset(url: inputURL)
        
        // Validate asset
        try await validateAsset(asset)
        
        // Determine export method based on requirements
        if needsCustomProcessing(format: format, quality: quality, asset: asset) {
            try await performCustomExport(
                asset: asset,
                outputURL: outputURL,
                format: format,
                quality: quality
            )
        } else {
            try await performStandardExport(
                asset: asset,
                outputURL: outputURL,
                format: format,
                quality: quality
            )
        }
    }
    
    private func validateAsset(_ asset: AVAsset) async throws {
        // Load asset properties
        let duration = try await asset.load(.duration)
        let tracks = try await asset.load(.tracks)
        
        guard duration.seconds > 0 else {
            throw ExportError.invalidInputFile("Asset has zero duration")
        }
        
        guard !tracks.isEmpty else {
            throw ExportError.invalidInputFile("Asset has no tracks")
        }
        
        // Validate video track if present
        let videoTracks = tracks.filter { $0.mediaType == .video }
        if !videoTracks.isEmpty {
            let videoTrack = videoTracks[0]
            let naturalSize = try await videoTrack.load(.naturalSize)
            
            guard naturalSize.width > 0 && naturalSize.height > 0 else {
                throw ExportError.invalidInputFile("Video track has invalid dimensions")
            }
        }
    }
    
    private func needsCustomProcessing(
        format: VideoFormat,
        quality: VideoQuality,
        asset: AVAsset
    ) -> Bool {
        // Use custom processing for:
        // - Quality changes that require re-encoding
        // - Format conversions that need special handling
        // - Any post-processing effects
        
        // For now, use standard export for most cases
        // Custom processing can be added later for advanced features
        return false
    }
    
    private func performStandardExport(
        asset: AVAsset,
        outputURL: URL,
        format: VideoFormat,
        quality: VideoQuality
    ) async throws {
        
        // Get appropriate preset for quality
        let presetName = getExportPreset(for: quality)
        
        // Create export session
        guard let exportSession = AVAssetExportSession(
            asset: asset,
            presetName: presetName
        ) else {
            throw ExportError.exportSessionCreationFailed
        }
        
        currentExportSession = exportSession
        
        // Configure export session
        exportSession.outputURL = outputURL
        exportSession.outputFileType = format.avFileType
        exportSession.shouldOptimizeForNetworkUse = true
        
        // Apply custom video settings if needed
        if let videoSettings = getCustomVideoSettings(for: quality, format: format) {
            exportSession.videoComposition = createVideoComposition(
                for: asset,
                settings: videoSettings
            )
        }
        
        // Start progress monitoring
        startProgressMonitoring(for: exportSession)
        
        // Perform export
        await exportSession.export()
        
        // Stop progress monitoring
        stopProgressMonitoring()
        
        // Check export status
        switch exportSession.status {
        case .completed:
            // Export successful
            break
        case .failed:
            let error = exportSession.error ?? ExportError.unknownExportError
            throw ExportError.exportFailed(error.localizedDescription)
        case .cancelled:
            throw ExportError.exportCancelled
        default:
            throw ExportError.unknownExportError
        }
        
        currentExportSession = nil
    }
    
    private func performCustomExport(
        asset: AVAsset,
        outputURL: URL,
        format: VideoFormat,
        quality: VideoQuality
    ) async throws {
        
        // Custom export using AVAssetReader and AVAssetWriter
        // This allows for more control over the encoding process
        
        let reader = try AVAssetReader(asset: asset)
        let writer = try AVAssetWriter(outputURL: outputURL, fileType: format.avFileType)
        
        // Setup video processing
        try await setupCustomVideoProcessing(
            reader: reader,
            writer: writer,
            asset: asset,
            quality: quality
        )
        
        // Setup audio processing
        try await setupCustomAudioProcessing(
            reader: reader,
            writer: writer,
            asset: asset
        )
        
        // Start processing
        writer.startWriting()
        reader.startReading()
        
        let startTime = CMTime.zero
        writer.startSession(atSourceTime: startTime)
        
        // Process samples
        try await processCustomExport(reader: reader, writer: writer)
        
        // Finish writing
        await writer.finishWriting()
        
        if writer.status == .failed {
            throw ExportError.exportFailed(writer.error?.localizedDescription ?? "Unknown error")
        }
    }
    
    private func setupCustomVideoProcessing(
        reader: AVAssetReader,
        writer: AVAssetWriter,
        asset: AVAsset,
        quality: VideoQuality
    ) async throws {
        
        let videoTracks = try await asset.load(.tracks).filter { $0.mediaType == .video }
        guard let videoTrack = videoTracks.first else { return }
        
        // Reader output settings
        let readerOutputSettings: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ]
        
        let readerOutput = AVAssetReaderTrackOutput(
            track: videoTrack,
            outputSettings: readerOutputSettings
        )
        
        if reader.canAdd(readerOutput) {
            reader.add(readerOutput)
        }
        
        // Writer input settings
        let naturalSize = try await videoTrack.load(.naturalSize)
        let writerInputSettings = createVideoOutputSettings(
            size: naturalSize,
            quality: quality
        )
        
        let writerInput = AVAssetWriterInput(
            mediaType: .video,
            outputSettings: writerInputSettings
        )
        writerInput.expectsMediaDataInRealTime = false
        
        if writer.canAdd(writerInput) {
            writer.add(writerInput)
        }
    }
    
    private func setupCustomAudioProcessing(
        reader: AVAssetReader,
        writer: AVAssetWriter,
        asset: AVAsset
    ) async throws {
        
        let audioTracks = try await asset.load(.tracks).filter { $0.mediaType == .audio }
        guard let audioTrack = audioTracks.first else { return }
        
        // Reader output settings
        let readerOutputSettings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: 48000,
            AVNumberOfChannelsKey: 2
        ]
        
        let readerOutput = AVAssetReaderTrackOutput(
            track: audioTrack,
            outputSettings: readerOutputSettings
        )
        
        if reader.canAdd(readerOutput) {
            reader.add(readerOutput)
        }
        
        // Writer input settings
        let writerInputSettings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: 48000,
            AVNumberOfChannelsKey: 2,
            AVEncoderBitRateKey: 128000
        ]
        
        let writerInput = AVAssetWriterInput(
            mediaType: .audio,
            outputSettings: writerInputSettings
        )
        writerInput.expectsMediaDataInRealTime = false
        
        if writer.canAdd(writerInput) {
            writer.add(writerInput)
        }
    }
    
    private func processCustomExport(
        reader: AVAssetReader,
        writer: AVAssetWriter
    ) async throws {
        
        // Process video and audio samples
        // This is a simplified version - full implementation would handle
        // concurrent processing of video and audio tracks
        
        let group = DispatchGroup()
        var exportError: Error?
        
        // Process each input/output pair
        for readerOutput in reader.outputs {
            for writerInput in writer.inputs {
                if readerOutput.mediaType == writerInput.mediaType {
                    group.enter()
                    
                    writerInput.requestMediaDataWhenReady(on: DispatchQueue.global()) {
                        defer { group.leave() }
                        
                        while writerInput.isReadyForMoreMediaData {
                            guard let sampleBuffer = readerOutput.copyNextSampleBuffer() else {
                                writerInput.markAsFinished()
                                break
                            }
                            
                            if !writerInput.append(sampleBuffer) {
                                exportError = ExportError.exportFailed("Failed to append sample buffer")
                                break
                            }
                        }
                    }
                }
            }
        }
        
        await withCheckedContinuation { continuation in
            group.notify(queue: .main) {
                continuation.resume()
            }
        }
        
        if let error = exportError {
            throw error
        }
    }
    
    private func getExportPreset(for quality: VideoQuality) -> String {
        switch quality {
        case .high:
            return AVAssetExportPresetHighestQuality
        case .medium:
            return AVAssetExportPresetMediumQuality
        case .compressed:
            return AVAssetExportPresetLowQuality
        }
    }
    
    private func getCustomVideoSettings(
        for quality: VideoQuality,
        format: VideoFormat
    ) -> [String: Any]? {
        
        // Return custom settings only if needed
        // For most cases, the preset handles quality appropriately
        return nil
    }
    
    private func createVideoComposition(
        for asset: AVAsset,
        settings: [String: Any]
    ) -> AVVideoComposition? {
        
        // Create custom video composition for advanced processing
        // This could include effects, transitions, or quality adjustments
        return nil
    }
    
    private func createVideoOutputSettings(
        size: CGSize,
        quality: VideoQuality
    ) -> [String: Any] {
        
        return [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: size.width,
            AVVideoHeightKey: size.height,
            AVVideoCompressionPropertiesKey: quality.compressionProperties
        ]
    }
    
    private func startProgressMonitoring(for exportSession: AVAssetExportSession) {
        progressTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.updateProgress(from: exportSession)
            }
        }
    }
    
    private func stopProgressMonitoring() {
        progressTimer?.invalidate()
        progressTimer = nil
    }
    
    private func updateProgress(from exportSession: AVAssetExportSession) {
        exportProgress = Double(exportSession.progress)
    }
}

// MARK: - Export Error Types
extension ExportManager {
    enum ExportError: LocalizedError {
        case exportInProgress
        case inputFileNotFound(String)
        case invalidInputFile(String)
        case exportSessionCreationFailed
        case exportFailed(String)
        case exportCancelled
        case unknownExportError
        case unsupportedFormat(VideoFormat)
        case insufficientDiskSpace
        case outputDirectoryNotWritable(String)
        
        var errorDescription: String? {
            switch self {
            case .exportInProgress:
                return "An export operation is already in progress"
            case .inputFileNotFound(let path):
                return "Input file not found at path: \(path)"
            case .invalidInputFile(let message):
                return "Invalid input file: \(message)"
            case .exportSessionCreationFailed:
                return "Failed to create export session"
            case .exportFailed(let message):
                return "Export failed: \(message)"
            case .exportCancelled:
                return "Export was cancelled"
            case .unknownExportError:
                return "An unknown export error occurred"
            case .unsupportedFormat(let format):
                return "Unsupported export format: \(format.rawValue)"
            case .insufficientDiskSpace:
                return "Insufficient disk space for export"
            case .outputDirectoryNotWritable(let path):
                return "Output directory is not writable: \(path)"
            }
        }
        
        var recoverySuggestion: String? {
            switch self {
            case .exportInProgress:
                return "Wait for the current export to complete or cancel it before starting a new one"
            case .inputFileNotFound:
                return "Check that the input file exists and try again"
            case .invalidInputFile:
                return "Use a valid video file as input"
            case .exportSessionCreationFailed:
                return "Try a different export format or quality setting"
            case .exportFailed:
                return "Check available disk space and file permissions"
            case .exportCancelled:
                return "Restart the export operation if needed"
            case .unknownExportError:
                return "Try restarting the application"
            case .unsupportedFormat:
                return "Choose a supported video format (MP4, MOV, or M4V)"
            case .insufficientDiskSpace:
                return "Free up disk space and try again"
            case .outputDirectoryNotWritable:
                return "Choose a different output location with write permissions"
            }
        }
    }
}

// MARK: - Export Manager Extensions
extension ExportManager {
    
    func getEstimatedExportTime(
        for inputURL: URL,
        quality: VideoQuality
    ) async -> TimeInterval? {
        
        guard FileManager.default.fileExists(atPath: inputURL.path) else {
            return nil
        }
        
        do {
            let asset = AVAsset(url: inputURL)
            let duration = try await asset.load(.duration)
            
            // Rough estimation based on quality and duration
            let multiplier: Double
            switch quality {
            case .high:
                multiplier = 0.5 // Takes about 50% of video duration
            case .medium:
                multiplier = 0.3 // Takes about 30% of video duration
            case .compressed:
                multiplier = 0.2 // Takes about 20% of video duration
            }
            
            return duration.seconds * multiplier
            
        } catch {
            return nil
        }
    }
    
    func getEstimatedFileSize(
        for inputURL: URL,
        format: VideoFormat,
        quality: VideoQuality
    ) async -> Int64? {
        
        guard FileManager.default.fileExists(atPath: inputURL.path) else {
            return nil
        }
        
        do {
            let asset = AVAsset(url: inputURL)
            let duration = try await asset.load(.duration)
            
            // Estimate based on bitrate and duration
            let bitRate = quality.bitRate
            let durationSeconds = duration.seconds
            let estimatedBits = Double(bitRate) * durationSeconds
            let estimatedBytes = Int64(estimatedBits / 8)
            
            return estimatedBytes
            
        } catch {
            return nil
        }
    }
    
    func validateExportParameters(
        inputURL: URL,
        outputURL: URL,
        format: VideoFormat,
        quality: VideoQuality
    ) throws {
        
        // Validate input file
        guard FileManager.default.fileExists(atPath: inputURL.path) else {
            throw ExportError.inputFileNotFound(inputURL.path)
        }
        
        // Validate output directory
        let outputDirectory = outputURL.deletingLastPathComponent()
        if FileManager.default.fileExists(atPath: outputDirectory.path) {
            var isDirectory: ObjCBool = false
            FileManager.default.fileExists(atPath: outputDirectory.path, isDirectory: &isDirectory)
            
            if !isDirectory.boolValue {
                throw ExportError.outputDirectoryNotWritable(outputDirectory.path)
            }
            
            if !FileManager.default.isWritableFile(atPath: outputDirectory.path) {
                throw ExportError.outputDirectoryNotWritable(outputDirectory.path)
            }
        }
        
        // Check available disk space
        do {
            let attributes = try FileManager.default.attributesOfFileSystem(forPath: outputDirectory.path)
            if let freeSpace = attributes[.systemFreeSize] as? Int64 {
                // Require at least 1GB free space
                if freeSpace < 1_000_000_000 {
                    throw ExportError.insufficientDiskSpace
                }
            }
        } catch {
            // If we can't check disk space, proceed anyway
        }
    }
    
    func getSupportedFormats() -> [VideoFormat] {
        return VideoFormat.allCases
    }
    
    func getSupportedQualities() -> [VideoQuality] {
        return VideoQuality.allCases
    }
}