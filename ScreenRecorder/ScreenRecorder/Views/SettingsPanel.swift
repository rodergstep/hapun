import SwiftUI

struct SettingsPanel: View {
    @ObservedObject var viewModel: MainViewModel
    @State private var showingAdvanced = false
    @State private var validationErrors: [SettingsValidationError] = []
    @State private var showingValidationAlert = false
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Settings")
                    .font(.headline)
                    .foregroundColor(.primary)
                
                Spacer()
                
                // Settings menu
                Menu {
                    Button("Validate Settings") {
                        validateSettings()
                    }
                    
                    Divider()
                    
                    Button("Import Settings...") {
                        viewModel.settingsManager.selectSettingsImportFile()
                    }
                    
                    Button("Export Settings...") {
                        viewModel.settingsManager.selectSettingsExportLocation()
                    }
                    
                    Divider()
                    
                    Button("Reset to Defaults") {
                        viewModel.settingsManager.resetToDefaults()
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.title2)
                        .foregroundColor(.secondary)
                }
                .menuStyle(.borderlessButton)
            }
            
            // Validation errors display
            if !validationErrors.isEmpty {
                ValidationErrorsView(
                    errors: validationErrors,
                    onFix: {
                        viewModel.settingsManager.fixValidationErrors(validationErrors)
                        validationErrors = []
                    }
                )
            }
            
            VStack(spacing: 12) {
                // Keyboard Shortcuts Section
                KeyboardShortcutsSection(viewModel: viewModel)
                
                Divider()
                
                // Video Quality Selector
                VideoQualitySelector(viewModel: viewModel)
                
                Divider()
                
                // Video Format Selector
                VideoFormatSelector(viewModel: viewModel)
                
                Divider()
                
                // Output Location Selector
                OutputLocationSelector(viewModel: viewModel)
                
                Divider()
                
                // Advanced Settings
                AdvancedSettingsView(viewModel: viewModel)
            }
        }
        .padding()
        .background(Color(NSColor.controlBackgroundColor))
        .cornerRadius(12)
        .alert("Settings Validation", isPresented: $showingValidationAlert) {
            Button("OK") { }
        } message: {
            Text(validationErrors.isEmpty ? "All settings are valid!" : "Found \(validationErrors.count) validation error(s)")
        }
    }
    
    private func validateSettings() {
        validationErrors = viewModel.settingsManager.validateSettings()
        showingValidationAlert = true
    }
}

struct VideoQualitySelector: View {
    @ObservedObject var viewModel: MainViewModel
    @State private var selectedQuality: VideoQuality = .high
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Video Quality")
                .font(.subheadline)
                .fontWeight(.medium)
            
            Picker("Quality", selection: $selectedQuality) {
                ForEach(VideoQuality.allCases, id: \.self) { quality in
                    VStack(alignment: .leading) {
                        Text(quality.rawValue)
                        Text(qualityDescription(for: quality))
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    .tag(quality)
                }
            }
            .pickerStyle(SegmentedPickerStyle())
            .onChange(of: selectedQuality) { _, newQuality in
                viewModel.updateVideoQuality(newQuality)
            }
            
            // Quality details
            QualityDetailsView(quality: selectedQuality)
        }
        .onAppear {
            selectedQuality = viewModel.recordingConfiguration.videoSettings.quality
        }
    }
    
    private func qualityDescription(for quality: VideoQuality) -> String {
        switch quality {
        case .high:
            return "Best quality, larger file size"
        case .medium:
            return "Balanced quality and file size"
        case .compressed:
            return "Smaller file size, lower quality"
        }
    }
}

struct QualityDetailsView: View {
    let quality: VideoQuality
    
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Bitrate:")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Spacer()
                Text("\(quality.bitRate / 1_000_000) Mbps")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .monospacedDigit()
            }
            
            HStack {
                Text("File Size (1 min):")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Spacer()
                Text("~\(estimatedFileSize(for: quality)) MB")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .monospacedDigit()
            }
        }
        .padding(.top, 4)
        .padding(.horizontal, 8)
        .background(Color.gray.opacity(0.1))
        .cornerRadius(6)
    }
    
    private func estimatedFileSize(for quality: VideoQuality) -> Int {
        // Rough estimate: bitrate * 60 seconds / 8 bits per byte / 1MB
        return (quality.bitRate * 60) / (8 * 1_000_000)
    }
}

struct VideoFormatSelector: View {
    @ObservedObject var viewModel: MainViewModel
    @State private var selectedFormat: VideoFormat = .mp4
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Video Format")
                .font(.subheadline)
                .fontWeight(.medium)
            
            Picker("Format", selection: $selectedFormat) {
                ForEach(VideoFormat.allCases, id: \.self) { format in
                    HStack {
                        Text(format.rawValue)
                        Text("(\(format.fileExtension))")
                            .foregroundColor(.secondary)
                    }
                    .tag(format)
                }
            }
            .pickerStyle(MenuPickerStyle())
            .onChange(of: selectedFormat) { _, newFormat in
                viewModel.updateVideoFormat(newFormat)
            }
            
            // Format description
            Text(formatDescription(for: selectedFormat))
                .font(.caption)
                .foregroundColor(.secondary)
                .padding(.top, 2)
        }
        .onAppear {
            selectedFormat = viewModel.recordingConfiguration.outputSettings.format
        }
    }
    
    private func formatDescription(for format: VideoFormat) -> String {
        switch format {
        case .mp4:
            return "Most compatible format, works on all platforms"
        case .mov:
            return "Apple's native format, best for Mac and iOS"
        case .m4v:
            return "iTunes compatible format with metadata support"
        }
    }
}

struct OutputLocationSelector: View {
    @ObservedObject var viewModel: MainViewModel
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Output Location")
                .font(.subheadline)
                .fontWeight(.medium)
            
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(outputFolderName)
                        .font(.body)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    
                    Text(outputFileName)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                
                Spacer()
                
                Button("Choose...") {
                    viewModel.settingsManager.selectOutputLocation()
                }
                .buttonStyle(.bordered)
            }
            
            // Storage info
            if let storageInfo = getStorageInfo() {
                HStack {
                    Image(systemName: "internaldrive")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    
                    Text("Available: \(storageInfo.availableSpace)")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    
                    Spacer()
                    
                    Text("Total: \(storageInfo.totalSpace)")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .padding(.top, 4)
            }
        }
    }
    
    private var outputFolderName: String {
        let url = viewModel.recordingConfiguration.outputSettings.outputURL
        return url.deletingLastPathComponent().lastPathComponent
    }
    
    private var outputFileName: String {
        let url = viewModel.recordingConfiguration.outputSettings.outputURL
        return url.lastPathComponent
    }
    
    private func getStorageInfo() -> StorageInfo? {
        let url = viewModel.recordingConfiguration.outputSettings.outputURL.deletingLastPathComponent()
        
        do {
            let resourceValues = try url.resourceValues(forKeys: [
                .volumeAvailableCapacityKey,
                .volumeTotalCapacityKey
            ])
            
            guard let availableCapacity = resourceValues.volumeAvailableCapacity,
                  let totalCapacity = resourceValues.volumeTotalCapacity else {
                return nil
            }
            
            return StorageInfo(
                availableSpace: ByteCountFormatter.string(fromByteCount: Int64(availableCapacity), countStyle: .file),
                totalSpace: ByteCountFormatter.string(fromByteCount: Int64(totalCapacity), countStyle: .file)
            )
        } catch {
            return nil
        }
    }
}

struct StorageInfo {
    let availableSpace: String
    let totalSpace: String
}

// MARK: - Validation Errors View

struct ValidationErrorsView: View {
    let errors: [SettingsValidationError]
    let onFix: () -> Void
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundColor(.orange)
                
                Text("Settings Issues Found")
                    .font(.subheadline)
                    .fontWeight(.medium)
                
                Spacer()
                
                Button("Fix All") {
                    onFix()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(errors.enumerated()), id: \.offset) { index, error in
                    HStack(alignment: .top, spacing: 8) {
                        Text("•")
                            .foregroundColor(.orange)
                            .font(.caption)
                        
                        Text(error.localizedDescription)
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.leading)
                        
                        Spacer()
                    }
                }
            }
            .padding(.leading, 8)
        }
        .padding(12)
        .background(Color.orange.opacity(0.1))
        .cornerRadius(8)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.orange.opacity(0.3), lineWidth: 1)
        )
    }
}

// MARK: - Advanced Settings View

struct AdvancedSettingsView: View {
    @ObservedObject var viewModel: MainViewModel
    @State private var showingAdvanced = false
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button(action: {
                showingAdvanced.toggle()
            }) {
                HStack {
                    Text("Advanced Settings")
                        .font(.subheadline)
                        .fontWeight(.medium)
                    
                    Spacer()
                    
                    Image(systemName: showingAdvanced ? "chevron.up" : "chevron.down")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            .buttonStyle(.plain)
            .foregroundColor(.primary)
            
            if showingAdvanced {
                VStack(alignment: .leading, spacing: 12) {
                    Divider()
                    
                    // Frame Rate Selector
                    FrameRateSelector(viewModel: viewModel)
                    
                    // Resolution Selector
                    ResolutionSelector(viewModel: viewModel)
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: showingAdvanced)
    }
}

struct FrameRateSelector: View {
    @ObservedObject var viewModel: MainViewModel
    @State private var selectedFrameRate: Int = 30
    
    private let frameRateOptions = [15, 24, 30, 60]
    
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Frame Rate")
                .font(.caption)
                .fontWeight(.medium)
                .foregroundColor(.secondary)
            
            Picker("Frame Rate", selection: $selectedFrameRate) {
                ForEach(frameRateOptions, id: \.self) { rate in
                    Text("\(rate) fps")
                        .tag(rate)
                }
            }
            .pickerStyle(SegmentedPickerStyle())
            .onChange(of: selectedFrameRate) { _, newRate in
                updateFrameRate(newRate)
            }
        }
        .onAppear {
            selectedFrameRate = viewModel.recordingConfiguration.videoSettings.frameRate
        }
    }
    
    private func updateFrameRate(_ frameRate: Int) {
        let newVideoSettings = VideoSettings(
            resolution: viewModel.recordingConfiguration.videoSettings.resolution,
            frameRate: frameRate,
            quality: viewModel.recordingConfiguration.videoSettings.quality
        )
        
        let newConfiguration = RecordingConfiguration(
            captureType: viewModel.recordingConfiguration.captureType,
            audioSettings: viewModel.recordingConfiguration.audioSettings,
            videoSettings: newVideoSettings,
            outputSettings: viewModel.recordingConfiguration.outputSettings
        )
        
        viewModel.recordingConfiguration = newConfiguration
    }
}

struct ResolutionSelector: View {
    @ObservedObject var viewModel: MainViewModel
    @State private var selectedResolution: ResolutionPreset = .hd1080
    
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Resolution")
                .font(.caption)
                .fontWeight(.medium)
                .foregroundColor(.secondary)
            
            Picker("Resolution", selection: $selectedResolution) {
                ForEach(ResolutionPreset.allCases, id: \.self) { preset in
                    Text(preset.displayName)
                        .tag(preset)
                }
            }
            .pickerStyle(MenuPickerStyle())
            .onChange(of: selectedResolution) { _, newPreset in
                updateResolution(newPreset.size)
            }
        }
        .onAppear {
            selectedResolution = ResolutionPreset.from(viewModel.recordingConfiguration.videoSettings.resolution)
        }
    }
    
    private func updateResolution(_ resolution: CGSize) {
        let newVideoSettings = VideoSettings(
            resolution: resolution,
            frameRate: viewModel.recordingConfiguration.videoSettings.frameRate,
            quality: viewModel.recordingConfiguration.videoSettings.quality
        )
        
        let newConfiguration = RecordingConfiguration(
            captureType: viewModel.recordingConfiguration.captureType,
            audioSettings: viewModel.recordingConfiguration.audioSettings,
            videoSettings: newVideoSettings,
            outputSettings: viewModel.recordingConfiguration.outputSettings
        )
        
        viewModel.recordingConfiguration = newConfiguration
    }
}

enum ResolutionPreset: CaseIterable {
    case hd720
    case hd1080
    case uhd4k
    case custom
    
    var displayName: String {
        switch self {
        case .hd720:
            return "720p (1280×720)"
        case .hd1080:
            return "1080p (1920×1080)"
        case .uhd4k:
            return "4K (3840×2160)"
        case .custom:
            return "Custom"
        }
    }
    
    var size: CGSize {
        switch self {
        case .hd720:
            return CGSize(width: 1280, height: 720)
        case .hd1080:
            return CGSize(width: 1920, height: 1080)
        case .uhd4k:
            return CGSize(width: 3840, height: 2160)
        case .custom:
            return CGSize(width: 1920, height: 1080) // Default
        }
    }
    
    static func from(_ size: CGSize) -> ResolutionPreset {
        switch (Int(size.width), Int(size.height)) {
        case (1280, 720):
            return .hd720
        case (1920, 1080):
            return .hd1080
        case (3840, 2160):
            return .uhd4k
        default:
            return .custom
        }
    }
}

// MARK: - Keyboard Shortcuts Section

struct KeyboardShortcutsSection: View {
    @ObservedObject var viewModel: MainViewModel
    @State private var showingShortcuts = false
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(action: {
                showingShortcuts.toggle()
            }) {
                HStack {
                    Text("Keyboard Shortcuts")
                        .font(.subheadline)
                        .fontWeight(.medium)
                    
                    Spacer()
                    
                    Toggle("", isOn: Binding(
                        get: { viewModel.hotkeysEnabled },
                        set: { _ in viewModel.toggleHotkeysEnabled() }
                    ))
                    .toggleStyle(SwitchToggleStyle())
                    .scaleEffect(0.8)
                    
                    Image(systemName: showingShortcuts ? "chevron.up" : "chevron.down")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            .buttonStyle(.plain)
            .foregroundColor(.primary)
            
            if showingShortcuts {
                VStack(spacing: 8) {
                    ForEach(HotkeyAction.allCases, id: \.self) { action in
                        KeyboardShortcutRow(
                            action: action,
                            shortcut: shortcutForAction(action),
                            viewModel: viewModel
                        )
                    }
                }
                .padding(.top, 8)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: showingShortcuts)
    }
    
    private func shortcutForAction(_ action: HotkeyAction) -> KeyboardShortcut {
        let shortcuts = viewModel.keyboardShortcuts
        switch action {
        case .startRecording:
            return shortcuts.startRecording
        case .stopRecording:
            return shortcuts.stopRecording
        case .pauseResume:
            return shortcuts.pauseResume
        }
    }
}

struct KeyboardShortcutRow: View {
    let action: HotkeyAction
    let shortcut: KeyboardShortcut
    @ObservedObject var viewModel: MainViewModel
    @State private var isEditing = false
    @State private var editingShortcut: KeyboardShortcut
    
    init(action: HotkeyAction, shortcut: KeyboardShortcut, viewModel: MainViewModel) {
        self.action = action
        self.shortcut = shortcut
        self.viewModel = viewModel
        self._editingShortcut = State(initialValue: shortcut)
    }
    
    var body: some View {
        HStack {
            Text(action.displayName)
                .font(.caption)
                .foregroundColor(.primary)
                .frame(width: 100, alignment: .leading)
            
            Spacer()
            
            if isEditing {
                KeyboardShortcutEditor(
                    shortcut: $editingShortcut,
                    onSave: {
                        viewModel.updateKeyboardShortcut(for: action, shortcut: editingShortcut)
                        isEditing = false
                    },
                    onCancel: {
                        editingShortcut = shortcut
                        isEditing = false
                    }
                )
            } else {
                Button(action: {
                    isEditing = true
                }) {
                    Text(shortcut.displayString)
                        .font(.caption)
                        .fontFamily(.monospaced)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.gray.opacity(0.2))
                        .cornerRadius(4)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct KeyboardShortcutEditor: View {
    @Binding var shortcut: KeyboardShortcut
    let onSave: () -> Void
    let onCancel: () -> Void
    
    @State private var selectedKey: KeyCode
    @State private var selectedModifiers: Set<ModifierKey>
    
    init(shortcut: Binding<KeyboardShortcut>, onSave: @escaping () -> Void, onCancel: @escaping () -> Void) {
        self._shortcut = shortcut
        self.onSave = onSave
        self.onCancel = onCancel
        self._selectedKey = State(initialValue: shortcut.wrappedValue.key)
        self._selectedModifiers = State(initialValue: shortcut.wrappedValue.modifiers)
    }
    
    var body: some View {
        HStack(spacing: 4) {
            // Modifier keys
            ForEach(ModifierKey.allCases, id: \.self) { modifier in
                Button(action: {
                    if selectedModifiers.contains(modifier) {
                        selectedModifiers.remove(modifier)
                    } else {
                        selectedModifiers.insert(modifier)
                    }
                    updateShortcut()
                }) {
                    Text(modifier.symbol)
                        .font(.caption)
                        .fontWeight(selectedModifiers.contains(modifier) ? .bold : .regular)
                        .foregroundColor(selectedModifiers.contains(modifier) ? .white : .primary)
                        .frame(width: 20, height: 20)
                        .background(selectedModifiers.contains(modifier) ? Color.accentColor : Color.gray.opacity(0.2))
                        .cornerRadius(3)
                }
                .buttonStyle(.plain)
            }
            
            Text("+")
                .font(.caption)
                .foregroundColor(.secondary)
            
            // Key selector
            Picker("Key", selection: $selectedKey) {
                ForEach(KeyCode.allCases, id: \.self) { key in
                    Text(key.displayString)
                        .tag(key)
                }
            }
            .pickerStyle(MenuPickerStyle())
            .frame(width: 60)
            .onChange(of: selectedKey) { _, _ in
                updateShortcut()
            }
            
            // Save/Cancel buttons
            HStack(spacing: 2) {
                Button("✓") {
                    onSave()
                }
                .buttonStyle(.plain)
                .foregroundColor(.green)
                .font(.caption)
                
                Button("✕") {
                    onCancel()
                }
                .buttonStyle(.plain)
                .foregroundColor(.red)
                .font(.caption)
            }
        }
    }
    
    private func updateShortcut() {
        shortcut = KeyboardShortcut(key: selectedKey, modifiers: selectedModifiers)
    }
}

#Preview {
    VStack(spacing: 20) {
        SettingsPanel(viewModel: MainViewModel())
        
        AdvancedSettingsView(viewModel: MainViewModel())
            .padding()
            .background(Color(NSColor.controlBackgroundColor))
            .cornerRadius(12)
    }
    .padding()
}