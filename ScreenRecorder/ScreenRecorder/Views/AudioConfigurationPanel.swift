import SwiftUI

struct AudioConfigurationPanel: View {
    @ObservedObject var viewModel: MainViewModel
    @ObservedObject var audioManager: AudioManager
    
    @State private var systemAudioEnabled: Bool = true
    @State private var microphoneEnabled: Bool = false
    @State private var browserAudioEnabled: Bool = false
    @State private var selectedBrowserApp: BrowserApp?
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Audio Settings")
                .font(.headline)
                .foregroundColor(.primary)
            
            VStack(spacing: 12) {
                // Browser Audio Toggle (Priority for tab recording)
                AudioSourceToggle(
                    title: "Browser Tab Audio",
                    subtitle: "Capture audio from browser tabs (Google Meet, etc.)",
                    isEnabled: $browserAudioEnabled,
                    icon: "globe"
                )
                
                // Browser App Selection
                if browserAudioEnabled {
                    VStack(spacing: 8) {
                        AudioLevelMeter(
                            title: "Browser Audio Level",
                            level: audioManager.audioLevels.systemAudioLevel,
                            color: .orange
                        )
                        
                        BrowserAppSelector(
                            audioManager: audioManager,
                            selectedApp: $selectedBrowserApp
                        )
                    }
                }
                
                Divider()
                
                // System Audio Toggle
                AudioSourceToggle(
                    title: "System Audio",
                    subtitle: "Capture all system audio",
                    isEnabled: $systemAudioEnabled,
                    icon: "speaker.wave.2"
                )
                
                // System Audio Level Meter
                if systemAudioEnabled && !browserAudioEnabled {
                    AudioLevelMeter(
                        title: "System Audio Level",
                        level: audioManager.audioLevels.systemAudioLevel,
                        color: .blue
                    )
                }
                
                Divider()
                
                // Microphone Toggle
                AudioSourceToggle(
                    title: "Microphone",
                    subtitle: "Capture audio from microphone",
                    isEnabled: $microphoneEnabled,
                    icon: "mic"
                )
                
                // Microphone Level Meter and Device Selection
                if microphoneEnabled {
                    VStack(spacing: 8) {
                        AudioLevelMeter(
                            title: "Microphone Level",
                            level: audioManager.audioLevels.microphoneLevel,
                            color: .green
                        )
                        
                        MicrophoneDeviceSelector(audioManager: audioManager)
                    }
                }
            }
        }
        .padding()
        .background(Color(NSColor.controlBackgroundColor))
        .cornerRadius(12)
        .onAppear {
            // Initialize with current configuration
            systemAudioEnabled = viewModel.recordingConfiguration.audioSettings.includeSystemAudio
            microphoneEnabled = viewModel.recordingConfiguration.audioSettings.includeMicrophone
            browserAudioEnabled = false // Default to browser audio for tab recording
        }
        .onChange(of: browserAudioEnabled) { _, newValue in
            updateAudioSettings()
        }
        .onChange(of: systemAudioEnabled) { _, newValue in
            updateAudioSettings()
        }
        .onChange(of: microphoneEnabled) { _, newValue in
            updateAudioSettings()
        }
        .onChange(of: selectedBrowserApp) { _, newApp in
            if let app = newApp {
                try? audioManager.selectBrowserApp(app)
            }
        }
    }
    
    private func updateAudioSettings() {
        // Browser audio takes priority over system audio for better tab isolation
        let useSystemAudio = browserAudioEnabled ? false : systemAudioEnabled
        
        viewModel.updateAudioSettings(
            systemAudio: useSystemAudio,
            microphone: microphoneEnabled
        )
        
        // Update audio manager configuration
        do {
            try audioManager.configureAudioSources(
                systemAudio: useSystemAudio,
                microphone: microphoneEnabled
            )
            
            // Configure browser audio capture
            if browserAudioEnabled {
                try audioManager.enableBrowserAudioCapture()
            } else {
                audioManager.disableBrowserAudioCapture()
            }
            
            if browserAudioEnabled || useSystemAudio || microphoneEnabled {
                audioManager.startMonitoring()
            } else {
                audioManager.stopMonitoring()
            }
        } catch {
            print("Failed to configure audio sources: \(error)")
        }
    }
}

struct AudioSourceToggle: View {
    let title: String
    let subtitle: String
    @Binding var isEnabled: Bool
    let icon: String
    
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundColor(isEnabled ? .blue : .secondary)
                .frame(width: 24)
            
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline)
                    .fontWeight(.medium)
                
                Text(subtitle)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            
            Spacer()
            
            Toggle("", isOn: $isEnabled)
                .toggleStyle(SwitchToggleStyle())
        }
        .padding(.vertical, 4)
    }
}

struct AudioLevelMeter: View {
    let title: String
    let level: Float
    let color: Color
    
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                    .font(.caption)
                    .foregroundColor(.secondary)
                
                Spacer()
                
                Text("\(Int(level * 100))%")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .monospacedDigit()
            }
            
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    // Background
                    Rectangle()
                        .fill(Color.gray.opacity(0.3))
                        .frame(height: 6)
                        .cornerRadius(3)
                    
                    // Level indicator
                    Rectangle()
                        .fill(levelColor)
                        .frame(width: geometry.size.width * CGFloat(level), height: 6)
                        .cornerRadius(3)
                        .animation(.easeInOut(duration: 0.1), value: level)
                }
            }
            .frame(height: 6)
        }
        .padding(.horizontal, 4)
    }
    
    private var levelColor: Color {
        if level > 0.8 {
            return .red
        } else if level > 0.6 {
            return .orange
        } else {
            return color
        }
    }
}

struct BrowserAppSelector: View {
    @ObservedObject var audioManager: AudioManager
    @Binding var selectedApp: BrowserApp?
    
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Browser Application")
                .font(.caption)
                .foregroundColor(.secondary)
            
            let browserApps = audioManager.getAvailableBrowserApps()
            
            if browserApps.isEmpty {
                HStack {
                    Image(systemName: "exclamationmark.triangle")
                        .foregroundColor(.orange)
                    Text("No browser applications detected")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .padding(.vertical, 4)
            } else {
                Picker("Browser", selection: $selectedApp) {
                    Text("Auto-detect").tag(nil as BrowserApp?)
                    
                    ForEach(browserApps) { app in
                        HStack {
                            Text(app.name)
                            if app.isActive {
                                Text("(Active)")
                                    .foregroundColor(.green)
                            }
                        }
                        .tag(app as BrowserApp?)
                    }
                }
                .pickerStyle(MenuPickerStyle())
            }
            
            // Browser audio tips
            if !browserApps.isEmpty {
                HStack {
                    Image(systemName: "info.circle")
                        .foregroundColor(.blue)
                        .font(.caption)
                    
                    Text("Best for Google Meet, Zoom, and other web conferencing")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                .padding(.top, 2)
            }
        }
        .padding(.horizontal, 4)
        .onAppear {
            // Auto-select active browser if available
            let browserApps = audioManager.getAvailableBrowserApps()
            if let activeApp = browserApps.first(where: { $0.isActive }) {
                selectedApp = activeApp
            }
        }
    }
}

struct MicrophoneDeviceSelector: View {
    @ObservedObject var audioManager: AudioManager
    @State private var selectedDeviceID: String = ""
    
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Microphone Device")
                .font(.caption)
                .foregroundColor(.secondary)
            
            if audioManager.availableDevices.isEmpty {
                HStack {
                    ProgressView()
                        .scaleEffect(0.7)
                    Text("Loading devices...")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .padding(.vertical, 4)
            } else {
                Picker("Microphone", selection: $selectedDeviceID) {
                    ForEach(audioManager.availableDevices, id: \.id) { device in
                        HStack {
                            Text(device.name)
                            if device.isDefault {
                                Text("(Default)")
                                    .foregroundColor(.secondary)
                            }
                        }
                        .tag(device.id)
                    }
                }
                .pickerStyle(MenuPickerStyle())
                .onChange(of: selectedDeviceID) { _, newDeviceID in
                    if let device = audioManager.availableDevices.first(where: { $0.id == newDeviceID }) {
                        do {
                            try audioManager.setMicrophoneDevice(device)
                        } catch {
                            print("Failed to set microphone device: \(error)")
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 4)
        .onAppear {
            // Initialize with current device
            if let currentDevice = audioManager.availableDevices.first(where: { $0.isDefault }) {
                selectedDeviceID = currentDevice.id
            }
        }
    }
}

#Preview {
    VStack(spacing: 20) {
        AudioConfigurationPanel(
            viewModel: MainViewModel(),
            audioManager: AudioManager()
        )
        
        // Individual component previews
        AudioSourceToggle(
            title: "System Audio",
            subtitle: "Capture audio from your computer",
            isEnabled: .constant(true),
            icon: "speaker.wave.2"
        )
        .padding()
        .background(Color(NSColor.controlBackgroundColor))
        .cornerRadius(8)
        
        AudioLevelMeter(
            title: "Microphone Level",
            level: 0.7,
            color: .green
        )
        .padding()
        .background(Color(NSColor.controlBackgroundColor))
        .cornerRadius(8)
    }
    .padding()
}