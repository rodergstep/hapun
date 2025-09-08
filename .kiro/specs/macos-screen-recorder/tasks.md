# Implementation Plan

- [x] 1. Set up Xcode project and core structure

  - Create new macOS app project in Xcode with Swift and SwiftUI
  - Configure project settings, bundle identifier, and minimum deployment target (macOS 12.3)
  - Set up folder structure for Models, Views, ViewModels, Services, and Utilities
  - Add ScreenCaptureKit and AVFoundation framework dependencies
  - _Requirements: All requirements depend on basic project setup_

- [x] 2. Implement core data models and protocols

  - Create RecordingConfiguration struct with CaptureType, AudioSettings, VideoSettings, and OutputSettings
  - Define RecordingEngineProtocol, AudioManagerProtocol, and PermissionsManagerProtocol interfaces
  - Implement RecordingSession model for tracking recording metadata
  - Create enums for VideoQuality, VideoFormat, and CaptureType
  - Write unit tests for data model validation and serialization
  - _Requirements: 1.1, 2.1, 3.1, 4.1_

- [x] 3. Create permissions management system

  - Implement PermissionsManager class conforming to PermissionsManagerProtocol
  - Add methods for requesting and checking screen recording permissions using CGPreflightScreenCaptureAccess
  - Implement microphone permission handling using AVAudioSession
  - Create permission status monitoring with delegate callbacks
  - Write unit tests for permission state management
  - _Requirements: 5.1, 5.2, 5.3, 5.4_

- [x] 4. Build audio management system

  - Implement AudioManager class with AVAudioEngine for audio capture
  - Create methods for enumerating available audio input devices
  - Add system audio capture configuration using ScreenCaptureKit audio
  - Implement microphone device selection and configuration
  - Create real-time audio level monitoring with AudioLevels struct
  - Write unit tests for audio device management and level monitoring
  - _Requirements: 3.1, 3.2, 3.3, 3.4_

- [x] 5. Implement core recording engine

  - Create RecordingEngine class using ScreenCaptureKit's SCStreamConfiguration
  - Implement screen content filtering for full screen, window, and area capture
  - Add SCStreamDelegate methods for handling video and audio sample buffers
  - Create recording state management (idle, recording, paused) with proper transitions
  - Implement error handling and recovery mechanisms for recording failures
  - Write unit tests for recording state management and configuration
  - _Requirements: 1.1, 1.2, 1.3, 2.1, 2.2, 2.3_

- [x] 6. Create video export and encoding system

  - Implement ExportManager class using AVAssetWriter for video file creation
  - Add support for multiple video formats (MP4, MOV, M4V) with proper codec configuration
  - Create quality preset system mapping VideoQuality enum to encoding parameters
  - Implement progress tracking and completion callbacks for export operations
  - Add file size optimization and compression algorithms
  - Write unit tests for export configuration and format conversion
  - _Requirements: 4.1, 4.2, 4.3, 4.4_

- [x] 7. Build main application UI with SwiftUI

  - Create MainView with recording controls (Start/Stop/Pause buttons)
  - Implement capture mode selector using segmented control for screen/window/area selection
  - Add audio configuration panel with toggles and level meters using ProgressView
  - Create settings panel for quality presets, format selection, and output location
  - Implement visual recording indicator with animated recording status
  - Write UI tests for main interface interactions
  - _Requirements: 1.1, 1.3, 1.4, 2.1, 3.1, 3.4, 4.1, 4.2_

- [x] 8. Implement window and area selection functionality

  - Create WindowSelectionOverlay view for highlighting and selecting windows
  - Implement area selection tool with draggable rectangle and dimension display
  - Add window enumeration using CGWindowListCopyWindowInfo for selectable windows
  - Create coordinate system conversion between screen and window coordinates
  - Implement snap-to-window functionality for area selection
  - Write UI tests for window and area selection workflows
  - _Requirements: 2.1, 2.2, 2.3, 2.4_

- [x] 9. Add global keyboard shortcut support

  - Implement HotkeyManager class using Carbon framework for global hotkey registration
  - Create configurable keyboard shortcuts for start, stop, and pause actions
  - Add background operation support for shortcuts when app is not in focus
  - Implement shortcut conflict detection and resolution
  - Create settings UI for customizing keyboard shortcuts
  - Write unit tests for hotkey registration and event handling
  - _Requirements: 6.1, 6.2, 6.3, 6.4_

- [x] 10. Create settings and preferences system

  - Implement SettingsManager class using UserDefaults for preference persistence
  - Add settings view for configuring default recording options and shortcuts
  - Create output location picker with file browser integration
  - Implement settings validation and migration for app updates
  - Add import/export functionality for settings backup
  - Write unit tests for settings persistence and validation
  - _Requirements: 4.4, 6.1, 6.2, 6.3_

- [x] 11. Add error handling and user feedback

  - Create comprehensive error handling system with user-friendly error messages
  - Implement permission denial handling with System Preferences deep links
  - Add recording failure recovery with automatic retry mechanisms
  - Create user notification system for recording completion and errors
  - Implement logging system for debugging and crash reporting
  - Write unit tests for error scenarios and recovery mechanisms
  - _Requirements: 5.3, 1.1, 1.2, 1.3_

- [x] 12. Integrate all components and create main app flow

  - Wire together RecordingEngine, AudioManager, PermissionsManager, and UI components
  - Implement MainViewModel coordinating all services and managing app state
  - Add proper dependency injection and service lifecycle management
  - Create app launch sequence with permission checks and initialization
  - Implement proper cleanup and resource management for app termination
  - Write integration tests for complete recording workflows
  - _Requirements: All requirements integrated into complete application_

- [x] 13. Implement browser tab audio capture for video conferencing
  - Create BrowserAudioCapture service for isolating browser audio streams
  - Add browser application detection and process monitoring
  - Implement audio filtering optimized for voice frequencies (300Hz-3400Hz)
  - Support multiple browsers: Chrome, Safari, Firefox, Edge
  - Add browser-specific audio capture configurations
  - Create BrowserAppSelector UI component for browser selection
  - Update AudioConfigurationPanel with browser audio options
  - Integrate browser audio capture with RecordingEngine
  - Add usage guide for Google Meet, Zoom, and other web conferencing
  - _Requirements: Enhanced audio capture for browser tab recording_
