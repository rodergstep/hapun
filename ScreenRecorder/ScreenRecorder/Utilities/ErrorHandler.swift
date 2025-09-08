import Foundation
import AppKit
import UserNotifications

/// Comprehensive error handling system for the Screen Recorder application
@MainActor
class ErrorHandler: ObservableObject {
    
    // MARK: - Published Properties
    @Published var currentError: AppError?
    @Published var showingErrorAlert = false
    @Published var errorHistory: [ErrorLogEntry] = []
    
    // MARK: - Private Properties
    private let logger = Logger.shared
    private let notificationManager = NotificationManager.shared
    private var retryAttempts: [String: Int] = [:]
    private let maxRetryAttempts = 3
    
    // MARK: - Singleton
    static let shared = ErrorHandler()
    
    private init() {
        setupNotifications()
    }
    
    // MARK: - Public Methods
    
    /// Handle an error with comprehensive logging and user feedback
    func handleError(_ error: Error, context: ErrorContext = .general, shouldShowAlert: Bool = true) {
        let appError = AppError.from(error, context: context)
        
        // Log the error
        logger.logError(appError, context: context)
        
        // Add to error history
        let logEntry = ErrorLogEntry(error: appError, context: context, timestamp: Date())
        errorHistory.append(logEntry)
        
        // Keep only last 100 errors
        if errorHistory.count > 100 {
            errorHistory.removeFirst()
        }
        
        // Show user notification for critical errors
        if appError.severity == .critical {
            notificationManager.showErrorNotification(appError)
        }
        
        // Show alert if requested
        if shouldShowAlert {
            currentError = appError
            showingErrorAlert = true
        }
        
        // Handle automatic recovery if applicable
        handleAutomaticRecovery(for: appError, context: context)
    }
    
    /// Handle permission denial with System Preferences deep links
    func handlePermissionDenial(_ permissionType: PermissionType) {
        let error = AppError.permissionDenied(permissionType)
        handleError(error, context: .permissions, shouldShowAlert: true)
    }
    
    /// Handle recording failure with retry mechanism
    func handleRecordingFailure(_ error: RecordingError, shouldRetry: Bool = true) -> Bool {
        let appError = AppError.recordingFailed(error)
        let context = ErrorContext.recording
        
        handleError(appError, context: context, shouldShowAlert: false)
        
        if shouldRetry && canRetry(for: context) {
            incrementRetryCount(for: context)
            return true
        }
        
        // Show alert if retry limit exceeded
        currentError = appError
        showingErrorAlert = true
        return false
    }
    
    /// Clear current error state
    func clearError() {
        currentError = nil
        showingErrorAlert = false
    }
    
    /// Reset retry count for a specific context
    func resetRetryCount(for context: ErrorContext) {
        retryAttempts[context.rawValue] = 0
    }
    
    /// Get user-friendly error message with recovery suggestions
    func getErrorMessage(for error: AppError) -> ErrorMessage {
        return ErrorMessage(
            title: error.title,
            message: error.localizedDescription,
            recoverySuggestion: error.recoverySuggestion,
            actions: getRecoveryActions(for: error)
        )
    }
    
    /// Export error logs for debugging
    func exportErrorLogs() -> URL? {
        do {
            let logsData = try JSONEncoder().encode(errorHistory)
            let tempURL = FileManager.default.temporaryDirectory
                .appendingPathComponent("ScreenRecorder_ErrorLogs_\(Date().timeIntervalSince1970).json")
            
            try logsData.write(to: tempURL)
            return tempURL
        } catch {
            logger.logError(AppError.from(error, context: .general), context: .general)
            return nil
        }
    }
    
    // MARK: - Private Methods
    
    private func setupNotifications() {
        // Request notification permissions
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, error in
            if let error = error {
                self.logger.logError(AppError.from(error, context: .general), context: .general)
            }
        }
    }
    
    private func handleAutomaticRecovery(for error: AppError, context: ErrorContext) {
        switch error {
        case .audioDeviceDisconnected:
            // Attempt to reconnect to default audio device
            Task {
                try? await Task.sleep(nanoseconds: 1_000_000_000) // Wait 1 second
                NotificationCenter.default.post(name: .audioDeviceReconnect, object: nil)
            }
            
        case .diskSpaceLow:
            // Attempt to clean up temporary files
            cleanupTemporaryFiles()
            
        case .recordingFailed(let recordingError):
            if case .captureSessionFailed = recordingError {
                // Reset capture session
                NotificationCenter.default.post(name: .resetCaptureSession, object: nil)
            }
            
        default:
            break
        }
    }
    
    private func canRetry(for context: ErrorContext) -> Bool {
        let currentAttempts = retryAttempts[context.rawValue] ?? 0
        return currentAttempts < maxRetryAttempts
    }
    
    private func incrementRetryCount(for context: ErrorContext) {
        let currentAttempts = retryAttempts[context.rawValue] ?? 0
        retryAttempts[context.rawValue] = currentAttempts + 1
    }
    
    private func getRecoveryActions(for error: AppError) -> [ErrorAction] {
        switch error {
        case .permissionDenied(let permissionType):
            return [
                ErrorAction(title: "Open System Preferences", style: .default) {
                    self.openSystemPreferences(for: permissionType)
                },
                ErrorAction(title: "Retry", style: .default) {
                    self.clearError()
                }
            ]
            
        case .recordingFailed:
            return [
                ErrorAction(title: "Retry Recording", style: .default) {
                    NotificationCenter.default.post(name: .retryRecording, object: nil)
                    self.clearError()
                },
                ErrorAction(title: "Change Settings", style: .default) {
                    NotificationCenter.default.post(name: .showSettings, object: nil)
                    self.clearError()
                }
            ]
            
        case .exportFailed:
            return [
                ErrorAction(title: "Choose Different Location", style: .default) {
                    NotificationCenter.default.post(name: .selectOutputLocation, object: nil)
                    self.clearError()
                },
                ErrorAction(title: "Retry Export", style: .default) {
                    NotificationCenter.default.post(name: .retryExport, object: nil)
                    self.clearError()
                }
            ]
            
        case .diskSpaceLow:
            return [
                ErrorAction(title: "Free Up Space", style: .default) {
                    NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Library/CoreServices/Applications/Storage Management.app"))
                    self.clearError()
                },
                ErrorAction(title: "Choose Different Location", style: .default) {
                    NotificationCenter.default.post(name: .selectOutputLocation, object: nil)
                    self.clearError()
                }
            ]
            
        default:
            return [
                ErrorAction(title: "OK", style: .default) {
                    self.clearError()
                }
            ]
        }
    }
    
    private func openSystemPreferences(for permissionType: PermissionType) {
        guard let url = URL(string: permissionType.systemPreferencesPane) else {
            return
        }
        NSWorkspace.shared.open(url)
    }
    
    private func cleanupTemporaryFiles() {
        let tempDirectory = FileManager.default.temporaryDirectory
        do {
            let tempFiles = try FileManager.default.contentsOfDirectory(at: tempDirectory, includingPropertiesForKeys: nil)
            for file in tempFiles {
                if file.pathExtension == "tmp" || file.lastPathComponent.contains("ScreenRecorder") {
                    try? FileManager.default.removeItem(at: file)
                }
            }
        } catch {
            logger.logError(AppError.from(error, context: .general), context: .general)
        }
    }
}

// MARK: - Supporting Types

/// Enhanced error types for the application
enum AppError: LocalizedError, Codable {
    case permissionDenied(PermissionType)
    case recordingFailed(RecordingError)
    case audioSetupFailed(String)
    case exportFailed(String)
    case fileSystemError(String)
    case networkError(String)
    case configurationError(String)
    case audioDeviceDisconnected(String)
    case diskSpaceLow(Int64) // Available bytes
    case unsupportedFormat(String)
    case systemResourcesUnavailable(String)
    case unknownError(String)
    
    var errorDescription: String? {
        switch self {
        case .permissionDenied(let type):
            return "Permission denied for \(type.displayName)"
        case .recordingFailed(let error):
            return "Recording failed: \(error.localizedDescription)"
        case .audioSetupFailed(let message):
            return "Audio setup failed: \(message)"
        case .exportFailed(let message):
            return "Export failed: \(message)"
        case .fileSystemError(let message):
            return "File system error: \(message)"
        case .networkError(let message):
            return "Network error: \(message)"
        case .configurationError(let message):
            return "Configuration error: \(message)"
        case .audioDeviceDisconnected(let device):
            return "Audio device '\(device)' was disconnected"
        case .diskSpaceLow(let availableBytes):
            let formatter = ByteCountFormatter()
            return "Low disk space: only \(formatter.string(fromByteCount: availableBytes)) available"
        case .unsupportedFormat(let format):
            return "Unsupported format: \(format)"
        case .systemResourcesUnavailable(let resource):
            return "System resource unavailable: \(resource)"
        case .unknownError(let message):
            return "Unknown error: \(message)"
        }
    }
    
    var recoverySuggestion: String? {
        switch self {
        case .permissionDenied:
            return "Open System Preferences and grant the required permissions to continue."
        case .recordingFailed:
            return "Try restarting the recording or changing your capture settings."
        case .audioSetupFailed:
            return "Check your audio device connections and try again."
        case .exportFailed:
            return "Ensure you have enough disk space and try a different export location."
        case .fileSystemError:
            return "Check file permissions and available disk space."
        case .networkError:
            return "Check your internet connection and try again."
        case .configurationError:
            return "Review your settings and ensure they are valid."
        case .audioDeviceDisconnected:
            return "Reconnect your audio device or select a different one."
        case .diskSpaceLow:
            return "Free up disk space or choose a different save location."
        case .unsupportedFormat:
            return "Choose a supported video format (MP4, MOV, or M4V)."
        case .systemResourcesUnavailable:
            return "Close other applications and try again."
        case .unknownError:
            return "Try restarting the application."
        }
    }
    
    var title: String {
        switch self {
        case .permissionDenied:
            return "Permission Required"
        case .recordingFailed:
            return "Recording Failed"
        case .audioSetupFailed:
            return "Audio Error"
        case .exportFailed:
            return "Export Failed"
        case .fileSystemError:
            return "File System Error"
        case .networkError:
            return "Network Error"
        case .configurationError:
            return "Configuration Error"
        case .audioDeviceDisconnected:
            return "Audio Device Disconnected"
        case .diskSpaceLow:
            return "Low Disk Space"
        case .unsupportedFormat:
            return "Unsupported Format"
        case .systemResourcesUnavailable:
            return "System Resources Unavailable"
        case .unknownError:
            return "Unknown Error"
        }
    }
    
    var severity: ErrorSeverity {
        switch self {
        case .permissionDenied, .recordingFailed, .diskSpaceLow:
            return .critical
        case .audioSetupFailed, .exportFailed, .audioDeviceDisconnected:
            return .high
        case .fileSystemError, .configurationError, .unsupportedFormat:
            return .medium
        case .networkError, .systemResourcesUnavailable:
            return .low
        case .unknownError:
            return .medium
        }
    }
    
    static func from(_ error: Error, context: ErrorContext) -> AppError {
        if let appError = error as? AppError {
            return appError
        }
        
        if let recordingError = error as? RecordingError {
            return .recordingFailed(recordingError)
        }
        
        // Map common system errors
        let nsError = error as NSError
        
        switch nsError.domain {
        case NSCocoaErrorDomain:
            if nsError.code == NSFileWriteFileExistsError {
                return .fileSystemError("File already exists")
            } else if nsError.code == NSFileWriteVolumeReadOnlyError {
                return .fileSystemError("Volume is read-only")
            } else if nsError.code == NSFileWriteOutOfSpaceError {
                return .diskSpaceLow(0)
            }
            return .fileSystemError(error.localizedDescription)
            
        case NSURLErrorDomain:
            return .networkError(error.localizedDescription)
            
        default:
            return .unknownError(error.localizedDescription)
        }
    }
}

/// Error severity levels
enum ErrorSeverity: String, Codable {
    case low
    case medium
    case high
    case critical
    
    var displayName: String {
        switch self {
        case .low: return "Low"
        case .medium: return "Medium"
        case .high: return "High"
        case .critical: return "Critical"
        }
    }
}

/// Error context for categorizing errors
enum ErrorContext: String, Codable, CaseIterable {
    case general
    case permissions
    case recording
    case audio
    case export
    case fileSystem
    case network
    case configuration
    case initialization
    
    var displayName: String {
        switch self {
        case .general: return "General"
        case .permissions: return "Permissions"
        case .recording: return "Recording"
        case .audio: return "Audio"
        case .export: return "Export"
        case .fileSystem: return "File System"
        case .network: return "Network"
        case .configuration: return "Configuration"
        case .initialization: return "Initialization"
        }
    }
}

/// Error log entry for debugging
struct ErrorLogEntry: Codable, Identifiable {
    let id = UUID()
    let error: AppError
    let context: ErrorContext
    let timestamp: Date
    let stackTrace: String?
    
    init(error: AppError, context: ErrorContext, timestamp: Date) {
        self.error = error
        self.context = context
        self.timestamp = timestamp
        self.stackTrace = Thread.callStackSymbols.joined(separator: "\n")
    }
}

/// Error message for UI display
struct ErrorMessage {
    let title: String
    let message: String
    let recoverySuggestion: String?
    let actions: [ErrorAction]
}

/// Error action for recovery
struct ErrorAction {
    let title: String
    let style: ActionStyle
    let handler: () -> Void
    
    enum ActionStyle {
        case `default`
        case destructive
        case cancel
    }
}

// MARK: - Extensions

extension PermissionType {
    var displayName: String {
        switch self {
        case .screenRecording:
            return "Screen Recording"
        case .microphone:
            return "Microphone"
        }
    }
}

// MARK: - Notification Names

extension Notification.Name {
    static let audioDeviceReconnect = Notification.Name("audioDeviceReconnect")
    static let resetCaptureSession = Notification.Name("resetCaptureSession")
    static let retryRecording = Notification.Name("retryRecording")
    static let showSettings = Notification.Name("showSettings")
    static let selectOutputLocation = Notification.Name("selectOutputLocation")
    static let retryExport = Notification.Name("retryExport")
}