import SwiftUI
import CoreGraphics

struct AreaSelectionOverlay: NSViewRepresentable {
    @Binding var selectedArea: CGRect?
    @Binding var isVisible: Bool
    let onAreaSelected: (CGRect) -> Void
    let onCancel: () -> Void
    
    func makeNSView(context: Context) -> AreaSelectionView {
        let view = AreaSelectionView()
        view.delegate = context.coordinator
        return view
    }
    
    func updateNSView(_ nsView: AreaSelectionView, context: Context) {
        nsView.isVisible = isVisible
        if isVisible {
            nsView.startAreaSelection()
        } else {
            nsView.stopAreaSelection()
        }
    }
    
    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }
    
    class Coordinator: AreaSelectionViewDelegate {
        let parent: AreaSelectionOverlay
        
        init(_ parent: AreaSelectionOverlay) {
            self.parent = parent
        }
        
        func areaSelectionView(_ view: AreaSelectionView, didSelectArea area: CGRect) {
            parent.selectedArea = area
            parent.onAreaSelected(area)
            parent.isVisible = false
        }
        
        func areaSelectionViewDidCancel(_ view: AreaSelectionView) {
            parent.onCancel()
            parent.isVisible = false
        }
    }
}

protocol AreaSelectionViewDelegate: AnyObject {
    func areaSelectionView(_ view: AreaSelectionView, didSelectArea area: CGRect)
    func areaSelectionViewDidCancel(_ view: AreaSelectionView)
}

class AreaSelectionView: NSView {
    weak var delegate: AreaSelectionViewDelegate?
    private var overlayWindow: NSWindow?
    private var availableWindows: [SelectableWindow] = []
    private var selectionState: SelectionState = .idle
    private var startPoint: CGPoint = .zero
    private var currentRect: CGRect = .zero
    private var snapToWindowEnabled: Bool = true
    
    var isVisible: Bool = false {
        didSet {
            if isVisible != oldValue {
                if isVisible {
                    startAreaSelection()
                } else {
                    stopAreaSelection()
                }
            }
        }
    }
    
    private enum SelectionState {
        case idle
        case dragging
        case resizing(ResizeHandle)
    }
    
    private enum ResizeHandle {
        case topLeft, topRight, bottomLeft, bottomRight
        case top, bottom, left, right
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
    
    func startAreaSelection() {
        guard overlayWindow == nil else { return }
        
        loadAvailableWindows()
        createOverlayWindow()
        
        // Change cursor to crosshair
        NSCursor.crosshair.set()
    }
    
    func stopAreaSelection() {
        overlayWindow?.close()
        overlayWindow = nil
        selectionState = .idle
        currentRect = .zero
        
        // Reset cursor
        NSCursor.arrow.set()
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
        window.backgroundColor = NSColor.clear
        window.isOpaque = false
        window.hasShadow = false
        window.ignoresMouseEvents = false
        window.acceptsMouseMovedEvents = true
        
        // Create overlay content view
        let overlayContentView = AreaOverlayContentView(
            availableWindows: availableWindows,
            snapToWindowEnabled: snapToWindowEnabled,
            onAreaSelected: { [weak self] area in
                self?.delegate?.areaSelectionView(self!, didSelectArea: area)
            },
            onCancel: { [weak self] in
                self?.delegate?.areaSelectionViewDidCancel(self!)
            }
        )
        
        window.contentView = NSHostingView(rootView: overlayContentView)
        window.makeKeyAndOrderFront(nil)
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
                      width > 50, height > 50,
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

struct AreaOverlayContentView: View {
    let availableWindows: [SelectableWindow]
    let snapToWindowEnabled: Bool
    let onAreaSelected: (CGRect) -> Void
    let onCancel: () -> Void
    
    @State private var selectionRect: CGRect = .zero
    @State private var isSelecting: Bool = false
    @State private var startPoint: CGPoint = .zero
    @State private var currentPoint: CGPoint = .zero
    @State private var snapTarget: SelectableWindow?
    @State private var showDimensions: Bool = false
    
    private let snapThreshold: CGFloat = 20.0
    
    var body: some View {
        ZStack {
            // Semi-transparent background
            Color.black.opacity(0.3)
                .ignoresSafeArea()
            
            // Window outlines for snapping reference
            if snapToWindowEnabled {
                ForEach(availableWindows) { window in
                    Rectangle()
                        .stroke(
                            snapTarget?.id == window.id ? Color.green : Color.white.opacity(0.3),
                            lineWidth: snapTarget?.id == window.id ? 2 : 1
                        )
                        .frame(width: window.bounds.width, height: window.bounds.height)
                        .position(x: window.bounds.midX, y: window.bounds.midY)
                }
            }
            
            // Selection rectangle
            if isSelecting && !selectionRect.isEmpty {
                SelectionRectangleView(
                    rect: selectionRect,
                    showDimensions: showDimensions,
                    snapTarget: snapTarget
                )
            }
            
            // Instructions
            VStack {
                Spacer()
                
                HStack {
                    Spacer()
                    
                    VStack(spacing: 8) {
                        Text("Drag to select an area for recording")
                            .font(.title2)
                            .fontWeight(.medium)
                            .foregroundColor(.white)
                        
                        if snapToWindowEnabled {
                            Text("Selection will snap to nearby windows")
                                .font(.body)
                                .foregroundColor(.white.opacity(0.8))
                        }
                        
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
                    handleDragChanged(value)
                }
                .onEnded { value in
                    handleDragEnded(value)
                }
        )
    }
    
    private func handleDragChanged(_ value: DragGesture.Value) {
        if !isSelecting {
            // Start new selection
            isSelecting = true
            startPoint = value.startLocation
            showDimensions = true
        }
        
        currentPoint = value.location
        
        // Calculate selection rectangle
        let rect = CGRect(
            x: min(startPoint.x, currentPoint.x),
            y: min(startPoint.y, currentPoint.y),
            width: abs(currentPoint.x - startPoint.x),
            height: abs(currentPoint.y - startPoint.y)
        )
        
        // Apply snapping if enabled
        if snapToWindowEnabled {
            let (snappedRect, target) = applySnapping(to: rect)
            selectionRect = snappedRect
            snapTarget = target
        } else {
            selectionRect = rect
            snapTarget = nil
        }
    }
    
    private func handleDragEnded(_ value: DragGesture.Value) {
        guard isSelecting && !selectionRect.isEmpty else {
            resetSelection()
            return
        }
        
        // Minimum size check
        if selectionRect.width < 50 || selectionRect.height < 50 {
            resetSelection()
            return
        }
        
        onAreaSelected(selectionRect)
        resetSelection()
    }
    
    private func resetSelection() {
        isSelecting = false
        selectionRect = .zero
        snapTarget = nil
        showDimensions = false
    }
    
    private func applySnapping(to rect: CGRect) -> (CGRect, SelectableWindow?) {
        var snappedRect = rect
        var closestWindow: SelectableWindow?
        var minDistance: CGFloat = snapThreshold
        
        for window in availableWindows {
            let windowRect = window.bounds
            
            // Check if selection is close to window bounds
            let distances = [
                abs(rect.minX - windowRect.minX),
                abs(rect.maxX - windowRect.maxX),
                abs(rect.minY - windowRect.minY),
                abs(rect.maxY - windowRect.maxY)
            ]
            
            let minWindowDistance = distances.min() ?? CGFloat.greatestFiniteMagnitude
            
            if minWindowDistance < minDistance {
                minDistance = minWindowDistance
                closestWindow = window
                
                // Snap to the closest edge
                if distances[0] == minWindowDistance { // Left edge
                    snappedRect.origin.x = windowRect.minX
                } else if distances[1] == minWindowDistance { // Right edge
                    snappedRect.origin.x = windowRect.maxX - snappedRect.width
                }
                
                if distances[2] == minWindowDistance { // Top edge
                    snappedRect.origin.y = windowRect.minY
                } else if distances[3] == minWindowDistance { // Bottom edge
                    snappedRect.origin.y = windowRect.maxY - snappedRect.height
                }
            }
            
            // Check if selection should snap to entire window
            let centerDistance = distance(
                from: CGPoint(x: rect.midX, y: rect.midY),
                to: CGPoint(x: windowRect.midX, y: windowRect.midY)
            )
            
            if centerDistance < snapThreshold * 2 {
                snappedRect = windowRect
                closestWindow = window
                break
            }
        }
        
        return (snappedRect, closestWindow)
    }
    
    private func distance(from point1: CGPoint, to point2: CGPoint) -> CGFloat {
        let dx = point1.x - point2.x
        let dy = point1.y - point2.y
        return sqrt(dx * dx + dy * dy)
    }
}

struct SelectionRectangleView: View {
    let rect: CGRect
    let showDimensions: Bool
    let snapTarget: SelectableWindow?
    
    var body: some View {
        ZStack {
            // Selection rectangle
            Rectangle()
                .stroke(
                    snapTarget != nil ? Color.green : Color.blue,
                    lineWidth: 2
                )
                .background(
                    Rectangle()
                        .fill((snapTarget != nil ? Color.green : Color.blue).opacity(0.2))
                )
                .frame(width: rect.width, height: rect.height)
                .position(x: rect.midX, y: rect.midY)
            
            // Resize handles
            ForEach(ResizeHandlePosition.allCases, id: \.self) { position in
                ResizeHandleView(position: position, rect: rect)
            }
            
            // Dimension display
            if showDimensions {
                DimensionDisplayView(rect: rect, snapTarget: snapTarget)
            }
        }
    }
}

struct ResizeHandleView: View {
    let position: ResizeHandlePosition
    let rect: CGRect
    
    private let handleSize: CGFloat = 8
    
    var body: some View {
        Circle()
            .fill(Color.blue)
            .stroke(Color.white, lineWidth: 1)
            .frame(width: handleSize, height: handleSize)
            .position(handlePosition)
    }
    
    private var handlePosition: CGPoint {
        switch position {
        case .topLeft:
            return CGPoint(x: rect.minX, y: rect.minY)
        case .topRight:
            return CGPoint(x: rect.maxX, y: rect.minY)
        case .bottomLeft:
            return CGPoint(x: rect.minX, y: rect.maxY)
        case .bottomRight:
            return CGPoint(x: rect.maxX, y: rect.maxY)
        case .top:
            return CGPoint(x: rect.midX, y: rect.minY)
        case .bottom:
            return CGPoint(x: rect.midX, y: rect.maxY)
        case .left:
            return CGPoint(x: rect.minX, y: rect.midY)
        case .right:
            return CGPoint(x: rect.maxX, y: rect.midY)
        }
    }
}

struct DimensionDisplayView: View {
    let rect: CGRect
    let snapTarget: SelectableWindow?
    
    var body: some View {
        VStack(spacing: 4) {
            // Dimensions
            Text("\(Int(rect.width)) × \(Int(rect.height))")
                .font(.system(.body, design: .monospaced))
                .fontWeight(.medium)
                .foregroundColor(.white)
            
            // Position
            Text("(\(Int(rect.origin.x)), \(Int(rect.origin.y)))")
                .font(.system(.caption, design: .monospaced))
                .foregroundColor(.white.opacity(0.8))
            
            // Snap indicator
            if let snapTarget = snapTarget {
                Text("📌 \(snapTarget.displayName)")
                    .font(.caption)
                    .foregroundColor(.green)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
        .padding(8)
        .background(Color.black.opacity(0.8))
        .cornerRadius(8)
        .position(
            x: rect.midX,
            y: rect.minY - 40
        )
    }
}

enum ResizeHandlePosition: CaseIterable {
    case topLeft, topRight, bottomLeft, bottomRight
    case top, bottom, left, right
}

// Coordinate conversion utilities
extension AreaSelectionView {
    static func convertScreenToQuartzCoordinates(_ screenRect: CGRect) -> CGRect {
        guard let screen = NSScreen.main else { return screenRect }
        
        let screenHeight = screen.frame.height
        let convertedY = screenHeight - screenRect.origin.y - screenRect.height
        
        return CGRect(
            x: screenRect.origin.x,
            y: convertedY,
            width: screenRect.width,
            height: screenRect.height
        )
    }
    
    static func convertQuartzToScreenCoordinates(_ quartzRect: CGRect) -> CGRect {
        guard let screen = NSScreen.main else { return quartzRect }
        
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