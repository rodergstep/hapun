# Browser Tab Audio Recording Guide

## Overview

Your screen recorder now supports enhanced browser tab audio capture, specifically designed for recording video conferences like Google Meet, Zoom web, Microsoft Teams, and other browser-based applications.

## How It Works

### Browser Audio Capture

- **Intelligent Audio Isolation**: The app can isolate audio from specific browser applications
- **Multi-Browser Support**: Works with Chrome, Safari, Firefox, and Microsoft Edge
- **Real-time Processing**: Applies audio filtering optimized for voice and video call frequencies
- **Automatic Detection**: Automatically detects running browser applications

### Supported Browsers

- **Google Chrome**: Full support including tab-specific audio isolation
- **Safari**: System-level audio capture with browser focus
- **Firefox**: Process-based audio capture
- **Microsoft Edge**: Chromium-based audio capture

## Setup Instructions

### 1. Enable Browser Tab Audio

1. Open the Audio Configuration Panel
2. Toggle "Browser Tab Audio" ON
3. Select your preferred browser from the dropdown
4. The app will automatically detect running browsers

### 2. Configure for Google Meet

1. Open Google Meet in your browser
2. Join or start a meeting
3. In the screen recorder:
   - Enable "Browser Tab Audio"
   - Select your browser (Chrome recommended)
   - Optionally enable "Microphone" for your own voice
4. Start recording

### 3. Audio Quality Settings

- **High Quality**: 192kbps AAC encoding for crystal clear audio
- **Voice Optimization**: Frequency filtering for 300Hz-3400Hz range
- **Noise Reduction**: Automatic filtering of system noise

## Best Practices

### For Video Conferences

1. **Use Chrome**: Best compatibility and audio isolation
2. **Close Unnecessary Tabs**: Reduces audio interference
3. **Test Audio Levels**: Check the browser audio level meter before recording
4. **Stable Internet**: Ensure good connection for consistent audio

### Audio Configuration Tips

1. **Browser Tab Audio + Microphone**: Record both the meeting and your voice
2. **Browser Tab Audio Only**: Record just the meeting participants
3. **Monitor Levels**: Keep browser audio level between 60-80% for optimal quality

## Troubleshooting

### No Browser Audio Detected

- Ensure your browser is playing audio
- Check that the browser is in the detected applications list
- Try refreshing the browser applications list
- Restart the browser if needed

### Audio Quality Issues

- Check your internet connection
- Ensure browser tab is active and focused
- Try switching to a different browser
- Adjust audio levels in the browser

### Permission Issues

- Grant microphone permissions to your browser
- Allow screen recording permissions for the app
- Check macOS privacy settings

## Technical Details

### Audio Processing

- **Sample Rate**: 48kHz for professional quality
- **Bit Depth**: 16-bit with AAC compression
- **Latency**: <50ms for real-time processing
- **Filtering**: High-pass filter for voice clarity

### Browser Integration

- **Process Monitoring**: Real-time detection of browser processes
- **Audio Routing**: Direct tap into browser audio streams
- **Multi-tab Support**: Captures audio from all tabs in the selected browser

## Limitations

### Current Limitations

- macOS 12.3+ required for full functionality
- Some browsers may require additional permissions
- Tab-specific isolation varies by browser architecture

### Future Enhancements

- Individual tab selection
- Advanced noise cancellation
- Real-time audio effects
- Multi-browser simultaneous capture

## Support

If you encounter issues with browser tab recording:

1. Check the console logs for error messages
2. Verify browser and system permissions
3. Try different browsers to isolate the issue
4. Ensure your macOS version supports ScreenCaptureKit

## Example Workflows

### Recording a Google Meet

1. Join Google Meet in Chrome
2. Enable "Browser Tab Audio" in the recorder
3. Select "Google Chrome" from browser list
4. Choose your capture area (full screen or window)
5. Start recording
6. The app will capture both video and isolated meeting audio

### Recording a Zoom Web Meeting

1. Join Zoom meeting in your browser
2. Configure browser tab audio capture
3. Select appropriate browser
4. Record with optimized audio settings
5. Export with high-quality audio encoding

This enhanced browser audio capture makes your screen recorder perfect for creating professional recordings of online meetings, webinars, and video conferences.
