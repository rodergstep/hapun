import XCTest
@testable import ScreenRecorder

@MainActor
final class HotkeyManagerTests: XCTestCase {
    
    var hotkeyManager: HotkeyManager!
    var mockDelegate: MockHotkeyManagerDelegate!
    
    override func setUp() async throws {
        try await super.setUp()
        hotkeyManager = HotkeyManager()
        mockDelegate = MockHotkeyManagerDelegate()
        hotkeyManager.delegate = mockDelegate
    }
    
    override func tearDown() async throws {
        hotkeyManager.unregisterHotkeys()
        hotkeyManager = nil
        mockDelegate = nil
        try await super.tearDown()
    }
    
    // MARK: - Initialization Tests
    
    func testInitialization() {
        XCTAssertTrue(hotkeyManager.isEnabled)
        XCTAssertEqual(hotkeyManager.shortcuts.startRecording.key, .r)
        XCTAssertEqual(hotkeyManager.shortcuts.stopRecording.key, .s)
        XCTAssertEqual(hotkeyManager.shortcuts.pauseResume.key, .p)
    }
    
    // MARK: - Hotkey Registration Tests
    
    func testRegisterHotkeys() throws {
        // Given
        hotkeyManager.isEnabled = true
        
        // When
        try hotkeyManager.registerHotkeys()
        
        // Then - No exception should be thrown
        XCTAssertTrue(hotkeyManager.isEnabled)
    }
    
    func testUnregisterHotkeys() throws {
        // Given
        try hotkeyManager.registerHotkeys()
        
        // When
        hotkeyManager.unregisterHotkeys()
        
        // Then - Should complete without error
        XCTAssertTrue(true) // If we reach here, unregistration succeeded
    }
    
    func testRegisterHotkeysWhenDisabled() throws {
        // Given
        hotkeyManager.isEnabled = false
        
        // When
        try hotkeyManager.registerHotkeys()
        
        // Then - Should not register hotkeys when disabled
        XCTAssertFalse(hotkeyManager.isEnabled)
    }
    
    // MARK: - Shortcut Update Tests
    
    func testUpdateShortcut() throws {
        // Given
        let newShortcut = KeyboardShortcut(key: .f1, modifiers: [.command])
        
        // When
        try hotkeyManager.updateShortcut(for: .startRecording, shortcut: newShortcut)
        
        // Then
        XCTAssertEqual(hotkeyManager.shortcuts.startRecording, newShortcut)
    }
    
    func testUpdateShortcutConflictDetection() {
        // Given
        let conflictingShortcut = hotkeyManager.shortcuts.stopRecording
        
        // When & Then
        XCTAssertThrowsError(try hotkeyManager.updateShortcut(for: .startRecording, shortcut: conflictingShortcut)) { error in
            if case HotkeyError.conflictDetected(let shortcut, let action) = error {
                XCTAssertEqual(shortcut, conflictingShortcut)
                XCTAssertEqual(action, .stopRecording)
            } else {
                XCTFail("Expected conflictDetected error, got \(error)")
            }
        }
    }
    
    func testUpdateShortcutSameAction() throws {
        // Given
        let newShortcut = KeyboardShortcut(key: .f2, modifiers: [.command, .shift])
        
        // When - Updating the same action should not conflict with itself
        try hotkeyManager.updateShortcut(for: .startRecording, shortcut: newShortcut)
        
        // Then
        XCTAssertEqual(hotkeyManager.shortcuts.startRecording, newShortcut)
    }
    
    // MARK: - Enable/Disable Tests
    
    func testEnableDisableHotkeys() throws {
        // Given
        hotkeyManager.isEnabled = true
        try hotkeyManager.registerHotkeys()
        
        // When
        hotkeyManager.isEnabled = false
        
        // Then
        XCTAssertFalse(hotkeyManager.isEnabled)
        
        // When
        hotkeyManager.isEnabled = true
        
        // Then
        XCTAssertTrue(hotkeyManager.isEnabled)
    }
    
    // MARK: - Keyboard Shortcut Tests
    
    func testKeyboardShortcutEquality() {
        let shortcut1 = KeyboardShortcut(key: .r, modifiers: [.command, .shift])
        let shortcut2 = KeyboardShortcut(key: .r, modifiers: [.command, .shift])
        let shortcut3 = KeyboardShortcut(key: .s, modifiers: [.command, .shift])
        
        XCTAssertEqual(shortcut1, shortcut2)
        XCTAssertNotEqual(shortcut1, shortcut3)
    }
    
    func testKeyboardShortcutDisplayString() {
        let shortcut = KeyboardShortcut(key: .r, modifiers: [.command, .shift])
        let expectedDisplay = "⌘⇧R"
        
        XCTAssertEqual(shortcut.displayString, expectedDisplay)
    }
    
    func testKeyboardShortcutDisplayStringMultipleModifiers() {
        let shortcut = KeyboardShortcut(key: .f1, modifiers: [.command, .option, .control, .shift])
        let expectedDisplay = "⌘⌥⌃⇧F1"
        
        XCTAssertEqual(shortcut.displayString, expectedDisplay)
    }
    
    // MARK: - Key Code Tests
    
    func testKeyCodeCarbonMapping() {
        XCTAssertEqual(KeyCode.r.carbonKeyCode, 0x0F)
        XCTAssertEqual(KeyCode.s.carbonKeyCode, 0x01)
        XCTAssertEqual(KeyCode.p.carbonKeyCode, 0x23)
        XCTAssertEqual(KeyCode.f1.carbonKeyCode, 0x7A)
        XCTAssertEqual(KeyCode.space.carbonKeyCode, 0x31)
    }
    
    func testKeyCodeDisplayString() {
        XCTAssertEqual(KeyCode.r.displayString, "R")
        XCTAssertEqual(KeyCode.f1.displayString, "F1")
        XCTAssertEqual(KeyCode.space.displayString, "Space")
        XCTAssertEqual(KeyCode.enter.displayString, "⏎")
        XCTAssertEqual(KeyCode.escape.displayString, "⎋")
    }
    
    // MARK: - Modifier Key Tests
    
    func testModifierKeyCarbonMapping() {
        XCTAssertEqual(ModifierKey.command.carbonModifier, 0x0100)
        XCTAssertEqual(ModifierKey.option.carbonModifier, 0x0800)
        XCTAssertEqual(ModifierKey.control.carbonModifier, 0x1000)
        XCTAssertEqual(ModifierKey.shift.carbonModifier, 0x0200)
    }
    
    func testModifierKeySymbols() {
        XCTAssertEqual(ModifierKey.command.symbol, "⌘")
        XCTAssertEqual(ModifierKey.option.symbol, "⌥")
        XCTAssertEqual(ModifierKey.control.symbol, "⌃")
        XCTAssertEqual(ModifierKey.shift.symbol, "⇧")
    }
    
    // MARK: - Hotkey Action Tests
    
    func testHotkeyActionDisplayNames() {
        XCTAssertEqual(HotkeyAction.startRecording.displayName, "Start Recording")
        XCTAssertEqual(HotkeyAction.stopRecording.displayName, "Stop Recording")
        XCTAssertEqual(HotkeyAction.pauseResume.displayName, "Pause/Resume")
    }
    
    // MARK: - Error Tests
    
    func testHotkeyErrorDescriptions() {
        let registrationError = HotkeyError.registrationFailed(.startRecording, -1)
        XCTAssertTrue(registrationError.localizedDescription.contains("Start Recording"))
        
        let conflictError = HotkeyError.conflictDetected(
            KeyboardShortcut(key: .r, modifiers: [.command]),
            .stopRecording
        )
        XCTAssertTrue(conflictError.localizedDescription.contains("conflicts"))
        
        let invalidError = HotkeyError.invalidShortcut("Test reason")
        XCTAssertTrue(invalidError.localizedDescription.contains("Invalid shortcut"))
    }
    
    // MARK: - Integration Tests
    
    func testCompleteWorkflow() throws {
        // Given
        let customShortcuts = KeyboardShortcuts(
            startRecording: KeyboardShortcut(key: .f1, modifiers: [.command]),
            stopRecording: KeyboardShortcut(key: .f2, modifiers: [.command]),
            pauseResume: KeyboardShortcut(key: .f3, modifiers: [.command])
        )
        
        // When
        hotkeyManager.shortcuts = customShortcuts
        try hotkeyManager.registerHotkeys()
        
        // Then
        XCTAssertEqual(hotkeyManager.shortcuts, customShortcuts)
        XCTAssertTrue(hotkeyManager.isEnabled)
        
        // When
        hotkeyManager.unregisterHotkeys()
        
        // Then - Should complete without error
        XCTAssertTrue(true)
    }
}

// MARK: - Mock Delegate

class MockHotkeyManagerDelegate: HotkeyManagerDelegate {
    var pressedActions: [HotkeyAction] = []
    
    func hotkeyPressed(_ action: HotkeyAction) {
        pressedActions.append(action)
    }
    
    func reset() {
        pressedActions.removeAll()
    }
}