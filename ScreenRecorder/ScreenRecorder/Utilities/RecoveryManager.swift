import Foundation
import Combine

/// Manages automatic recovery mechanisms for various error scenarios
@MainActor
class RecoveryManager: ObservableObject {
    
    // MARK: - Published Properties
    @Published private(set) var isRecovering = false
    @Published private(set) var recoveryProgress: Double = 0.0
    @Published private(set) var recoveryMessage: String = ""
    
    // MARK: - Private Properties
    private let logger = Logger.shared
    private let errorHandler = ErrorHandler.shared
    private var cancellables = Set<AnyCancellable>()
    private var recoveryTasks: [String: Task<Void, Never>] = [:]
    
    // Recovery configuration
    private let maxRetryAttempts = 3
    private let retryDelays: [TimeInterval] = [1.0, 2.0, 5.0] // Exponential backoff
    private var retryAttempts: [String: Int] = [:]
    
    // MARK: - Singleton
    static let shared = RecoveryManager()
    
    private init() {
        setupNotificationObservers()
    }
    
    // MARK: - Public Methods
    
    /// Attempt to recover from a recording failure
    func recoverFromRecordingFailure(
        _ error: RecordingError,
        recordingEngine: RecordingEngineProtocol,
        configuration: RecordingConfiguration
    ) async -> Bool {
        
        let recoveryId = "recording_failure"
        
        guard canAttemptRecovery(for: recoveryId) else {
            logger.logWarning("Maximum retry attempts reached for recording failure")
            return false
        }
        
        isRecovering = true
        recoveryMessage = "Attempting to recover from recording failure..."
        
        defer {
            isRecovering = false
            recoveryProgress = 0.0
            recoveryMessage = ""
        }
        
        do {
            // Increment retry count
            incrementRetryCount(for: recoveryId)
            
            // Wait before retry with exponential backoff
            let attemptNumber = retryAttempts[recoveryId] ?? 1
            let delay = retryDelays[min(attemptNumber - 1, retryDelays.count - 1)]
            
            recoveryMessage = "Waiting \(Int(delay)) seconds before retry..."
            await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            
            // Update progress
            recoveryProgress = 0.3
            recoveryMessage = "Resetting recording engine..."
            
            // Stop any existing recording
            try? await recordingEngine.stopRecording()
            
            // Wait a moment for cleanup
            await Task.sleep(nanoseconds: 500_000_000) // 0.5 seconds
            
            recoveryProgress = 0.6
            recoveryMessage = "Restarting recording..."
            
            // Attempt to restart recording
            try await recordingEngine.startRecording(configuration: configuration)
            
            recoveryProgress = 1.0
            recoveryMessage = "Recovery successful"
            
            // Reset retry count on success
            resetRetryCount(for: recoveryId)
            
            logger.logInfo("Successfully recovered from recording failure")
            return true
            
        } catch {
            logger.logError(AppError.from(error, context: .recording), context: .recording)
            return false
        }
    }
    
    /// Attempt to recover from audio device disconnection
    func recoverFromAudioDeviceDisconnection(
        deviceName: String,
        audioManager: AudioManagerProtocol
    ) async -> Bool {
        
        let recoveryId = "audio_device_disconnection"
        
        guard canAttemptRecovery(for: recoveryId) else {
            return false
        }
        
        isRecovering = true
        recoveryMessage = "Attempting to reconnect audio device..."
        
        defer {
            isRecovering = false
            recoveryProgress = 0.0
            recoveryMessage = ""
        }
        
        incrementRetryCount(for: recoveryId)
        
        // Wait for device to potentially reconnect
        recoveryProgress = 0.2
        await Task.sleep(nanoseconds: 2_000_000_000) // 2 seconds
        
        recoveryProgress = 0.5
        recoveryMessage = "Scanning for available audio devices..."
        
        // Get available devices
        let availableDevices = audioManager.getAvailableAudioDevices()
        
        // Try to find the disconnected device
        if let reconnectedDevice = availableDevices.first(where: { $0.name == deviceName }) {
            recoveryProgress = 0.8
            recoveryMessage = "Reconnecting to \(deviceName)..."
            
            do {
                try audioManager.setMicrophoneDevice(reconnectedDevice)
                recoveryProgress = 1.0
                recoveryMessage = "Audio device reconnected successfully"
                
                resetRetryCount(for: recoveryId)
                logger.logInfo("Successfully reconnected audio device: \(deviceName)")
                return true
                
            } catch {
                logger.logError(AppError.from(error, context: .audio), context: .audio)
                return false
            }
        } else {
            // Try to use default device
            recoveryProgress = 0.8
            recoveryMessage = "Switching to default audio device..."
            
            if let defaultDevice = availableDevices.first {
                do {
                    try audioManager.setMicrophoneDevice(defaultDevice)
                    recoveryProgress = 1.0
                    recoveryMessage = "Switched to default audio device"
                    
                    resetRetryCount(for: recoveryId)
                    logger.logInfo("Switched to default audio device after disconnection")
                    return true
                    
                } catch {
                    logger.logError(AppError.from(error, context: .audio), context: .audio)
                    return false
                }
            }
        }
        
        return false
    }
    
    /// Attempt to recover from export failure
    func recoverFromExportFailure(
        inputURL: URL,
        outputURL: URL,
        format: VideoFormat,
        quality: VideoQuality,
        exportManager: ExportManagerProtocol
    ) async -> Bool {
        
        let recoveryId = "export_failure"
        
        guard canAttemptRecovery(for: recoveryId) else {
            return false
        }
        
        isRecovering = true
        recoveryMessage = "Attempting to recover from export failure..."
        
        defer {
            isRecovering = false
            recoveryProgress = 0.0
            recoveryMessage = ""
        }
        
        incrementRetryCount(for: recoveryId)
        
        do {
            // Check available disk space
            recoveryProgress = 0.2
            recoveryMessage = "Checking disk space..."
            
            let availableSpace = try getAvailableDiskSpace(at: outputURL)
            let requiredSpace = try getFileSize(at: inputURL) * 2 // Estimate 2x for safety
            
            if availableSpace < requiredSpace {
                // Try to clean up temporary files
                recoveryProgress = 0.4
                recoveryMessage = "Cleaning up temporary files..."
                
                cleanupTemporaryFiles()
                
                // Check space again
                let newAvailableSpace = try getAvailableDiskSpace(at: outputURL)
                if newAvailableSpace < requiredSpace {
                    throw AppError.diskSpaceLow(newAvailableSpace)
                }
            }
            
            // Remove existing output file if it exists
            recoveryProgress = 0.6
            recoveryMessage = "Preparing export location..."
            
            if FileManager.default.fileExists(atPath: outputURL.path) {
                try FileManager.default.removeItem(at: outputURL)
            }
            
            // Wait before retry
            let attemptNumber = retryAttempts[recoveryId] ?? 1
            let delay = retryDelays[min(attemptNumber - 1, retryDelays.count - 1)]
            await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            
            recoveryProgress = 0.8
            recoveryMessage = "Retrying export..."
            
            // Attempt export again
            try await exportManager.exportRecording(
                from: inputURL,
                to: outputURL,
                format: format,
                quality: quality
            )
            
            recoveryProgress = 1.0
            recoveryMessage = "Export recovery successful"
            
            resetRetryCount(for: recoveryId)
            logger.logInfo("Successfully recovered from export failure")
            return true
            
        } catch {
            logger.logError(AppError.from(error, context: .export), context: .export)
            return false
        }
    }
    
    /// Attempt to recover from permission denial
    func recoverFromPermissionDenial(_ permissionType: PermissionType) async -> Bool {
        let recoveryId = "permission_\(permissionType.rawValue)"
        
        guard canAttemptRecovery(for: recoveryId) else {
            return false
        }
        
        isRecovering = true
        recoveryMessage = "Checking \(permissionType.displayName) permission..."
        
        defer {
            isRecovering = false
            recoveryProgress = 0.0
            recoveryMessage = ""
        }
        
        incrementRetryCount(for: recoveryId)
        
        // Wait for user to potentially grant permission
        for i in 0..<10 {
            recoveryProgress = Double(i) / 10.0
            
            let hasPermission: Bool
            switch permissionType {
            case .screenRecording:
                hasPermission = PermissionsManager().checkScreenRecordingPermission()
            case .microphone:
                hasPermission = PermissionsManager().checkMicrophonePermission()
            }
            
            if hasPermission {
                recoveryProgress = 1.0
                recoveryMessage = "Permission granted"
                resetRetryCount(for: recoveryId)
                logger.logInfo("Permission recovered: \(permissionType.displayName)")
                return true
            }
            
            await Task.sleep(nanoseconds: 1_000_000_000) // 1 second
        }
        
        return false
    }
    
    /// Cancel all active recovery operations
    func cancelAllRecovery() {
        for (_, task) in recoveryTasks {
            task.cancel()
        }
        recoveryTasks.removeAll()
        
        isRecovering = false
        recoveryProgress = 0.0
        recoveryMessage = ""
    }
    
    /// Reset retry count for a specific recovery type
    func resetRetryCount(for recoveryId: String) {
        retryAttempts[recoveryId] = 0
    }
    
    /// Reset all retry counts
    func resetAllRetryCounts() {
        retryAttempts.removeAll()
    }
    
    // MARK: - Private Methods
    
    private func setupNotificationObservers() {
        // Listen for recovery requests
        NotificationCenter.default.publisher(for: .retryRecording)
            .sink { [weak self] _ in
                Task { @MainActor in
                    await self?.handleRetryRecording()
                }
            }
            .store(in: &cancellables)
        
        NotificationCenter.default.publisher(for: .audioDeviceReconnect)
            .sink { [weak self] _ in
                Task { @MainActor in
                    await self?.handleAudioDeviceReconnect()
                }
            }
            .store(in: &cancellables)
        
        NotificationCenter.default.publisher(for: .resetCaptureSession)
            .sink { [weak self] _ in
                Task { @MainActor in
                    await self?.handleResetCaptureSession()
                }
            }
            .store(in: &cancellables)
    }
    
    private func canAttemptRecovery(for recoveryId: String) -> Bool {
        let currentAttempts = retryAttempts[recoveryId] ?? 0
        return currentAttempts < maxRetryAttempts
    }
    
    private func incrementRetryCount(for recoveryId: String) {
        let currentAttempts = retryAttempts[recoveryId] ?? 0
        retryAttempts[recoveryId] = currentAttempts + 1
    }
    
    private func getAvailableDiskSpace(at url: URL) throws -> Int64 {
        let resourceValues = try url.resourceValues(forKeys: [.volumeAvailableCapacityKey])
        return resourceValues.volumeAvailableCapacity ?? 0
    }
    
    private func getFileSize(at url: URL) throws -> Int64 {
        let resourceValues = try url.resourceValues(forKeys: [.fileSizeKey])
        return Int64(resourceValues.fileSize ?? 0)
    }
    
    private func cleanupTemporaryFiles() {
        let tempDirectory = FileManager.default.temporaryDirectory
        
        do {
            let tempFiles = try FileManager.default.contentsOfDirectory(
                at: tempDirectory,
                includingPropertiesForKeys: [.fileSizeKey, .creationDateKey]
            )
            
            for file in tempFiles {
                // Remove old temporary files (older than 1 hour)
                if let creationDate = try? file.resourceValues(forKeys: [.creationDateKey]).creationDate,
                   Date().timeIntervalSince(creationDate) > 3600 {
                    try? FileManager.default.removeItem(at: file)
                }
            }
        } catch {
            logger.logError(AppError.from(error, context: .fileSystem), context: .fileSystem)
        }
    }
    
    private func handleRetryRecording() async {
        // This would be implemented to retry the last recording operation
        logger.logInfo("Retry recording requested")
    }
    
    private func handleAudioDeviceReconnect() async {
        // This would be implemented to attempt audio device reconnection
        logger.logInfo("Audio device reconnect requested")
    }
    
    private func handleResetCaptureSession() async {
        // This would be implemented to reset the capture session
        logger.logInfo("Capture session reset requested")
    }
}

// MARK: - Recovery Status

/// Status of a recovery operation
enum RecoveryStatus {
    case idle
    case inProgress(String)
    case succeeded(String)
    case failed(String)
    
    var isActive: Bool {
        if case .inProgress = self {
            return true
        }
        return false
    }
    
    var message: String {
        switch self {
        case .idle:
            return ""
        case .inProgress(let message):
            return message
        case .succeeded(let message):
            return message
        case .failed(let message):
            return message
        }
    }
}