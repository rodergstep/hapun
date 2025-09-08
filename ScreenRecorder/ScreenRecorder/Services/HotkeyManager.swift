import Foundation
import Carbon
import Combine

@MainActor
class HotkeyManager: ObservableObject, HotkeyManagerProtocol {
    
    // MARK: - Published Properties
    @Published var isEnabled: Bool = true {
        didSet {
            if isEnabled {
                try? registerHotkeys()
            } else {
                unregisterHotkeys()
            }
        }
    }
    
    @Published var shortcuts: KeyboardShortcuts = KeyboardShortcuts() {
        didSet {
            if isEnabled {
                unregisterHotkeys()
                try? registerHotkeys()
            }
        }
    }
    
    // MARK: - Properties
    weak var delegate: HotkeyManagerDelegate?
    
    // MARK: - Private Properties
    private var registeredHotkeys: [HotkeyAction: EventHotKeyRef] = [:]
    private var hotkeyEventHandler: EventHandlerRef?
    private static var sharedInstance: HotkeyManager?
    
    // MARK: - Initialization
    override init() {
        super.init()
        Self.sharedInstance = self
        setupEventHandler()
    }
    
    deinit {
        unregisterHotkeys()
        removeEventHandler()
        Self.sharedInstance = nil
    }
    
    // MARK: - Public Methods
    
    func registerHotkeys() throws {
        guard isEnabled else { return }
        
        // Unregister existing hotkeys first
        unregisterHotkeys()
        
        // Register each hotkey
        try registerHotkey(for: .startRecording, shortcut: shortcuts.startRecording)
        try registerHotkey(for: .stopRecording, shortcut: shortcuts.stopRecording)
        try registerHotkey(for: .pauseResume, shortcut: shortcuts.pauseResume)
    }
    
    func unregisterHotkeys() {
        for (_, hotkeyRef) in registeredHotkeys {
            UnregisterEventHotKey(hotkeyRef)
        }
        registeredHotkeys.removeAll()
    }
    
    func updateShortcut(for action: HotkeyAction, shortcut: KeyboardShortcut) throws {
        // Check for conflicts with existing shortcuts
        try validateShortcutConflict(shortcut, excluding: action)
        
        // Update the shortcuts
        var newShortcuts = shortcuts
        switch action {
        case .startRecording:
            newShortcuts.startRecording = shortcut
        case .stopRecording:
            newShortcuts.stopRecording = shortcut
        case .pauseResume:
            newShortcuts.pauseResume = shortcut
        }
        
        shortcuts = newShortcuts
    }
    
    // MARK: - Private Methods
    
    private func setupEventHandler() {
        let eventSpec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: OSType(kEventHotKeyPressed))
        
        let callback: EventHandlerProcPtr = { (nextHandler, theEvent, userData) -> OSStatus in
            return HotkeyManager.handleHotkeyEvent(nextHandler, theEvent, userData)
        }
        
        InstallEventHandler(
            GetApplicationEventTarget(),
            callback,
            1,
            &eventSpec,
            nil,
            &hotkeyEventHandler
        )
    }
    
    private func removeEventHandler() {
        if let handler = hotkeyEventHandler {
            RemoveEventHandler(handler)
            hotkeyEventHandler = nil
        }
    }
    
    private func registerHotkey(for action: HotkeyAction, shortcut: KeyboardShortcut) throws {
        let hotkeyID = EventHotKeyID(signature: OSType(fourCharCode: "SCRN"), id: UInt32(action.hashValue))
        
        // Convert modifiers to Carbon format
        let carbonModifiers = shortcut.modifiers.reduce(0) { result, modifier in
            return result | modifier.carbonModifier
        }
        
        var hotkeyRef: EventHotKeyRef?
        let status = RegisterEventHotKey(
            shortcut.key.carbonKeyCode,
            carbonModifiers,
            hotkeyID,
            GetApplicationEventTarget(),
            0,
            &hotkeyRef
        )
        
        guard status == noErr, let hotkey = hotkeyRef else {
            throw HotkeyError.registrationFailed(action, status)
        }
        
        registeredHotkeys[action] = hotkey
    }
    
    private func validateShortcutConflict(_ shortcut: KeyboardShortcut, excluding action: HotkeyAction) throws {
        let currentShortcuts = [
            (HotkeyAction.startRecording, shortcuts.startRecording),
            (HotkeyAction.stopRecording, shortcuts.stopRecording),
            (HotkeyAction.pauseResume, shortcuts.pauseResume)
        ]
        
        for (existingAction, existingShortcut) in currentShortcuts {
            if existingAction != action && existingShortcut == shortcut {
                throw HotkeyError.conflictDetected(shortcut, existingAction)
            }
        }
    }
    
    // MARK: - Static Event Handler
    
    private static func handleHotkeyEvent(
        _ nextHandler: EventHandlerCallRef?,
        _ theEvent: EventRef?,
        _ userData: UnsafeMutableRawPointer?
    ) -> OSStatus {
        
        guard let event = theEvent else { return eventNotHandledErr }
        
        var hotkeyID = EventHotKeyID()
        let status = GetEventParameter(
            event,
            EventParamName(kEventParamDirectObject),
            EventParamType(typeEventHotKeyID),
            nil,
            MemoryLayout<EventHotKeyID>.size,
            nil,
            &hotkeyID
        )
        
        guard status == noErr else { return status }
        
        // Find the action based on the hotkey ID
        let actionHash = Int(hotkeyID.id)
        guard let action = HotkeyAction.allCases.first(where: { $0.hashValue == actionHash }) else {
            return eventNotHandledErr
        }
        
        // Notify the delegate on the main thread
        DispatchQueue.main.async {
            Self.sharedInstance?.delegate?.hotkeyPressed(action)
        }
        
        return noErr
    }
}

// MARK: - Hotkey Error
enum HotkeyError: LocalizedError {
    case registrationFailed(HotkeyAction, OSStatus)
    case conflictDetected(KeyboardShortcut, HotkeyAction)
    case invalidShortcut(String)
    
    var errorDescription: String? {
        switch self {
        case .registrationFailed(let action, let status):
            return "Failed to register hotkey for \(action.displayName). Error code: \(status)"
        case .conflictDetected(let shortcut, let existingAction):
            return "Shortcut \(shortcut.displayString) conflicts with existing shortcut for \(existingAction.displayName)"
        case .invalidShortcut(let reason):
            return "Invalid shortcut: \(reason)"
        }
    }
    
    var recoverySuggestion: String? {
        switch self {
        case .registrationFailed:
            return "Try using a different key combination or restart the application."
        case .conflictDetected:
            return "Please choose a different key combination."
        case .invalidShortcut:
            return "Please select a valid key combination."
        }
    }
}

// MARK: - Helper Extensions
private extension String {
    func fourCharCode() -> FourCharCode {
        let chars = Array(self.prefix(4).padding(toLength: 4, withPad: " ", startingAt: 0))
        return chars.reduce(0) { result, char in
            return result << 8 + FourCharCode(char.asciiValue ?? 0)
        }
    }
}