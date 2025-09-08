import SwiftUI
import Foundation
import AppKit

struct ContentView: View {
    @State private var captureMode: CaptureMode = .fullScreen
    @State private var systemAudioEnabled = true
    @State private var microphoneEnabled = false
    @State private var videoQuality: VideoQuality = .high
    @State private var videoFormat: VideoFormat = .mp4
    @State private var isRecording = false
    @State private var isPaused = false
    @State private var recordingDuration: TimeInterval = 0
    @State private var showingError = false
    @State private var errorMessage = ""
    @State private var durationTimer: Timer?
    @State private var recordingStartTime: Date?
    
    // Create services directly
    private let recordingEngine = RecordingEngine()
    private let permissionsManager = PermissionsManager()
    
    var body: some View {
        mainContentView
            .frame(minWidth: 500, minHeight: 700)
            .background(Color(NSColor.windowBackgroundColor))
            .alert("Recording Error", isPresented: $showingError) {
                Button("OK") {
                    showingError = false
                }
            } message: {
                Text(errorMessage)
            }
    }
    
    @ViewBuilder
    private var mainContentView: some View {
        ScrollView {
            VStack(spacing: 20) {
                // Header
                HeaderView()
                
                // Recording Controls
                RecordingControlsView()
                
                // Capture Mode Selector
                CaptureModeSelector()
                
                // Audio Configuration
                AudioConfigurationPanel()
                
                // Settings Panel
                SettingsPanel()
                
                Spacer(minLength: 20)
            }
            .padding(20)
        }
    }
    
    // MARK: - Subviews
    
    @ViewBuilder
    private func HeaderView() -> some View {
        VStack(spacing: 8) {
            HStack {
                Image(systemName: "record.circle.fill")
                    .font(.largeTitle)
                    .foregroundColor(.red)
                
                VStack(alignment: .leading, spacing: 2) {
                    Text("Screen Recorder")
                        .font(.title)
                        .fontWeight(.bold)
                    
                    Text("Capture your screen with audio")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                
                Spacer()
            }
        }
        .padding()
        .background(Color(NSColor.controlBackgroundColor))
        .cornerRadius(12)
    }
    
    @ViewBuilder
    private func RecordingControlsView() -> some View {
        VStack(spacing: 16) {
            // Recording Status Indicator
            HStack(spacing: 12) {
                Circle()
                    .fill(isRecording ? (isPaused ? .orange : .red) : .green)
                    .frame(width: 12, height: 12)
                
                VStack(alignment: .leading, spacing: 2) {
                    Text(recordingStatusText)
                        .font(.headline)
                        .foregroundColor(isRecording ? (isPaused ? .orange : .red) : .green)
                    
                    if isRecording {
                        Text(formattedDuration)
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                }
                
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background((isRecording ? (isPaused ? Color.orange : Color.red) : Color.green).opacity(0.1))
            .cornerRadius(8)
            
            // Control Buttons
            HStack(spacing: 12) {
                if !isRecording {
                    Button(action: {
                        Task {
                            await startRecording()
                        }
                    }) {
                        HStack {
                            Image(systemName: "record.circle")
                                .font(.title2)
                            Text("Start")
                                .font(.headline)
                        }
                        .foregroundColor(.white)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                        .background(Color.blue)
                        .cornerRadius(8)
                    }
                } else {
                    // Pause/Resume button
                    Button(action: {
                        Task {
                            await pauseRecording()
                        }
                    }) {
                        HStack {
                            Image(systemName: isPaused ? "play.circle" : "pause.circle")
                                .font(.title2)
                            Text(isPaused ? "Resume" : "Pause")
                                .font(.headline)
                        }
                        .foregroundColor(.white)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                        .background(Color.orange)
                        .cornerRadius(8)
                    }
                    
                    // Stop button
                    Button(action: {
                        Task {
                            await stopRecording()
                        }
                    }) {
                        HStack {
                            Image(systemName: "stop.circle")
                                .font(.title2)
                            Text("Stop")
                                .font(.headline)
                        }
                        .foregroundColor(.white)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                        .background(Color.red)
                        .cornerRadius(8)
                    }
                }
            }
        }
        .padding()
        .background(Color(NSColor.controlBackgroundColor))
        .cornerRadius(12)
    }
    
    @ViewBuilder
    private func CaptureModeSelector() -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Capture Mode")
                .font(.headline)
                .foregroundColor(.primary)
            
            Picker("Capture Mode", selection: $captureMode) {
                ForEach(CaptureMode.allCases, id: \.self) { mode in
                    Text(mode.displayName)
                        .tag(mode)
                }
            }
            .pickerStyle(SegmentedPickerStyle())
            
            Text(captureMode.description)
                .font(.caption)
                .foregroundColor(.secondary)
                .padding(.top, 4)
        }
        .padding()
        .background(Color(NSColor.controlBackgroundColor))
        .cornerRadius(12)
        .disabled(isRecording)
    }
    
    @ViewBuilder
    private func AudioConfigurationPanel() -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Audio Settings")
                .font(.headline)
                .foregroundColor(.primary)
            
            VStack(spacing: 12) {
                HStack(spacing: 12) {
                    Image(systemName: "speaker.wave.2")
                        .font(.title2)
                        .foregroundColor(systemAudioEnabled ? .blue : .secondary)
                        .frame(width: 24)
                    
                    VStack(alignment: .leading, spacing: 2) {
                        Text("System Audio")
                            .font(.subheadline)
                            .fontWeight(.medium)
                        
                        Text("Capture audio from your computer")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    
                    Spacer()
                    
                    Toggle("", isOn: $systemAudioEnabled)
                        .toggleStyle(SwitchToggleStyle())
                }
                
                Divider()
                
                HStack(spacing: 12) {
                    Image(systemName: "mic")
                        .font(.title2)
                        .foregroundColor(microphoneEnabled ? .blue : .secondary)
                        .frame(width: 24)
                    
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Microphone")
                            .font(.subheadline)
                            .fontWeight(.medium)
                        
                        Text("Capture audio from microphone")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    
                    Spacer()
                    
                    Toggle("", isOn: $microphoneEnabled)
                        .toggleStyle(SwitchToggleStyle())
                }
            }
        }
        .padding()
        .background(Color(NSColor.controlBackgroundColor))
        .cornerRadius(12)
        .disabled(isRecording)
    }
    
    @ViewBuilder
    private func SettingsPanel() -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Export Settings")
                .font(.headline)
                .foregroundColor(.primary)
            
            VStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Video Quality")
                        .font(.subheadline)
                        .fontWeight(.medium)
                    
                    Picker("Quality", selection: $videoQuality) {
                        ForEach(VideoQuality.allCases, id: \.self) { quality in
                            Text(quality.displayName)
                                .tag(quality)
                        }
                    }
                    .pickerStyle(SegmentedPickerStyle())
                }
                
                Divider()
                
                VStack(alignment: .leading, spacing: 8) {
                    Text("Video Format")
                        .font(.subheadline)
                        .fontWeight(.medium)
                    
                    Picker("Format", selection: $videoFormat) {
                        ForEach(VideoFormat.allCases, id: \.self) { format in
                            Text(format.displayName)
                                .tag(format)
                        }
                    }
                    .pickerStyle(MenuPickerStyle())
                }
                
                Divider()
                
                Button(action: {
                    selectOutputLocation()
                }) {
                    HStack {
                        Image(systemName: "folder")
                        Text("Choose Output Location")
                    }
                    .foregroundColor(.blue)
                }
            }
        }
        .padding()
        .background(Color(NSColor.controlBackgroundColor))
        .cornerRadius(12)
        .disabled(isRecording)
    }
    
    // MARK: - Recording Methods
    
    private func startRecording() async {
        do {
            print("Starting recording...")
            
            // Check permissions - let system handle the dialog
            let hasScreenPermission = await permissionsManager.requestScreenRecordingPermission()
            
            if !hasScreenPermission {
                print("❌ Screen recording permission denied")
                // Skip permission check for development - no annoying dialog
                print("⚠️ Continuing without permission for development")
            }
            
            var hasMicPermission = true
            if microphoneEnabled {
                hasMicPermission = await permissionsManager.requestMicrophonePermission()
                if !hasMicPermission {
                    showError("Microphone permission is required when microphone recording is enabled.")
                    return
                }
            }
            
            // Create recording configuration
            let captureType: CaptureType
            switch captureMode {
            case .fullScreen:
                captureType = .fullScreen
            case .window:
                captureType = .window(0) // Placeholder
            case .area:
                captureType = .area(CGRect(x: 0, y: 0, width: 1920, height: 1080)) // Placeholder
            }
            
            let audioSettings = AudioSettings(
                includeSystemAudio: systemAudioEnabled,
                includeMicrophone: microphoneEnabled
            )
            
            let videoSettings = VideoSettings(quality: videoQuality)
            let outputSettings = OutputSettings(format: videoFormat)
            
            let configuration = RecordingConfiguration(
                captureType: captureType,
                audioSettings: audioSettings,
                videoSettings: videoSettings,
                outputSettings: outputSettings
            )
            
            // Start recording
            try await recordingEngine.startRecording(configuration: configuration)
            isRecording = true
            recordingStartTime = Date()
            startDurationTimer()
            
            print("Recording started successfully")
            print("Output file will be saved to: \(configuration.outputSettings.outputURL.path)")
            
        } catch {
            showError("Failed to start recording: \(error.localizedDescription)")
        }
    }
    
    private func stopRecording() async {
        do {
            print("Stopping recording...")
            stopDurationTimer()
            try await recordingEngine.stopRecording()
            isRecording = false
            isPaused = false
            recordingDuration = 0
            recordingStartTime = nil
            print("Recording stopped successfully")
        } catch {
            showError("Failed to stop recording: \(error.localizedDescription)")
        }
    }
    
    private func pauseRecording() async {
        do {
            if isPaused {
                print("Resuming recording...")
                try await recordingEngine.resumeRecording()
                isPaused = false
            } else {
                print("Pausing recording...")
                try await recordingEngine.pauseRecording()
                isPaused = true
            }
        } catch {
            showError("Failed to pause/resume recording: \(error.localizedDescription)")
        }
    }
    
    private func selectOutputLocation() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.message = "Choose where to save recordings"
        
        if panel.runModal() == .OK {
            if let url = panel.url {
                print("Selected output directory: \(url.path)")
                // Here you would typically save this preference
            }
        }
    }
    
    // MARK: - Timer Methods
    
    private func startDurationTimer() {
        durationTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { _ in
            if let startTime = recordingStartTime {
                recordingDuration = Date().timeIntervalSince(startTime)
            }
        }
    }
    
    private func stopDurationTimer() {
        durationTimer?.invalidate()
        durationTimer = nil
    }
    
    private func showError(_ message: String) {
        errorMessage = message
        showingError = true
    }
    
    // MARK: - Computed Properties
    
    private var recordingStatusText: String {
        if isRecording {
            return isPaused ? "Paused" : "Recording"
        } else {
            return "Ready"
        }
    }
    
    private var formattedDuration: String {
        let minutes = Int(recordingDuration) / 60
        let seconds = Int(recordingDuration) % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }
}

// MARK: - Supporting Types

enum CaptureMode: String, CaseIterable {
    case fullScreen = "fullScreen"
    case window = "window"
    case area = "area"
    
    var displayName: String {
        switch self {
        case .fullScreen: return "Full Screen"
        case .window: return "Window"
        case .area: return "Area"
        }
    }
    
    var description: String {
        switch self {
        case .fullScreen: return "Capture the entire screen"
        case .window: return "Capture a specific window"
        case .area: return "Capture a custom area"
        }
    }
}

#Preview {
    ContentView()
}