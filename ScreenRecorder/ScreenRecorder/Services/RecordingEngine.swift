import Foundation
import ScreenCaptureKit
import AVFoundation
import CoreMedia
import CoreVideo

@MainActor
class RecordingEngine: NSObject, ObservableObject, RecordingEngineProtocol {
    
    // MARK: - Published Properties
    @Published private(set) var isRecording: Bool = false
    @Published private(set) var isPaused: Bool = false
    @Published private(set) var currentSession: RecordingSession?
    
    // MARK: - Delegate
    weak var recordingDelegate: RecordingEngineDelegate?
    
    // MARK: - Private Properties
    private var stream: SCStream?
    private var videoWriter: AVAssetWriter?
    private var videoWriterInput: AVAssetWriterInput?
    private var audioWriterInput: AVAssetWriterInput?
    private var pixelBufferAdaptor: AVAssetWriterInputPixelBufferAdaptor?
    
    private var recordingConfiguration: RecordingConfiguration?
    private var startTime: CMTime?
    private var lastVideoTime: CMTime?
    private var lastAudioTime: CMTime?
    
    private var frameCount: Int64 = 0
    private var durationTimer: Timer?
    
    // Recording state
    private enum RecordingState: Equatable {
        case idle
        case starting
        case recording
        case pausing
        case paused
        case stopping
        case error(String)
        
        static func == (lhs: RecordingState, rhs: RecordingState) -> Bool {
            switch (lhs, rhs) {
            case (.idle, .idle), (.starting, .starting), (.recording, .recording),
                 (.pausing, .pausing), (.paused, .paused), (.stopping, .stopping):
                return true
            case (.error(let lhsMessage), .error(let rhsMessage)):
                return lhsMessage == rhsMessage
            default:
                return false
            }
        }
    }
    
    private var recordingState: RecordingState = .idle
    
    // MARK: - Initialization
    override init() {
        super.init()
    }
    
    deinit {
        // Note: We can't call async methods in deinit
        // The recording will be stopped when the object is deallocated
    }
    
    // MARK: - Public Methods
    
    func startRecording(configuration: RecordingConfiguration) async throws {
        guard recordingState == .idle else {
            throw RecordingError.captureSessionFailed("Recording is already in progress")
        }
        
        recordingState = .starting
        recordingConfiguration = configuration
        
        do {
            // Create new recording session
            let session = RecordingSession(configuration: configuration)
            currentSession = session
            
            // Setup screen capture
            try await setupScreenCapture(configuration: configuration)
            
            // Setup video writer
            try setupVideoWriter(configuration: configuration)
            
            // Start the stream
            try await startStream()
            
            // Update state
            recordingState = .recording
            isRecording = true
            isPaused = false
            
            // Start duration timer
            startDurationTimer()
            
            // Notify delegate
            recordingDelegate?.recordingDidStart(session)
            
        } catch {
            recordingState = .error(error.localizedDescription)
            currentSession = nil
            recordingConfiguration = nil
            throw error
        }
    }
    
    func stopRecording() async throws {
        guard recordingState == .recording || recordingState == .paused else {
            throw RecordingError.captureSessionFailed("No recording in progress")
        }
        
        await stopRecordingInternal()
    }
    
    func pauseRecording() async throws {
        guard recordingState == .recording else {
            throw RecordingError.captureSessionFailed("Cannot pause - not currently recording")
        }
        
        recordingState = .pausing
        
        // Pause the stream
        try? await stream?.stopCapture()
        
        recordingState = .paused
        isPaused = true
        
        if let session = currentSession {
            recordingDelegate?.recordingDidPause(session)
        }
    }
    
    func resumeRecording() async throws {
        guard recordingState == .paused else {
            throw RecordingError.captureSessionFailed("Cannot resume - not currently paused")
        }
        
        // Resume the stream
        do {
            try await stream?.startCapture()
            
            recordingState = .recording
            isPaused = false
            
            if let session = currentSession {
                recordingDelegate?.recordingDidResume(session)
            }
        } catch {
            recordingState = .error(error.localizedDescription)
            throw RecordingError.captureSessionFailed("Failed to resume recording: \(error.localizedDescription)")
        }
    }
    
    // MARK: - Private Methods
    
    private func setupScreenCapture(configuration: RecordingConfiguration) async throws {
        // Get available content
        let availableContent = try await SCShareableContent.excludingDesktopWindows(
            false,
            onScreenWindowsOnly: true
        )
        
        // Create content filter based on capture type
        let contentFilter = try createContentFilter(
            captureType: configuration.captureType,
            availableContent: availableContent
        )
        
        // Create stream configuration
        let streamConfig = createStreamConfiguration(configuration: configuration)
        
        // Create the stream
        stream = SCStream(filter: contentFilter, configuration: streamConfig, delegate: self)
        
        // Add stream outputs
        try await addStreamOutputs()
    }
    
    private func createContentFilter(
        captureType: CaptureType,
        availableContent: SCShareableContent
    ) throws -> SCContentFilter {
        
        switch captureType {
        case .fullScreen:
            // Capture all displays
            guard let display = availableContent.displays.first else {
                throw RecordingError.captureSessionFailed("No displays available for capture")
            }
            return SCContentFilter(display: display, excludingWindows: [])
            
        case .window(let windowID):
            // Find the specific window
            guard let window = availableContent.windows.first(where: { $0.windowID == windowID }) else {
                throw RecordingError.captureSessionFailed("Specified window not found")
            }
            return SCContentFilter(desktopIndependentWindow: window)
            
        case .area(let _):
            // For area capture, we'll capture the full screen and crop in post-processing
            // ScreenCaptureKit doesn't support arbitrary rectangle capture directly
            guard let display = availableContent.displays.first else {
                throw RecordingError.captureSessionFailed("No displays available for area capture")
            }
            // Store the crop rect for later use in video processing
            return SCContentFilter(display: display, excludingWindows: [])
        }
    }
    
    private func createStreamConfiguration(configuration: RecordingConfiguration) -> SCStreamConfiguration {
        let streamConfig = SCStreamConfiguration()
        
        // Video settings
        let videoSettings = configuration.videoSettings
        streamConfig.width = Int(videoSettings.resolution.width)
        streamConfig.height = Int(videoSettings.resolution.height)
        streamConfig.minimumFrameInterval = CMTime(value: 1, timescale: CMTimeScale(videoSettings.frameRate))
        
        // Pixel format
        streamConfig.pixelFormat = kCVPixelFormatType_32BGRA
        
        // Audio settings (only available in macOS 13.0+)
        if configuration.audioSettings.includeSystemAudio {
            if #available(macOS 13.0, *) {
                streamConfig.capturesAudio = true
                streamConfig.sampleRate = 48000
                streamConfig.channelCount = 2
            }
        }
        
        // Quality settings
        switch videoSettings.quality {
        case .high:
            streamConfig.queueDepth = 8
        case .medium:
            streamConfig.queueDepth = 6
        case .compressed:
            streamConfig.queueDepth = 4
        }
        
        return streamConfig
    }
    
    private func addStreamOutputs() async throws {
        guard let stream = stream else {
            throw RecordingError.captureSessionFailed("Stream not initialized")
        }
        
        // Add video output
        try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: DispatchQueue(label: "VideoSampleQueue"))
        
        // Add audio output if system audio is enabled (only available in macOS 13.0+)
        if recordingConfiguration?.audioSettings.includeSystemAudio == true {
            if #available(macOS 13.0, *) {
                try stream.addStreamOutput(self, type: .audio, sampleHandlerQueue: DispatchQueue(label: "AudioSampleQueue"))
            }
        }
    }
    
    private func setupVideoWriter(configuration: RecordingConfiguration) throws {
        let outputURL = configuration.outputSettings.outputURL
        
        // Remove existing file if it exists
        if FileManager.default.fileExists(atPath: outputURL.path) {
            try FileManager.default.removeItem(at: outputURL)
        }
        
        // Create asset writer
        videoWriter = try AVAssetWriter(outputURL: outputURL, fileType: configuration.outputSettings.format.avFileType)
        
        guard let writer = videoWriter else {
            throw RecordingError.exportFailed("Failed to create video writer")
        }
        
        // Setup video input
        try setupVideoWriterInput(configuration: configuration)
        
        // Setup audio input if needed
        if configuration.audioSettings.includeSystemAudio || configuration.audioSettings.includeMicrophone {
            try setupAudioWriterInput(configuration: configuration)
        }
        
        // Start writing session
        writer.startWriting()
    }
    
    private func setupVideoWriterInput(configuration: RecordingConfiguration) throws {
        let videoSettings = configuration.videoSettings
        let outputSettings = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: videoSettings.resolution.width,
            AVVideoHeightKey: videoSettings.resolution.height,
            AVVideoCompressionPropertiesKey: videoSettings.quality.compressionProperties
        ] as [String: Any]
        
        videoWriterInput = AVAssetWriterInput(mediaType: .video, outputSettings: outputSettings)
        videoWriterInput?.expectsMediaDataInRealTime = true
        
        // Create pixel buffer adaptor
        let pixelBufferAttributes: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: videoSettings.resolution.width,
            kCVPixelBufferHeightKey as String: videoSettings.resolution.height
        ]
        
        pixelBufferAdaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: videoWriterInput!,
            sourcePixelBufferAttributes: pixelBufferAttributes
        )
        
        guard let writer = videoWriter, let input = videoWriterInput else {
            throw RecordingError.exportFailed("Failed to setup video writer input")
        }
        
        if writer.canAdd(input) {
            writer.add(input)
        } else {
            throw RecordingError.exportFailed("Cannot add video input to writer")
        }
    }
    
    private func setupAudioWriterInput(configuration: RecordingConfiguration) throws {
        // Enhanced audio settings for better browser audio quality
        let audioSettings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: 48000,
            AVNumberOfChannelsKey: 2,
            AVEncoderBitRateKey: 192000, // Higher bitrate for better quality
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
        ]
        
        audioWriterInput = AVAssetWriterInput(mediaType: .audio, outputSettings: audioSettings)
        audioWriterInput?.expectsMediaDataInRealTime = true
        
        guard let writer = videoWriter, let input = audioWriterInput else {
            throw RecordingError.exportFailed("Failed to setup audio writer input")
        }
        
        if writer.canAdd(input) {
            writer.add(input)
        } else {
            throw RecordingError.exportFailed("Cannot add audio input to writer")
        }
    }
    
    private func startStream() async throws {
        guard let stream = stream else {
            throw RecordingError.captureSessionFailed("Stream not initialized")
        }
        
        try await stream.startCapture()
    }
    
    private func stopRecordingInternal() async {
        recordingState = .stopping
        
        // Stop duration timer
        durationTimer?.invalidate()
        durationTimer = nil
        
        // Stop the stream
        try? await stream?.stopCapture()
        
        // Finish writing
        await finishWriting()
        
        // Update state
        recordingState = .idle
        isRecording = false
        isPaused = false
        
        // Complete the session
        if let session = currentSession {
            var completedSession = session
            if let outputURL = recordingConfiguration?.outputSettings.outputURL {
                completedSession.complete(outputURL: outputURL)
            }
            currentSession = completedSession
            recordingDelegate?.recordingDidStop(completedSession)
        }
        
        // Cleanup
        cleanup()
    }
    
    private func finishWriting() async {
        guard let writer = videoWriter else { 
            print("No video writer to finish")
            return 
        }
        
        print("Finishing video writing...")
        
        // Mark inputs as finished
        videoWriterInput?.markAsFinished()
        audioWriterInput?.markAsFinished()
        
        // Finish writing
        await writer.finishWriting()
        
        switch writer.status {
        case .completed:
            print("Video writing completed successfully")
            if let outputURL = recordingConfiguration?.outputSettings.outputURL {
                print("Video saved to: \(outputURL.path)")
                
                // Check if file actually exists
                if FileManager.default.fileExists(atPath: outputURL.path) {
                    let fileSize = try? FileManager.default.attributesOfItem(atPath: outputURL.path)[.size] as? Int64
                    print("File size: \(fileSize ?? 0) bytes")
                    
                    // Show success notification with file location
                    DispatchQueue.main.async {
                        let alert = NSAlert()
                        alert.messageText = "Recording Saved Successfully"
                        alert.informativeText = "Your recording has been saved to:\n\(outputURL.path)"
                        alert.addButton(withTitle: "Show in Finder")
                        alert.addButton(withTitle: "OK")
                        alert.alertStyle = .informational
                        
                        let response = alert.runModal()
                        if response == .alertFirstButtonReturn {
                            NSWorkspace.shared.selectFile(outputURL.path, inFileViewerRootedAtPath: "")
                        }
                    }
                } else {
                    print("WARNING: Output file does not exist at expected location")
                    
                    // Show error notification
                    DispatchQueue.main.async {
                        let alert = NSAlert()
                        alert.messageText = "Recording Failed"
                        alert.informativeText = "The recording file could not be saved to the expected location."
                        alert.addButton(withTitle: "OK")
                        alert.alertStyle = .warning
                        alert.runModal()
                    }
                }
            }
        case .failed:
            print("Video writer failed with error: \(writer.error?.localizedDescription ?? "Unknown error")")
            
            // Show error notification
            DispatchQueue.main.async {
                let alert = NSAlert()
                alert.messageText = "Recording Failed"
                alert.informativeText = "Failed to save recording: \(writer.error?.localizedDescription ?? "Unknown error")"
                alert.addButton(withTitle: "OK")
                alert.alertStyle = .critical
                alert.runModal()
            }
        case .cancelled:
            print("Video writing was cancelled")
        default:
            print("Video writing finished with status: \(writer.status.rawValue)")
        }
    }
    
    private func cleanup() {
        stream = nil
        videoWriter = nil
        videoWriterInput = nil
        audioWriterInput = nil
        pixelBufferAdaptor = nil
        recordingConfiguration = nil
        startTime = nil
        lastVideoTime = nil
        lastAudioTime = nil
        frameCount = 0
    }
    
    private func startDurationTimer() {
        durationTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self = self, let session = self.currentSession else { return }
                self.recordingDelegate?.recordingDidUpdateDuration(session.duration)
            }
        }
    }
    
    private func handleError(_ error: Error) {
        recordingState = .error(error.localizedDescription)
        
        Task { @MainActor in
            await stopRecordingInternal()
            
            let recordingError: RecordingError
            if let recError = error as? RecordingError {
                recordingError = recError
            } else {
                recordingError = RecordingError.captureSessionFailed(error.localizedDescription)
            }
            
            recordingDelegate?.recordingDidFail(recordingError)
        }
    }
}

// MARK: - SCStreamDelegate
extension RecordingEngine: @preconcurrency SCStreamDelegate {
    
    nonisolated func stream(_ stream: SCStream, didStopWithError error: Error) {
        print("Stream stopped with error: \(error)")
        Task { @MainActor in
            handleError(error)
        }
    }
}

// MARK: - SCStreamOutput
extension RecordingEngine: @preconcurrency SCStreamOutput {
    
    nonisolated func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        
        Task { @MainActor in
            guard recordingState == .recording else { return }
            
            switch type {
            case .screen:
                handleVideoSampleBuffer(sampleBuffer)
            case .audio:
                handleAudioSampleBuffer(sampleBuffer)
            case .microphone:
                handleAudioSampleBuffer(sampleBuffer)
            @unknown default:
                break
            }
        }
    }
    
    private func handleVideoSampleBuffer(_ sampleBuffer: CMSampleBuffer) {
        guard let videoInput = videoWriterInput,
              let pixelBufferAdaptor = pixelBufferAdaptor,
              videoInput.isReadyForMoreMediaData else {
            return
        }
        
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else {
            return
        }
        
        let presentationTime = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        
        // Initialize start time on first frame
        if startTime == nil {
            startTime = presentationTime
            videoWriter?.startSession(atSourceTime: presentationTime)
        }
        
        // Handle area capture cropping if needed
        let processedPixelBuffer = processPixelBufferForAreaCapture(pixelBuffer)
        
        // Append the pixel buffer
        if pixelBufferAdaptor.append(processedPixelBuffer, withPresentationTime: presentationTime) {
            frameCount += 1
            lastVideoTime = presentationTime
        }
    }
    
    private func handleAudioSampleBuffer(_ sampleBuffer: CMSampleBuffer) {
        guard let audioInput = audioWriterInput,
              audioInput.isReadyForMoreMediaData else {
            return
        }
        
        let presentationTime = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        
        // Initialize start time on first audio sample if not set by video
        if startTime == nil {
            startTime = presentationTime
            videoWriter?.startSession(atSourceTime: presentationTime)
        }
        
        if audioInput.append(sampleBuffer) {
            lastAudioTime = presentationTime
        }
    }
    
    private func processPixelBufferForAreaCapture(_ pixelBuffer: CVPixelBuffer) -> CVPixelBuffer {
        // If we're doing area capture, crop the pixel buffer here
        guard let config = recordingConfiguration,
              case .area(let _) = config.captureType else {
            return pixelBuffer
        }
        
        // For now, return the original buffer
        // In a full implementation, you would crop the pixel buffer to the specified rect
        // This would involve creating a new pixel buffer and copying the cropped region
        return pixelBuffer
    }
}

// MARK: - Recording Engine Extensions
extension RecordingEngine {
    
    var recordingDuration: TimeInterval {
        return currentSession?.duration ?? 0
    }
    
    var recordingFrameCount: Int64 {
        return frameCount
    }
    
    var canPause: Bool {
        return recordingState == .recording
    }
    
    var canResume: Bool {
        return recordingState == .paused
    }
    
    var canStop: Bool {
        return recordingState == .recording || recordingState == .paused
    }
    
    func getRecordingStatus() -> String {
        switch recordingState {
        case .idle:
            return "Ready to record"
        case .starting:
            return "Starting recording..."
        case .recording:
            return "Recording"
        case .pausing:
            return "Pausing..."
        case .paused:
            return "Paused"
        case .stopping:
            return "Stopping..."
        case .error(let message):
            return "Error: \(message)"
        }
    }
}