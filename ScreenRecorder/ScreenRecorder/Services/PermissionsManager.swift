import Foundation
import AVFoundation
import CoreGraphics
import AppKit

@MainActor
class PermissionsManager: ObservableObject, PermissionsManagerProtocol {
    
    // MARK: - Published Properties
    @Published private(set) var screenRecordingPermissionStatus: PermissionStatus = .notDetermined
    @Published private(set) var microphonePermissionStatus: PermissionStatus = .notDetermined
    
    // MARK: - Initialization
    init() {
        updatePermissionStatuses()
    }
    
    // MARK: - Public Methods
    
    func requestScreenRecordingPermission() async -> Bool {
        print("🔍 Checking screen recording permission...")
        
        // First check if we already have permission
        let currentPermission = CGPreflightScreenCaptureAccess()
        print("📋 Current screen recording permission: \(currentPermission)")
        
        if currentPermission {
            print("✅ Screen recording permission already granted")
            screenRecordingPermissionStatus = .authorized
            return true
        }
        
        print("❌ Screen recording permission not granted, requesting...")
        
        // Request permission
        let granted = CGRequestScreenCaptureAccess()
        print("📝 Permission request result: \(granted)")
        
        // Wait a moment for the system to update
        try? await Task.sleep(nanoseconds: 500_000_000) // 0.5 seconds
        
        // Check again after request
        let finalCheck = CGPreflightScreenCaptureAccess()
        print("🔄 Final permission check: \(finalCheck)")
        
        screenRecordingPermissionStatus = finalCheck ? .authorized : .denied
        return finalCheck
    }
    
    func requestMicrophonePermission() async -> Bool {
        return await withCheckedContinuation { continuation in
            // On macOS, we use AVCaptureDevice for microphone permissions
            switch AVCaptureDevice.authorizationStatus(for: .audio) {
            case .authorized:
                microphonePermissionStatus = .authorized
                continuation.resume(returning: true)
                
            case .denied, .restricted:
                microphonePermissionStatus = .denied
                continuation.resume(returning: false)
                
            case .notDetermined:
                AVCaptureDevice.requestAccess(for: .audio) { granted in
                    Task { @MainActor in
                        self.microphonePermissionStatus = granted ? .authorized : .denied
                        continuation.resume(returning: granted)
                    }
                }
                
            @unknown default:
                microphonePermissionStatus = .denied
                continuation.resume(returning: false)
            }
        }
    }
    
    nonisolated func checkScreenRecordingPermission() -> Bool {
        let hasPermission = CGPreflightScreenCaptureAccess()
        print("🔍 checkScreenRecordingPermission: \(hasPermission)")
        Task { @MainActor in
            screenRecordingPermissionStatus = hasPermission ? .authorized : .denied
        }
        return hasPermission
    }
    
    nonisolated func checkMicrophonePermission() -> Bool {
        let authStatus = AVCaptureDevice.authorizationStatus(for: .audio)
        let hasPermission = authStatus == .authorized
        
        Task { @MainActor in
            microphonePermissionStatus = switch authStatus {
            case .authorized: .authorized
            case .denied, .restricted: .denied
            case .notDetermined: .notDetermined
            @unknown default: .denied
            }
        }
        
        return hasPermission
    }
    
    nonisolated func openSystemPreferences(for permission: PermissionType) {
        guard let url = URL(string: permission.systemPreferencesPane) else {
            return
        }
        
        NSWorkspace.shared.open(url)
    }
    
    // MARK: - Private Methods
    
    private func updatePermissionStatuses() {
        _ = checkScreenRecordingPermission()
        _ = checkMicrophonePermission()
    }
}

// MARK: - Extensions
extension PermissionsManager {
    
    var allPermissionsGranted: Bool {
        return screenRecordingPermissionStatus.isAuthorized && microphonePermissionStatus.isAuthorized
    }
    
    var hasRequiredPermissions: Bool {
        return screenRecordingPermissionStatus.isAuthorized
    }
    
    func getPermissionStatusSummary() -> String {
        var summary: [String] = []
        
        if !screenRecordingPermissionStatus.isAuthorized {
            summary.append("Screen Recording permission required")
        }
        
        if !microphonePermissionStatus.isAuthorized {
            summary.append("Microphone permission required")
        }
        
        if summary.isEmpty {
            return "All permissions granted"
        }
        
        return summary.joined(separator: ", ")
    }
    
    func refreshPermissionStatuses() {
        updatePermissionStatuses()
    }
    
    func resetAndRequestPermissions() async -> Bool {
        print("🔄 Resetting and requesting permissions...")
        
        // Get app info for debugging
        let bundleId = Bundle.main.bundleIdentifier ?? "unknown"
        let appPath = Bundle.main.bundlePath
        print("📱 App Bundle ID: \(bundleId)")
        print("📁 App Path: \(appPath)")
        
        // Force refresh the permission status
        let currentStatus = CGPreflightScreenCaptureAccess()
        print("📊 Current status before reset: \(currentStatus)")
        
        if currentStatus {
            screenRecordingPermissionStatus = .authorized
            return true
        }
        
        // If we don't have permission, show an alert to guide the user
        await MainActor.run {
            let alert = NSAlert()
            alert.messageText = "Screen Recording Permission Issue"
            alert.informativeText = """
            The app has permission issues. This often happens with development builds.
            
            Bundle ID: \(bundleId)
            
            Try this:
            1. Go to System Settings > Privacy & Security > Screen Recording
            2. Remove "ScreenRecorder" from the list if it exists
            3. Restart this app
            4. Grant permission when prompted
            
            Or try the workaround: Disable and re-enable the permission.
            """
            alert.addButton(withTitle: "Open System Settings")
            alert.addButton(withTitle: "Try Workaround")
            alert.addButton(withTitle: "Cancel")
            
            let response = alert.runModal()
            if response == .alertFirstButtonReturn {
                self.openSystemPreferences(for: .screenRecording)
            } else if response == .alertSecondButtonReturn {
                // Try the workaround
                Task {
                    await self.tryPermissionWorkaround()
                }
            }
        }
        
        return false
    }
    
    private func tryPermissionWorkaround() async {
        print("🔧 Trying permission workaround...")
        
        // Sometimes just calling the request multiple times helps
        for i in 1...3 {
            print("🔄 Attempt \(i)/3")
            let result = CGRequestScreenCaptureAccess()
            print("📝 Request result: \(result)")
            
            if result {
                print("✅ Workaround successful!")
                await MainActor.run {
                    self.screenRecordingPermissionStatus = .authorized
                }
                return
            }
            
            // Wait between attempts
            try? await Task.sleep(nanoseconds: 1_000_000_000) // 1 second
        }
        
        print("❌ Workaround failed")
    }
}