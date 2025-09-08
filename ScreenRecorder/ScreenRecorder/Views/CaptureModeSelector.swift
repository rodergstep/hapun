import SwiftUI

struct CaptureModeSelector: View {
    @ObservedObject var viewModel: MainViewModel
    @State private var selectedMode: CaptureMode = .fullScreen
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Capture Mode")
                .font(.headline)
                .foregroundColor(.primary)
            
            // Segmented Control
            Picker("Capture Mode", selection: $selectedMode) {
                ForEach(CaptureMode.allCases, id: \.self) { mode in
                    Text(mode.displayName)
                        .tag(mode)
                }
            }
            .pickerStyle(SegmentedPickerStyle())
            .onChange(of: selectedMode) { _, newMode in
                updateCaptureType(for: newMode)
            }
            
            // Mode Description
            Text(selectedMode.description)
                .font(.caption)
                .foregroundColor(.secondary)
                .padding(.top, 4)
            
            // Additional Controls for specific modes
            if selectedMode == .window {
                WindowSelectionView(viewModel: viewModel)
            } else if selectedMode == .area {
                AreaSelectionView(viewModel: viewModel)
            }
        }
        .padding()
        .background(Color(NSColor.controlBackgroundColor))
        .cornerRadius(12)
        .onAppear {
            // Initialize with current configuration
            selectedMode = CaptureMode.from(viewModel.recordingConfiguration.captureType)
        }
    }
    
    private func updateCaptureType(for mode: CaptureMode) {
        let captureType: CaptureType
        
        switch mode {
        case .fullScreen:
            captureType = .fullScreen
        case .window:
            // Default to first available window, will be updated by WindowSelectionView
            captureType = .window(0)
        case .area:
            // Default area, will be updated by AreaSelectionView
            captureType = .area(CGRect(x: 0, y: 0, width: 800, height: 600))
        }
        
        viewModel.updateCaptureType(captureType)
    }
}

struct WindowSelectionView: View {
    @ObservedObject var viewModel: MainViewModel
    @State private var availableWindows: [WindowInfo] = []
    @State private var selectedWindowID: CGWindowID = 0
    @State private var showingWindowOverlay = false
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Select Window")
                .font(.subheadline)
                .fontWeight(.medium)
            
            if availableWindows.isEmpty {
                HStack {
                    ProgressView()
                        .scaleEffect(0.8)
                    Text("Loading windows...")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .padding(.vertical, 8)
            } else {
                Picker("Window", selection: $selectedWindowID) {
                    ForEach(availableWindows, id: \.id) { window in
                        Text(window.displayName)
                            .tag(window.id)
                    }
                }
                .pickerStyle(MenuPickerStyle())
                .onChange(of: selectedWindowID) { _, newWindowID in
                    viewModel.updateCaptureType(.window(newWindowID))
                }
            }
            
            HStack(spacing: 12) {
                Button("Select Visually") {
                    showingWindowOverlay = true
                }
                .buttonStyle(.borderedProminent)
                
                Button("Refresh Windows") {
                    loadAvailableWindows()
                }
                .buttonStyle(.bordered)
            }
            .font(.caption)
        }
        .padding(.top, 8)
        .onAppear {
            loadAvailableWindows()
        }
        .background(
            WindowSelectionOverlay(
                selectedWindowID: Binding(
                    get: { selectedWindowID == 0 ? nil : selectedWindowID },
                    set: { selectedWindowID = $0 ?? 0 }
                ),
                isVisible: $showingWindowOverlay,
                onWindowSelected: { windowID in
                    selectedWindowID = windowID
                    viewModel.updateCaptureType(.window(windowID))
                },
                onCancel: {
                    showingWindowOverlay = false
                }
            )
        )
    }
    
    private func loadAvailableWindows() {
        Task {
            let windows = await getAvailableWindows()
            await MainActor.run {
                self.availableWindows = windows
                if let firstWindow = windows.first {
                    self.selectedWindowID = firstWindow.id
                    viewModel.updateCaptureType(.window(firstWindow.id))
                }
            }
        }
    }
    
    private func getAvailableWindows() async -> [WindowInfo] {
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let windowList = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                var windows: [WindowInfo] = []
                
                if let windowArray = windowList as? [[String: Any]] {
                    for windowDict in windowArray {
                        guard let windowID = windowDict[kCGWindowNumber as String] as? CGWindowID,
                              let ownerName = windowDict[kCGWindowOwnerName as String] as? String,
                              let windowName = windowDict[kCGWindowName as String] as? String,
                              !windowName.isEmpty,
                              ownerName != "Window Server" else {
                            continue
                        }
                        
                        let window = WindowInfo(
                            id: windowID,
                            name: windowName,
                            ownerName: ownerName
                        )
                        windows.append(window)
                    }
                }
                
                continuation.resume(returning: windows)
            }
        }
    }
}

struct AreaSelectionView: View {
    @ObservedObject var viewModel: MainViewModel
    @State private var selectedArea = CGRect(x: 0, y: 0, width: 800, height: 600)
    @State private var showingAreaSelector = false
    @State private var showingAreaOverlay = false
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Capture Area")
                .font(.subheadline)
                .fontWeight(.medium)
            
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Size: \(Int(selectedArea.width)) × \(Int(selectedArea.height))")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    
                    Text("Position: (\(Int(selectedArea.origin.x)), \(Int(selectedArea.origin.y)))")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                
                Spacer()
                
                VStack(spacing: 4) {
                    Button("Select Visually") {
                        showingAreaOverlay = true
                    }
                    .buttonStyle(.borderedProminent)
                    
                    Button("Manual Setup") {
                        showingAreaSelector = true
                    }
                    .buttonStyle(.bordered)
                }
                .font(.caption)
            }
        }
        .padding(.top, 8)
        .onAppear {
            viewModel.updateCaptureType(.area(selectedArea))
        }
        .onChange(of: selectedArea) { _, newArea in
            viewModel.updateCaptureType(.area(newArea))
        }
        .sheet(isPresented: $showingAreaSelector) {
            AreaSelectorSheet(selectedArea: $selectedArea)
        }
        .background(
            AreaSelectionOverlay(
                selectedArea: Binding(
                    get: { selectedArea },
                    set: { selectedArea = $0 ?? selectedArea }
                ),
                isVisible: $showingAreaOverlay,
                onAreaSelected: { area in
                    selectedArea = area
                    viewModel.updateCaptureType(.area(area))
                },
                onCancel: {
                    showingAreaOverlay = false
                }
            )
        )
    }
}

struct AreaSelectorSheet: View {
    @Binding var selectedArea: CGRect
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        VStack(spacing: 20) {
            Text("Select Capture Area")
                .font(.title2)
                .fontWeight(.semibold)
            
            Text("Use the controls below to define your capture area, or click 'Select on Screen' to choose visually.")
                .font(.body)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
            
            // Manual input controls
            VStack(spacing: 12) {
                HStack {
                    Text("Width:")
                        .frame(width: 60, alignment: .leading)
                    TextField("Width", value: Binding(
                        get: { selectedArea.width },
                        set: { selectedArea.size.width = $0 }
                    ), format: .number)
                    .textFieldStyle(RoundedBorderTextFieldStyle())
                    
                    Text("Height:")
                        .frame(width: 60, alignment: .leading)
                    TextField("Height", value: Binding(
                        get: { selectedArea.height },
                        set: { selectedArea.size.height = $0 }
                    ), format: .number)
                    .textFieldStyle(RoundedBorderTextFieldStyle())
                }
                
                HStack {
                    Text("X:")
                        .frame(width: 60, alignment: .leading)
                    TextField("X", value: Binding(
                        get: { selectedArea.origin.x },
                        set: { selectedArea.origin.x = $0 }
                    ), format: .number)
                    .textFieldStyle(RoundedBorderTextFieldStyle())
                    
                    Text("Y:")
                        .frame(width: 60, alignment: .leading)
                    TextField("Y", value: Binding(
                        get: { selectedArea.origin.y },
                        set: { selectedArea.origin.y = $0 }
                    ), format: .number)
                    .textFieldStyle(RoundedBorderTextFieldStyle())
                }
            }
            .padding()
            .background(Color(NSColor.controlBackgroundColor))
            .cornerRadius(8)
            
            // Preset buttons
            HStack(spacing: 12) {
                Button("720p") {
                    selectedArea.size = CGSize(width: 1280, height: 720)
                }
                .buttonStyle(.bordered)
                
                Button("1080p") {
                    selectedArea.size = CGSize(width: 1920, height: 1080)
                }
                .buttonStyle(.bordered)
                
                Button("Square") {
                    let size = min(selectedArea.width, selectedArea.height)
                    selectedArea.size = CGSize(width: size, height: size)
                }
                .buttonStyle(.bordered)
            }
            
            Spacer()
            
            // Action buttons
            HStack(spacing: 12) {
                Button("Cancel") {
                    dismiss()
                }
                .buttonStyle(.bordered)
                
                Button("Select on Screen") {
                    // This would trigger a screen overlay for visual selection
                    // For now, we'll just dismiss
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                
                Button("Done") {
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(24)
        .frame(width: 400, height: 350)
    }
}

// MARK: - Supporting Types

enum CaptureMode: String, CaseIterable {
    case fullScreen = "fullScreen"
    case window = "window"
    case area = "area"
    
    var displayName: String {
        switch self {
        case .fullScreen:
            return "Full Screen"
        case .window:
            return "Window"
        case .area:
            return "Area"
        }
    }
    
    var description: String {
        switch self {
        case .fullScreen:
            return "Capture the entire screen including all displays"
        case .window:
            return "Capture a specific application window"
        case .area:
            return "Capture a custom rectangular area"
        }
    }
    
    static func from(_ captureType: CaptureType) -> CaptureMode {
        switch captureType {
        case .fullScreen:
            return .fullScreen
        case .window:
            return .window
        case .area:
            return .area
        }
    }
}

struct WindowInfo {
    let id: CGWindowID
    let name: String
    let ownerName: String
    
    var displayName: String {
        return "\(name) - \(ownerName)"
    }
}

#Preview {
    CaptureModeSelector(viewModel: MainViewModel())
        .padding()
}