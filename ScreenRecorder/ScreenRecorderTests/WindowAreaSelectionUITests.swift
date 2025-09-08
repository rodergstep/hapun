import XCTest
import SwiftUI
@testable import ScreenRecorder

@MainActor
final class WindowAreaSelectionUITests: XCTestCase {
    
    var viewModel: MainViewModel!
    
    override func setUp() {
        super.setUp()
        viewModel = MainViewModel()
    }
    
    override func tearDown() {
        viewModel = nil
        super.tearDown()
    }
    
    // MARK: - Window Selection Tests
    
    func testWindowSelectionViewInitialization() {
        // Given
        let windowSelectionView = WindowSelectionView(viewModel: viewModel)
        
        // When - View is created
        // Then - Should not crash and should have proper initial state
        XCTAssertNotNil(windowSelectionView)
    }
    
    func testWindowSelectionModeChange() {
        // Given
        let initialCaptureType = viewModel.recordingConfiguration.captureType
        
        // When
        viewModel.updateCaptureType(.window(123))
        
        // Then
        if case .window(let windowID) = viewModel.recordingConfiguration.captureType {
            XCTAssertEqual(windowID, 123)
        } else {
            XCTFail("Capture type should be window")
        }
        
        // Verify it's different from initial state
        XCTAssertNotEqual(
            String(describing: initialCaptureType),
            String(describing: viewModel.recordingConfiguration.captureType)
        )
    }
    
    func testWindowInfoCreation() {
        // Given
        let windowID: CGWindowID = 123
        let windowName = "Test Window"
        let ownerName = "Test App"
        
        // When
        let windowInfo = WindowInfo(id: windowID, name: windowName, ownerName: ownerName)
        
        // Then
        XCTAssertEqual(windowInfo.id, windowID)
        XCTAssertEqual(windowInfo.name, windowName)
        XCTAssertEqual(windowInfo.ownerName, ownerName)
        XCTAssertEqual(windowInfo.displayName, "\(windowName) - \(ownerName)")
    }
    
    func testSelectableWindowCreation() {
        // Given
        let windowID: CGWindowID = 456
        let windowName = "Test Selectable Window"
        let ownerName = "Test Owner"
        let bounds = CGRect(x: 100, y: 200, width: 800, height: 600)
        
        // When
        let selectableWindow = SelectableWindow(
            id: windowID,
            name: windowName,
            ownerName: ownerName,
            bounds: bounds
        )
        
        // Then
        XCTAssertEqual(selectableWindow.id, windowID)
        XCTAssertEqual(selectableWindow.name, windowName)
        XCTAssertEqual(selectableWindow.ownerName, ownerName)
        XCTAssertEqual(selectableWindow.bounds, bounds)
        XCTAssertEqual(selectableWindow.displayName, "\(windowName) - \(ownerName)")
    }
    
    func testSelectableWindowDisplayNameWithEmptyName() {
        // Given
        let windowID: CGWindowID = 789
        let windowName = ""
        let ownerName = "Test Owner"
        let bounds = CGRect(x: 0, y: 0, width: 100, height: 100)
        
        // When
        let selectableWindow = SelectableWindow(
            id: windowID,
            name: windowName,
            ownerName: ownerName,
            bounds: bounds
        )
        
        // Then
        XCTAssertEqual(selectableWindow.displayName, ownerName)
    }
    
    // MARK: - Area Selection Tests
    
    func testAreaSelectionViewInitialization() {
        // Given
        let areaSelectionView = AreaSelectionView(viewModel: viewModel)
        
        // When - View is created
        // Then - Should not crash and should have proper initial state
        XCTAssertNotNil(areaSelectionView)
    }
    
    func testAreaSelectionModeChange() {
        // Given
        let testArea = CGRect(x: 100, y: 200, width: 800, height: 600)
        
        // When
        viewModel.updateCaptureType(.area(testArea))
        
        // Then
        if case .area(let area) = viewModel.recordingConfiguration.captureType {
            XCTAssertEqual(area, testArea)
        } else {
            XCTFail("Capture type should be area")
        }
    }
    
    func testAreaSelectionWithValidDimensions() {
        // Given
        let validArea = CGRect(x: 0, y: 0, width: 1920, height: 1080)
        
        // When
        viewModel.updateCaptureType(.area(validArea))
        
        // Then
        if case .area(let area) = viewModel.recordingConfiguration.captureType {
            XCTAssertEqual(area.width, 1920)
            XCTAssertEqual(area.height, 1080)
            XCTAssertEqual(area.origin.x, 0)
            XCTAssertEqual(area.origin.y, 0)
        } else {
            XCTFail("Capture type should be area")
        }
    }
    
    func testAreaSelectionWithMinimumDimensions() {
        // Given
        let minimumArea = CGRect(x: 50, y: 50, width: 50, height: 50)
        
        // When
        viewModel.updateCaptureType(.area(minimumArea))
        
        // Then
        if case .area(let area) = viewModel.recordingConfiguration.captureType {
            XCTAssertEqual(area, minimumArea)
        } else {
            XCTFail("Capture type should be area")
        }
    }
    
    // MARK: - Coordinate Conversion Tests
    
    func testQuartzToScreenCoordinateConversion() {
        // Given
        let quartzRect = CGRect(x: 100, y: 200, width: 800, height: 600)
        
        // When
        let screenRect = AreaSelectionView.convertQuartzToScreenCoordinates(quartzRect)
        
        // Then
        // Note: This test assumes a screen height, in real implementation this would use NSScreen.main
        XCTAssertEqual(screenRect.width, quartzRect.width)
        XCTAssertEqual(screenRect.height, quartzRect.height)
        XCTAssertEqual(screenRect.origin.x, quartzRect.origin.x)
        // Y coordinate should be flipped based on screen height
    }
    
    func testScreenToQuartzCoordinateConversion() {
        // Given
        let screenRect = CGRect(x: 100, y: 200, width: 800, height: 600)
        
        // When
        let quartzRect = AreaSelectionView.convertScreenToQuartzCoordinates(screenRect)
        
        // Then
        XCTAssertEqual(quartzRect.width, screenRect.width)
        XCTAssertEqual(quartzRect.height, screenRect.height)
        XCTAssertEqual(quartzRect.origin.x, screenRect.origin.x)
        // Y coordinate should be flipped based on screen height
    }
    
    // MARK: - Capture Mode Tests
    
    func testCaptureModeFromCaptureType() {
        // Test full screen
        let fullScreenMode = CaptureMode.from(.fullScreen)
        XCTAssertEqual(fullScreenMode, .fullScreen)
        
        // Test window
        let windowMode = CaptureMode.from(.window(123))
        XCTAssertEqual(windowMode, .window)
        
        // Test area
        let areaMode = CaptureMode.from(.area(CGRect(x: 0, y: 0, width: 100, height: 100)))
        XCTAssertEqual(areaMode, .area)
    }
    
    func testCaptureModeDisplayNames() {
        XCTAssertEqual(CaptureMode.fullScreen.displayName, "Full Screen")
        XCTAssertEqual(CaptureMode.window.displayName, "Window")
        XCTAssertEqual(CaptureMode.area.displayName, "Area")
    }
    
    func testCaptureModeDescriptions() {
        XCTAssertFalse(CaptureMode.fullScreen.description.isEmpty)
        XCTAssertFalse(CaptureMode.window.description.isEmpty)
        XCTAssertFalse(CaptureMode.area.description.isEmpty)
    }
    
    // MARK: - Integration Tests
    
    func testCaptureModeSelectionIntegration() {
        // Given
        let captureModeSelector = CaptureModeSelector(viewModel: viewModel)
        
        // When - View is created
        // Then - Should not crash
        XCTAssertNotNil(captureModeSelector)
        
        // Test mode changes
        viewModel.updateCaptureType(.fullScreen)
        XCTAssertEqual(CaptureMode.from(viewModel.recordingConfiguration.captureType), .fullScreen)
        
        viewModel.updateCaptureType(.window(456))
        XCTAssertEqual(CaptureMode.from(viewModel.recordingConfiguration.captureType), .window)
        
        viewModel.updateCaptureType(.area(CGRect(x: 0, y: 0, width: 800, height: 600)))
        XCTAssertEqual(CaptureMode.from(viewModel.recordingConfiguration.captureType), .area)
    }
    
    // MARK: - Resize Handle Tests
    
    func testResizeHandlePositions() {
        // Test all resize handle positions exist
        let allPositions = ResizeHandlePosition.allCases
        XCTAssertEqual(allPositions.count, 8)
        
        XCTAssertTrue(allPositions.contains(.topLeft))
        XCTAssertTrue(allPositions.contains(.topRight))
        XCTAssertTrue(allPositions.contains(.bottomLeft))
        XCTAssertTrue(allPositions.contains(.bottomRight))
        XCTAssertTrue(allPositions.contains(.top))
        XCTAssertTrue(allPositions.contains(.bottom))
        XCTAssertTrue(allPositions.contains(.left))
        XCTAssertTrue(allPositions.contains(.right))
    }
    
    // MARK: - Performance Tests
    
    func testWindowEnumerationPerformance() {
        measure {
            // Simulate window enumeration performance
            let windowList = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
            
            if let windowArray = windowList as? [[String: Any]] {
                var windowCount = 0
                for windowDict in windowArray {
                    if let _ = windowDict[kCGWindowNumber as String] as? CGWindowID,
                       let ownerName = windowDict[kCGWindowOwnerName as String] as? String,
                       ownerName != "Window Server" {
                        windowCount += 1
                    }
                }
                XCTAssertGreaterThanOrEqual(windowCount, 0)
            }
        }
    }
    
    func testCoordinateConversionPerformance() {
        measure {
            let testRects = (0..<1000).map { i in
                CGRect(x: CGFloat(i), y: CGFloat(i), width: 100, height: 100)
            }
            
            for rect in testRects {
                let _ = AreaSelectionView.convertQuartzToScreenCoordinates(rect)
                let _ = AreaSelectionView.convertScreenToQuartzCoordinates(rect)
            }
        }
    }
    
    // MARK: - Error Handling Tests
    
    func testWindowSelectionWithInvalidWindowID() {
        // Given
        let invalidWindowID: CGWindowID = 0
        
        // When
        viewModel.updateCaptureType(.window(invalidWindowID))
        
        // Then - Should not crash, configuration should be updated
        if case .window(let windowID) = viewModel.recordingConfiguration.captureType {
            XCTAssertEqual(windowID, invalidWindowID)
        } else {
            XCTFail("Capture type should be window")
        }
    }
    
    func testAreaSelectionWithZeroDimensions() {
        // Given
        let zeroArea = CGRect.zero
        
        // When
        viewModel.updateCaptureType(.area(zeroArea))
        
        // Then - Should not crash, configuration should be updated
        if case .area(let area) = viewModel.recordingConfiguration.captureType {
            XCTAssertEqual(area, zeroArea)
        } else {
            XCTFail("Capture type should be area")
        }
    }
    
    func testAreaSelectionWithNegativeDimensions() {
        // Given
        let negativeArea = CGRect(x: -100, y: -100, width: -200, height: -200)
        
        // When
        viewModel.updateCaptureType(.area(negativeArea))
        
        // Then - Should not crash, configuration should be updated
        if case .area(let area) = viewModel.recordingConfiguration.captureType {
            XCTAssertEqual(area, negativeArea)
        } else {
            XCTFail("Capture type should be area")
        }
    }
}