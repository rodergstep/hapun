# Design Document

## Overview

The macOS Screen Recorder will be built as a native Swift application using Xcode, leveraging Apple's ScreenCaptureKit framework (available in macOS 12.3+) for high-performance screen recording. The application will feature a clean, intuitive interface with support for various recording modes, audio configuration, and export options.

## Architecture

The application follows the MVVM (Model-View-ViewModel) pattern with the following key components:

- **RecordingEngine**: Core recording functionality using ScreenCaptureKit
- **AudioManager**: Handles audio input/output configuration and capture
- **PermissionsManager**: Manages macOS permissions for screen recording and microphone access
- **SettingsManager**: Persists user preferences and configuration
- **ExportManager**: Handles video encoding and file export
- **HotkeyManager**: Global keyboard shortcut handling

## Components and Interfaces

### RecordingEngine

```swift
protocol RecordingEngineProtocol {
    func startRecording(configuration: RecordingConfiguration) async throws
    func stopRecording() async throws
    func pauseRecording() async throws
    func resumeRecording() async throws
    var isRecording: Bool { get }
    var recordingDelegate: RecordingEngineDelegate? { get set }
}
```

### AudioManager

```swift
protocol AudioManagerProtocol {
    func configureAudioSources(systemAudio: Bool, microphone: Bool) throws
    func getAvailableAudioDevices() -> [AudioDevice]
    func setMicrophoneDevice(_ device: AudioDevice) throws
    var audioLevels: AudioLevels { get }
}
```

### PermissionsManager

```swift
protocol PermissionsManagerProtocol {
    func requestScreenRecordingPermission() async -> Bool
    func requestMicrophonePermission() async -> Bool
    func checkScreenRecordingPermission() -> Bool
    func checkMicrophonePermission() -> Bool
}
```

## Data Models

### RecordingConfiguration

```swift
struct RecordingConfiguration {
    let captureType: CaptureType
    let audioSettings: AudioSettings
    let videoSettings: VideoSettings
    let outputSettings: OutputSettings
}

enum CaptureType {
    case fullScreen
    case window(CGWindowID)
    case area(CGRect)
}

struct AudioSettings {
    let includeSystemAudio: Bool
    let includeMicrophone: Bool
    let microphoneDevice: AudioDevice?
    let systemAudioVolume: Float
    let microphoneVolume: Float
}

struct VideoSettings {
    let resolution: CGSize
    let frameRate: Int
    let quality: VideoQuality
}

enum VideoQuality {
    case high
    case medium
    case compressed
}

struct OutputSettings {
    let format: VideoFormat
    let outputURL: URL
}

enum VideoFormat {
    case mp4
    case mov
    case m4v
}
```

### Recording Session

```swift
struct RecordingSession {
    let id: UUID
    let startTime: Date
    let configuration: RecordingConfiguration
    var endTime: Date?
    var outputURL: URL?
    var fileSize: Int64?
}
```

## User Interface Design

### Main Window

- **Recording Controls**: Start/Stop/Pause buttons with visual recording indicator
- **Capture Mode Selector**: Segmented control for Full Screen/Window/Area selection
- **Audio Configuration Panel**: Toggles for system audio and microphone with level meters
- **Settings Panel**: Quality presets, format selection, and output location
- **Recent Recordings List**: Quick access to previously recorded files

### Window Selection Overlay

- Semi-transparent overlay highlighting selectable windows
- Window titles displayed on hover
- Click to select window for recording

### Area Selection Tool

- Crosshair cursor for precise area selection
- Real-time dimension display
- Snap-to-window functionality

## Error Handling

### Permission Errors

- Clear error messages with step-by-step instructions for enabling permissions
- Deep links to System Preferences where possible
- Graceful degradation when permissions are partially granted

### Recording Errors

- Automatic retry mechanisms for transient failures
- User notification for critical errors with recovery options
- Logging system for debugging and support

### Audio Errors

- Fallback to system audio only if microphone fails
- Device disconnection handling with automatic re-connection
- Audio level monitoring to detect silent recordings

## Testing Strategy

### Unit Tests

- RecordingEngine state management and configuration validation
- AudioManager device enumeration and configuration
- PermissionsManager permission state tracking
- Data model validation and serialization

### Integration Tests

- End-to-end recording workflow testing
- Audio/video synchronization validation
- File export and format conversion testing
- Permission request flow testing

### UI Tests

- Recording control interaction testing
- Window and area selection workflow
- Settings panel configuration testing
- Keyboard shortcut functionality

### Performance Tests

- CPU and memory usage during recording
- Recording quality at different settings
- Large file handling and export performance
- Concurrent recording session handling

## Security and Privacy

### Permission Handling

- Minimal permission requests (only when needed)
- Clear explanation of why permissions are required
- Graceful handling of permission denial

### Data Protection

- No cloud storage or external data transmission
- Local file encryption options for sensitive recordings
- Secure deletion of temporary files

### User Privacy

- No analytics or telemetry collection
- Optional crash reporting with user consent
- Clear privacy policy regarding data handling

## Platform Requirements

### Minimum System Requirements

- macOS 12.3 or later (for ScreenCaptureKit support)
- 8GB RAM recommended for high-quality recording
- 2GB available storage for temporary files

### Hardware Optimization

- Hardware-accelerated video encoding when available
- Adaptive quality based on system performance
- Thermal throttling protection for extended recordings
