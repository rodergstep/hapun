import SwiftUI
import CoreGraphics

struct WindowSelectionOverlay: NSViewRepresentable {
    @Binding var selectedWindowID: CGWindowID?
    @Binding var isVisible: Bool
    let onWindowSelected: (CGWindowID) -> Void
    let onCancel: () -> Void
    
    func makeNSView(context: Context) -> WindowSelectionView {
        let view = WindowSelectionView()
        view.delegate = context.coordinator
        return view
    }
    
    func updateNSView(_ nsView: WindowSelectionView, context: Context) {
        nsView.isVisible = isVisible
        if isVisible {
            nsView.startWindowSelection()
        } else {
            nsView.stopWindowSelection()
        }
    }
    
    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }
    
    class Coordinator: WindowSelectionViewDelegate {
        let parent: WindowSelectionOverlay
        
        init(_ parent: WindowSelectionOverlay) {
            self.parent = parent
        }
        
        func windowSelectionView(_ view: WindowSelectionView, didSelectWindow windowID: CGWindowID) {
            parent.selectedWindowID = windowID
            parent.onWindowSelected(windowID)
            parent.isVisible = false
        }
        
        func windowSelectionViewDidCancel(_ view: WindowSelectionView) {
            parent.onCancel()
            parent.isVisible = false
        }
    }
}

protocol WindowSelectionViewDelegate: AnyObject {
    func windowSelectionView(_ view: WindowSelectionView, didSelectWindow windowID: CGWindowID)
    func windowSelectionViewDidCancel(_ view: WindowSelectionView)
}

class WindowSelectionView: NSView {
    weak var delegate: WindowSelectionViewDelegate?
    private var overlayWindow: NSWindow?
    private var availableWindows: [SelectableWindow] = []
    private var highlightedWindow: SelectableWindow?
    private var trackingArea: NSTrackingArea?
    
    var isVisible: Bool = false {
        didSet {
            if isVisible != oldValue {
                if isVisible {
                    startWindowSelection()
                } else {
                    stopWindowSelection()
                }
            }
        }
    }
    
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupView()
    }
    
    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupView()
    }
    
    private func setupView() {
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
    }
    
    func startWindowSelection() {
        guard overlayWindow == nil else { return }
        
        loadAvailableWindows()
        createOverlayWindow()
        setupMouseTracking()
        
        // Change cursor to crosshair
        NSCursor.crosshair.set()
    }
    
    func stopWindowSelection() {
        overlayWindow?.close()
        overlayWindow = nil
        highlightedWindow = nil
        
        // Reset cursor
        NSCursor.arrow.set()
        
        // Remove tracking area
        if let trackingArea = trackingArea {
            removeTrackingArea(trackingArea)
            self.trackingArea = nil
        }
    }
    
    private func createOverlayWindow() {
        // Create a full-screen overlay window
        let screenFrame = NSScreen.main?.frame ?? NSRect.zero
        
        overlayWindow = NSWindow(
            contentRect: screenFrame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        
        guard let window = overlayWindow else { return }
        
        window.level = .screenSaver
        window.backgroundColor = NSColor.black.withAlphaComponent(0.3)
        window.isOpaque = false
        window.hasShadow = false
        window.ignoresMouseEvents = false
        window.acceptsMouseMovedEvents = true
        
        // Create overlay content view
        let overlayContentView = WindowOverlayContentView(
            availableWindows: availableWindows,
            onWindowSelected: { [weak self] windowID in
                self?.delegate?.windowSelectionView(self!, didSelectWindow: windowID)
            },
            onCancel: { [weak self] in
                self?.delegate?.windowSelectionViewDidCancel(self!)
            }
        )
        
        window.contentView = NSHostingView(rootView: overlayContentView)
        window.makeKeyAndOrderFront(nil)
    }
    
    private func setupMouseTracking() {
        guard let window = overlayWindow else { return }
        
        trackingArea = NSTrackingArea(
            rect: window.frame,
            options: [.activeAlways, .mouseMoved, .mouseEnteredAndExited],
            owner: self,
            userInfo: nil
        )
        
        if let trackingArea = trackingArea {
            window.contentView?.addTrackingArea(trackingArea)
        }
    }
    
    private func loadAvailableWindows() {
        let windowList = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
        var windows: [SelectableWindow] = []
        
        if let windowArray = windowList as? [[String: Any]] {
            for windowDict in windowArray {
                guard let windowID = windowDict[kCGWindowNumber as String] as? CGWindowID,
                      let ownerName = windowDict[kCGWindowOwnerName as String] as? String,
                      let boundsDict = windowDict[kCGWindowBounds as String] as? [String: Any],
                      let x = boundsDict["X"] as? CGFloat,
                      let y = boundsDict["Y"] as? CGFloat,
                      let width = boundsDict["Width"] as? CGFloat,
                      let height = boundsDict["Height"] as? CGFloat,
                      width > 50, height > 50, // Filter out tiny windows
                      ownerName != "Window Server" else {
                    continue
                }
                
                let windowName = windowDict[kCGWindowName as String] as? String ?? "Untitled"
                let bounds = CGRect(x: x, y: y, width: width, height: height)
                
                // Convert from Quartz coordinates to screen coordinates
                let screenBounds = convertQuartzToScreenCoordinates(bounds)
                
                let window = SelectableWindow(
                    id: windowID,
                    name: windowName,
                    ownerName: ownerName,
                    bounds: screenBounds
                )
                windows.append(window)
            }
        }
        
        self.availableWindows = windows
    }
    
    private func convertQuartzToScreenCoordinates(_ quartzRect: CGRect) -> CGRect {
        guard let screen = NSScreen.main else { return quartzRect }
        
        // Quartz coordinates have origin at bottom-left, screen coordinates at top-left
        let screenHeight = screen.frame.height
        let convertedY = screenHeight - quartzRect.origin.y - quartzRect.height
        
        return CGRect(
            x: quartzRect.origin.x,
            y: convertedY,
            width: quartzRect.width,
            height: quartzRect.height
        )
    }
}

struct SelectableWindow: Identifiable {
    let id: CGWindowID
    let name: String
    let ownerName: String
    let bounds: CGRect
    
    var displayName: String {
        return name.isEmpty ? ownerName : "\(name) - \(ownerName)"
    }
}

struct WindowOverlayContentView: View {
    let availableWindows: [SelectableWindow]
    let onWindowSelected: (CGWindowID) -> Void
    let onCancel: () -> Void
    
    @State private var hoveredWindowID: CGWindowID?
    @State private var mouseLocation: CGPoint = .zero
    
    var body: some View {
        ZStack {
            // Semi-transparent background
            Color.black.opacity(0.3)
                .ignoresSafeArea()
            
            // Window highlights
            ForEach(availableWindows) { window in
                WindowHighlightView(
                    window: window,
                    isHovered: hoveredWindowID == window.id,
                    onTap: {
                        onWindowSelected(window.id)
                    }
                )
            }
            
            // Instructions
            VStack {
                Spacer()
                
                HStack {
                    Spacer()
                    
                    VStack(spacing: 8) {
                        Text("Click on a window to select it for recording")
                            .font(.title2)
                            .fontWeight(.medium)
                            .foregroundColor(.white)
                        
                        Text("Press ESC to cancel")
                            .font(.body)
                            .foregroundColor(.white.opacity(0.8))
                    }
                    .padding(16)
                    .background(Color.black.opacity(0.7))
                    .cornerRadius(12)
                    
                    Spacer()
                }
                
                Spacer().frame(height: 100)
            }
        }
        .onKeyDown { event in
            if event.keyCode == 53 { // ESC key
                onCancel()
                return true
            }
            return false
        }
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    mouseLocation = value.location
                    updateHoveredWindow(at: value.location)
                }
        )
    }
    
    private func updateHoveredWindow(at location: CGPoint) {
        // Find which window contains the mouse location
        let windowUnderMouse = availableWindows.first { window in
            window.bounds.contains(location)
        }
        
        hoveredWindowID = windowUnderMouse?.id
    }
}

struct WindowHighlightView: View {
    let window: SelectableWindow
    let isHovered: Bool
    let onTap: () -> Void
    
    var body: some View {
        Rectangle()
            .stroke(
                isHovered ? Color.blue : Color.white.opacity(0.5),
                lineWidth: isHovered ? 3 : 2
            )
            .background(
                Rectangle()
                    .fill(isHovered ? Color.blue.opacity(0.2) : Color.clear)
            )
            .frame(width: window.bounds.width, height: window.bounds.height)
            .position(
                x: window.bounds.midX,
                y: window.bounds.midY
            )
            .onTapGesture {
                onTap()
            }
            .overlay(
                // Window title overlay
                VStack {
                    Text(window.displayName)
                        .font(.caption)
                        .fontWeight(.medium)
                        .foregroundColor(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.black.opacity(0.7))
                        .cornerRadius(6)
                    
                    Spacer()
                }
                .position(
                    x: window.bounds.midX,
                    y: window.bounds.minY + 20
                ),
                alignment: .center
            )
    }
}

// Extension to handle key events
extension View {
    func onKeyDown(perform action: @escaping (NSEvent) -> Bool) -> some View {
        self.background(KeyEventHandlingView(onKeyDown: action))
    }
}

struct KeyEventHandlingView: NSViewRepresentable {
    let onKeyDown: (NSEvent) -> Bool
    
    func makeNSView(context: Context) -> KeyEventView {
        let view = KeyEventView()
        view.onKeyDown = onKeyDown
        return view
    }
    
    func updateNSView(_ nsView: KeyEventView, context: Context) {
        nsView.onKeyDown = onKeyDown
    }
}

class KeyEventView: NSView {
    var onKeyDown: ((NSEvent) -> Bool)?
    
    override var acceptsFirstResponder: Bool { true }
    
    override func keyDown(with event: NSEvent) {
        if let handler = onKeyDown, handler(event) {
            return
        }
        super.keyDown(with: event)
    }
    
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.makeFirstResponder(self)
    }
}