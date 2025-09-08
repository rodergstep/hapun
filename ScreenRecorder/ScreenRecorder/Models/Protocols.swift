import Foundation
import CoreGraphics

// MARK: - Recording Engine Protocol
@MainActor
protocol RecordingEngineProtocol: ObservableObject {
    var isRecording: Bool { get }
    var isPaused: Bool { get }
    var currentSession: RecordingSession? { get }
    var recordingDelegate: RecordingEngineDelegate? { get set }
    
    func startRecording(configuration: RecordingConfiguration) async throws
    func stopRecording() async throws
    func pauseRecording() async throws
    func resumeRecording() async throws
}

// MARK: - Recording Engine Delegate
protocol RecordingEngineDelegate: AnyObject {
    func recordingDidStart(_ session: RecordingSession)
    func recordingDidStop(_ session: RecordingSession)
    func recordingDidPause(_ session: RecordingSession)
    func recordingDidResume(_ session: RecordingSession)
    func recordingDidFail(_ error: RecordingError)
    func recordingDidUpdateDuration(_ duration: TimeInterval)
}

// MARK: - Audio Manager Protocol
@MainActor
protocol AudioManagerProtocol: ObservableObject {
    var audioLevels: AudioLevels { get }
    var availableDevices: [AudioDevice] { get }
    var isMonitoring: Bool { get }
    
    func configureAudioSources(systemAudio: Bool, microphone: Bool) throws
    func getAvailableAudioDevices() -> [AudioDevice]
    func setMicrophoneDevice(_ device: AudioDevice) throws
    func startMonitoring()
    func stopMonitoring()
}

// MARK: - Permissions Manager Protocol
@MainActor
protocol PermissionsManagerProtocol: ObservableObject {
    var screenRecordingPermissionStatus: PermissionStatus { get }
    var microphonePermissionStatus: PermissionStatus { get }
    
    func requestScreenRecordingPermission() async -> Bool
    func requestMicrophonePermission() async -> Bool
    nonisolated func checkScreenRecordingPermission() -> Bool
    nonisolated func checkMicrophonePermission() -> Bool
    nonisolated func openSystemPreferences(for permission: PermissionType)
}

// MARK: - Export Manager Protocol
@MainActor
protocol ExportManagerProtocol: ObservableObject {
    var isExporting: Bool { get }
    var exportProgress: Double { get }
    
    func exportRecording(
        from inputURL: URL,
        to outputURL: URL,
        format: VideoFormat,
        quality: VideoQuality
    ) async throws
    
    func cancelExport()
}

// MARK: - Settings Manager Protocol
protocol SettingsManagerProtocol: ObservableObject {
    var defaultConfiguration: RecordingConfiguration { get set }
    var recentSessions: [RecordingSession] { get }
    var keyboardShortcuts: KeyboardShortcuts { get set }
    
    func saveConfiguration(_ configuration: RecordingConfiguration)
    func loadConfiguration() -> RecordingConfiguration
    func addRecentSession(_ session: RecordingSession)
    func clearRecentSessions()
    func saveKeyboardShortcuts(_ shortcuts: KeyboardShortcuts)
    func loadKeyboardShortcuts() -> KeyboardShortcuts
}

// MARK: - Hotkey Manager Protocol
protocol HotkeyManagerProtocol: ObservableObject {
    var isEnabled: Bool { get set }
    var shortcuts: KeyboardShortcuts { get set }
    var delegate: HotkeyManagerDelegate? { get set }
    
    func registerHotkeys() throws
    func unregisterHotkeys()
    func updateShortcut(for action: HotkeyAction, shortcut: KeyboardShortcut) throws
}

// MARK: - Hotkey Manager Delegate
protocol HotkeyManagerDelegate: AnyObject {
    func hotkeyPressed(_ action: HotkeyAction)
}

// MARK: - Supporting Types

// MARK: - Permission Status
enum PermissionStatus {
    case notDetermined
    case denied
    case authorized
    case restricted
    
    var isAuthorized: Bool {
        return self == .authorized
    }
}

// MARK: - Permission Type
enum PermissionType {
    case screenRecording
    case microphone
    
    var systemPreferencesPane: String {
        switch self {
        case .screenRecording:
            return "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture"
        case .microphone:
            return "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone"
        }
    }
}

// MARK: - Recording Error
enum RecordingError: LocalizedError {
    case permissionDenied(PermissionType)
    case configurationInvalid(String)
    case captureSessionFailed(String)
    case audioSetupFailed(String)
    case exportFailed(String)
    case fileSystemError(String)
    case unknownError(String)
    
    var errorDescription: String? {
        switch self {
        case .permissionDenied(let type):
            return "Permission denied for \(type). Please grant access in System Preferences."
        case .configurationInvalid(let message):
            return "Invalid configuration: \(message)"
        case .captureSessionFailed(let message):
            return "Screen capture failed: \(message)"
        case .audioSetupFailed(let message):
            return "Audio setup failed: \(message)"
        case .exportFailed(let message):
            return "Export failed: \(message)"
        case .fileSystemError(let message):
            return "File system error: \(message)"
        case .unknownError(let message):
            return "Unknown error: \(message)"
        }
    }
    
    var recoverySuggestion: String? {
        switch self {
        case .permissionDenied:
            return "Open System Preferences and grant the required permissions."
        case .configurationInvalid:
            return "Check your recording settings and try again."
        case .captureSessionFailed:
            return "Try restarting the application or selecting a different capture area."
        case .audioSetupFailed:
            return "Check your audio device connections and settings."
        case .exportFailed:
            return "Ensure you have enough disk space and try a different export location."
        case .fileSystemError:
            return "Check file permissions and available disk space."
        case .unknownError:
            return "Try restarting the application."
        }
    }
}

// MARK: - Keyboard Shortcuts
struct KeyboardShortcuts: Codable, Equatable {
    var startRecording: KeyboardShortcut
    var stopRecording: KeyboardShortcut
    var pauseResume: KeyboardShortcut
    
    init(
        startRecording: KeyboardShortcut = KeyboardShortcut(key: .r, modifiers: [.command, .shift]),
        stopRecording: KeyboardShortcut = KeyboardShortcut(key: .s, modifiers: [.command, .shift]),
        pauseResume: KeyboardShortcut = KeyboardShortcut(key: .p, modifiers: [.command, .shift])
    ) {
        self.startRecording = startRecording
        self.stopRecording = stopRecording
        self.pauseResume = pauseResume
    }
}

// MARK: - Keyboard Shortcut
struct KeyboardShortcut: Codable, Equatable {
    let key: KeyCode
    let modifiers: Set<ModifierKey>
    
    var displayString: String {
        let modifierStrings = modifiers.sorted { $0.rawValue < $1.rawValue }.map { $0.symbol }
        return (modifierStrings + [key.displayString]).joined()
    }
}

// MARK: - Hotkey Action
enum HotkeyAction: String, CaseIterable {
    case startRecording = "start"
    case stopRecording = "stop"
    case pauseResume = "pauseResume"
    
    var displayName: String {
        switch self {
        case .startRecording:
            return "Start Recording"
        case .stopRecording:
            return "Stop Recording"
        case .pauseResume:
            return "Pause/Resume"
        }
    }
}

// MARK: - Key Code
enum KeyCode: String, Codable, CaseIterable {
    case a, b, c, d, e, f, g, h, i, j, k, l, m, n, o, p, q, r, s, t, u, v, w, x, y, z
    case zero = "0", one = "1", two = "2", three = "3", four = "4"
    case five = "5", six = "6", seven = "7", eight = "8", nine = "9"
    case f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12
    case space, enter, escape, tab, delete, backspace
    case up, down, left, right
    
    var displayString: String {
        switch self {
        case .space:
            return "Space"
        case .enter:
            return "⏎"
        case .escape:
            return "⎋"
        case .tab:
            return "⇥"
        case .delete:
            return "⌦"
        case .backspace:
            return "⌫"
        case .up:
            return "↑"
        case .down:
            return "↓"
        case .left:
            return "←"
        case .right:
            return "→"
        case .f1, .f2, .f3, .f4, .f5, .f6, .f7, .f8, .f9, .f10, .f11, .f12:
            return rawValue.uppercased()
        default:
            return rawValue.uppercased()
        }
    }
    
    var carbonKeyCode: UInt32 {
        // Carbon key codes for global hotkey registration
        switch self {
        case .a: return 0x00
        case .b: return 0x0B
        case .c: return 0x08
        case .d: return 0x02
        case .e: return 0x0E
        case .f: return 0x03
        case .g: return 0x05
        case .h: return 0x04
        case .i: return 0x22
        case .j: return 0x26
        case .k: return 0x28
        case .l: return 0x25
        case .m: return 0x2E
        case .n: return 0x2D
        case .o: return 0x1F
        case .p: return 0x23
        case .q: return 0x0C
        case .r: return 0x0F
        case .s: return 0x01
        case .t: return 0x11
        case .u: return 0x20
        case .v: return 0x09
        case .w: return 0x0D
        case .x: return 0x07
        case .y: return 0x10
        case .z: return 0x06
        case .zero: return 0x1D
        case .one: return 0x12
        case .two: return 0x13
        case .three: return 0x14
        case .four: return 0x15
        case .five: return 0x17
        case .six: return 0x16
        case .seven: return 0x1A
        case .eight: return 0x1C
        case .nine: return 0x19
        case .f1: return 0x7A
        case .f2: return 0x78
        case .f3: return 0x63
        case .f4: return 0x76
        case .f5: return 0x60
        case .f6: return 0x61
        case .f7: return 0x62
        case .f8: return 0x64
        case .f9: return 0x65
        case .f10: return 0x6D
        case .f11: return 0x67
        case .f12: return 0x6F
        case .space: return 0x31
        case .enter: return 0x24
        case .escape: return 0x35
        case .tab: return 0x30
        case .delete: return 0x75
        case .backspace: return 0x33
        case .up: return 0x7E
        case .down: return 0x7D
        case .left: return 0x7B
        case .right: return 0x7C
        }
    }
}

// MARK: - Modifier Key
enum ModifierKey: String, Codable, CaseIterable {
    case command = "cmd"
    case option = "opt"
    case control = "ctrl"
    case shift = "shift"
    
    var symbol: String {
        switch self {
        case .command:
            return "⌘"
        case .option:
            return "⌥"
        case .control:
            return "⌃"
        case .shift:
            return "⇧"
        }
    }
    
    var carbonModifier: UInt32 {
        switch self {
        case .command:
            return 0x0100 // cmdKey
        case .option:
            return 0x0800 // optionKey
        case .control:
            return 0x1000 // controlKey
        case .shift:
            return 0x0200 // shiftKey
        }
    }
}