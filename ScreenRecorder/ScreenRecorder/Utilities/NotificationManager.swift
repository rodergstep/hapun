import Foundation
import UserNotifications
import AppKit

/// Manages user notifications for recording completion, errors, and system events
@MainActor
class NotificationManager: NSObject, ObservableObject {
    
    // MARK: - Singleton
    static let shared = NotificationManager()
    
    // MARK: - Private Properties
    private let notificationCenter = UNUserNotificationCenter.current()
    private var isAuthorized = false
    
    // MARK: - Initialization
    override init() {
        super.init()
        setupNotifications()
    }
    
    // MARK: - Public Methods
    
    /// Request notification permissions from the user
    func requestPermissions() async -> Bool {
        do {
            let granted = try await notificationCenter.requestAuthorization(options: [.alert, .sound, .badge])
            isAuthorized = granted
            return granted
        } catch {
            Logger.shared.logError(AppError.from(error, context: .general), context: .general)
            return false
        }
    }
    
    /// Alias for requestPermissions for compatibility
    func requestNotificationPermission() async -> Bool {
        return await requestPermissions()
    }
    
    /// Setup notification categories (called during app initialization)
    func setupNotificationCategories() {
        registerNotificationCategories()
    }
    
    /// Show notification when recording starts
    func showRecordingStartedNotification() {
        guard isAuthorized else { return }
        
        let content = UNMutableNotificationContent()
        content.title = "Recording Started"
        content.body = "Screen recording is now in progress"
        content.sound = UNNotificationSound.default
        content.categoryIdentifier = NotificationCategory.recording.rawValue
        
        scheduleNotification(content: content, identifier: "recording_started")
    }
    
    /// Show notification when recording completes successfully
    func showRecordingCompletedNotification(session: RecordingSession) {
        guard isAuthorized else { return }
        
        let content = UNMutableNotificationContent()
        content.title = "Recording Completed"
        
        let duration = session.duration
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = [.minute, .second]
        formatter.unitsStyle = .abbreviated
        let durationString = formatter.string(from: duration) ?? "\(Int(duration))s"
        
        content.body = "Recording saved successfully (\(durationString))"
        content.sound = UNNotificationSound.default
        content.categoryIdentifier = NotificationCategory.recordingComplete.rawValue
        
        // Add action to reveal file in Finder
        if let outputURL = session.outputURL {
            content.userInfo = ["outputURL": outputURL.path]
        }
        
        scheduleNotification(content: content, identifier: "recording_completed_\(session.id)")
    }
    
    /// Show notification when recording is paused
    func showRecordingPausedNotification() {
        guard isAuthorized else { return }
        
        let content = UNMutableNotificationContent()
        content.title = "Recording Paused"
        content.body = "Screen recording has been paused"
        content.sound = UNNotificationSound.default
        content.categoryIdentifier = NotificationCategory.recording.rawValue
        
        scheduleNotification(content: content, identifier: "recording_paused")
    }
    
    /// Show notification when recording is resumed
    func showRecordingResumedNotification() {
        guard isAuthorized else { return }
        
        let content = UNMutableNotificationContent()
        content.title = "Recording Resumed"
        content.body = "Screen recording has been resumed"
        content.sound = UNNotificationSound.default
        content.categoryIdentifier = NotificationCategory.recording.rawValue
        
        scheduleNotification(content: content, identifier: "recording_resumed")
    }
    
    /// Show error notification
    func showErrorNotification(_ error: AppError) {
        guard isAuthorized else { return }
        
        let content = UNMutableNotificationContent()
        content.title = error.title
        content.body = error.localizedDescription ?? "An error occurred"
        content.sound = UNNotificationSound.default
        content.categoryIdentifier = NotificationCategory.error.rawValue
        
        // Add error context to user info
        content.userInfo = [
            "errorType": String(describing: error),
            "severity": error.severity.rawValue
        ]
        
        scheduleNotification(content: content, identifier: "error_\(UUID().uuidString)")
    }
    
    /// Show export completion notification
    func showExportCompletedNotification(outputURL: URL, fileSize: Int64) {
        guard isAuthorized else { return }
        
        let content = UNMutableNotificationContent()
        content.title = "Export Completed"
        
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useMB, .useGB]
        formatter.countStyle = .file
        let sizeString = formatter.string(fromByteCount: fileSize)
        
        content.body = "Video exported successfully (\(sizeString))"
        content.sound = UNNotificationSound.default
        content.categoryIdentifier = NotificationCategory.exportComplete.rawValue
        content.userInfo = ["outputURL": outputURL.path]
        
        scheduleNotification(content: content, identifier: "export_completed_\(UUID().uuidString)")
    }
    
    /// Show permission required notification
    func showPermissionRequiredNotification(for permissionType: PermissionType) {
        guard isAuthorized else { return }
        
        let content = UNMutableNotificationContent()
        content.title = "Permission Required"
        content.body = "\(permissionType.displayName) permission is required to continue"
        content.sound = UNNotificationSound.default
        content.categoryIdentifier = NotificationCategory.permission.rawValue
        content.userInfo = ["permissionType": permissionType.rawValue]
        
        scheduleNotification(content: content, identifier: "permission_\(permissionType.rawValue)")
    }
    
    /// Show low disk space warning
    func showLowDiskSpaceNotification(availableSpace: Int64) {
        guard isAuthorized else { return }
        
        let content = UNMutableNotificationContent()
        content.title = "Low Disk Space"
        
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useMB, .useGB]
        formatter.countStyle = .file
        let spaceString = formatter.string(fromByteCount: availableSpace)
        
        content.body = "Only \(spaceString) available. Consider freeing up space."
        content.sound = UNNotificationSound.default
        content.categoryIdentifier = NotificationCategory.warning.rawValue
        
        scheduleNotification(content: content, identifier: "low_disk_space")
    }
    
    /// Show audio device disconnected notification
    func showAudioDeviceDisconnectedNotification(deviceName: String) {
        guard isAuthorized else { return }
        
        let content = UNMutableNotificationContent()
        content.title = "Audio Device Disconnected"
        content.body = "'\(deviceName)' was disconnected during recording"
        content.sound = UNNotificationSound.default
        content.categoryIdentifier = NotificationCategory.warning.rawValue
        
        scheduleNotification(content: content, identifier: "audio_device_disconnected")
    }
    
    /// Clear all pending notifications
    func clearAllNotifications() {
        notificationCenter.removeAllPendingNotificationRequests()
    }
    
    /// Clear notifications for a specific category
    func clearNotifications(for category: NotificationCategory) {
        notificationCenter.getPendingNotificationRequests { requests in
            let identifiersToRemove = requests
                .filter { $0.content.categoryIdentifier == category.rawValue }
                .map { $0.identifier }
            
            self.notificationCenter.removePendingNotificationRequests(withIdentifiers: identifiersToRemove)
        }
    }
    
    // MARK: - Private Methods
    
    private func setupNotifications() {
        notificationCenter.delegate = self
        
        // Register notification categories and actions
        registerNotificationCategories()
        
        // Check current authorization status
        Task {
            let settings = await notificationCenter.notificationSettings()
            isAuthorized = settings.authorizationStatus == .authorized
        }
    }
    
    private func registerNotificationCategories() {
        let categories: Set<UNNotificationCategory> = [
            // Recording category with pause/stop actions
            UNNotificationCategory(
                identifier: NotificationCategory.recording.rawValue,
                actions: [
                    UNNotificationAction(
                        identifier: NotificationAction.pauseRecording.rawValue,
                        title: "Pause",
                        options: []
                    ),
                    UNNotificationAction(
                        identifier: NotificationAction.stopRecording.rawValue,
                        title: "Stop",
                        options: [.destructive]
                    )
                ],
                intentIdentifiers: [],
                options: []
            ),
            
            // Recording complete category with reveal action
            UNNotificationCategory(
                identifier: NotificationCategory.recordingComplete.rawValue,
                actions: [
                    UNNotificationAction(
                        identifier: NotificationAction.revealInFinder.rawValue,
                        title: "Show in Finder",
                        options: [.foreground]
                    )
                ],
                intentIdentifiers: [],
                options: []
            ),
            
            // Export complete category with reveal action
            UNNotificationCategory(
                identifier: NotificationCategory.exportComplete.rawValue,
                actions: [
                    UNNotificationAction(
                        identifier: NotificationAction.revealInFinder.rawValue,
                        title: "Show in Finder",
                        options: [.foreground]
                    )
                ],
                intentIdentifiers: [],
                options: []
            ),
            
            // Error category with retry action
            UNNotificationCategory(
                identifier: NotificationCategory.error.rawValue,
                actions: [
                    UNNotificationAction(
                        identifier: NotificationAction.retry.rawValue,
                        title: "Retry",
                        options: [.foreground]
                    ),
                    UNNotificationAction(
                        identifier: NotificationAction.showDetails.rawValue,
                        title: "Show Details",
                        options: [.foreground]
                    )
                ],
                intentIdentifiers: [],
                options: []
            ),
            
            // Permission category with settings action
            UNNotificationCategory(
                identifier: NotificationCategory.permission.rawValue,
                actions: [
                    UNNotificationAction(
                        identifier: NotificationAction.openSettings.rawValue,
                        title: "Open Settings",
                        options: [.foreground]
                    )
                ],
                intentIdentifiers: [],
                options: []
            ),
            
            // Warning category
            UNNotificationCategory(
                identifier: NotificationCategory.warning.rawValue,
                actions: [],
                intentIdentifiers: [],
                options: []
            )
        ]
        
        notificationCenter.setNotificationCategories(categories)
    }
    
    private func scheduleNotification(content: UNMutableNotificationContent, identifier: String) {
        let request = UNNotificationRequest(
            identifier: identifier,
            content: content,
            trigger: nil // Immediate delivery
        )
        
        notificationCenter.add(request) { error in
            if let error = error {
                Logger.shared.logError(AppError.from(error, context: .general), context: .general)
            }
        }
    }
}

// MARK: - UNUserNotificationCenterDelegate
extension NotificationManager: UNUserNotificationCenterDelegate {
    
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        // Show notifications even when app is in foreground
        completionHandler([.alert, .sound, .badge])
    }
    
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        
        Task { @MainActor in
            await handleNotificationResponse(response)
            completionHandler()
        }
    }
    
    private func handleNotificationResponse(_ response: UNNotificationResponse) async {
        let actionIdentifier = response.actionIdentifier
        let userInfo = response.notification.request.content.userInfo
        
        switch actionIdentifier {
        case NotificationAction.pauseRecording.rawValue:
            NotificationCenter.default.post(name: .pauseRecording, object: nil)
            
        case NotificationAction.stopRecording.rawValue:
            NotificationCenter.default.post(name: .stopRecording, object: nil)
            
        case NotificationAction.revealInFinder.rawValue:
            if let urlPath = userInfo["outputURL"] as? String {
                let url = URL(fileURLWithPath: urlPath)
                NSWorkspace.shared.selectFile(url.path, inFileViewerRootedAtPath: url.deletingLastPathComponent().path)
            }
            
        case NotificationAction.retry.rawValue:
            NotificationCenter.default.post(name: .retryLastAction, object: nil)
            
        case NotificationAction.showDetails.rawValue:
            NotificationCenter.default.post(name: .showErrorDetails, object: userInfo)
            
        case NotificationAction.openSettings.rawValue:
            if let permissionType = userInfo["permissionType"] as? String,
               let permission = PermissionType(rawValue: permissionType) {
                if let url = URL(string: permission.systemPreferencesPane) {
                    NSWorkspace.shared.open(url)
                }
            }
            
        case UNNotificationDefaultActionIdentifier:
            // User tapped the notification itself
            NSApp.activate(ignoringOtherApps: true)
            
        default:
            break
        }
    }
}

// MARK: - Supporting Types

/// Notification categories for organizing different types of notifications
enum NotificationCategory: String, CaseIterable {
    case recording = "recording"
    case recordingComplete = "recording_complete"
    case exportComplete = "export_complete"
    case error = "error"
    case permission = "permission"
    case warning = "warning"
}

/// Notification actions that users can take
enum NotificationAction: String, CaseIterable {
    case pauseRecording = "pause_recording"
    case stopRecording = "stop_recording"
    case revealInFinder = "reveal_in_finder"
    case retry = "retry"
    case showDetails = "show_details"
    case openSettings = "open_settings"
}

// MARK: - Additional Notification Names

extension Notification.Name {
    static let pauseRecording = Notification.Name("pauseRecording")
    static let stopRecording = Notification.Name("stopRecording")
    static let retryLastAction = Notification.Name("retryLastAction")
    static let showErrorDetails = Notification.Name("showErrorDetails")
}