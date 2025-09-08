# Screen Recorder for macOS

A native macOS application built with Swift and SwiftUI for recording screen content with audio support.

## Features

- Full screen recording with audio
- Window-specific recording
- Custom area selection
- System audio and microphone capture
- Multiple export formats (MP4, MOV, M4V)
- Quality presets and compression options
- Global keyboard shortcuts
- Native macOS permissions handling

## Requirements

- macOS 12.3 or later
- Xcode 15.0 or later
- Swift 5.0

## Project Structure

```
ScreenRecorder/
├── Models/          # Data structures and protocols
├── Views/           # SwiftUI views and UI components
├── ViewModels/      # MVVM pattern view models
├── Services/        # Business logic and external integrations
├── Utilities/       # Helper functions and extensions
├── Assets.xcassets  # App icons and resources
└── ScreenRecorder.entitlements  # App permissions
```

## Frameworks Used

- **ScreenCaptureKit**: High-performance screen recording (macOS 12.3+)
- **AVFoundation**: Audio/video processing and export
- **SwiftUI**: Modern declarative UI framework
- **Carbon**: Global keyboard shortcut handling

## Getting Started

1. Open `ScreenRecorder.xcodeproj` in Xcode
2. Select your development team for code signing
3. Build and run the project (⌘+R)

## Permissions

The app requires the following permissions:

- Screen Recording: For capturing screen content
- Microphone Access: For recording audio input
- File Access: For saving recordings to user-selected locations

## Build Configuration

- **Minimum Deployment Target**: macOS 12.3
- **Bundle Identifier**: com.screenrecorder.app
- **Code Signing**: Automatic (requires Apple Developer account for distribution)
