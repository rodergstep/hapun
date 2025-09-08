import SwiftUI

@main
struct ScreenRecorderApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                .alert("Error", isPresented: .constant(false)) {
                    Button("OK") { }
                } message: {
                    Text("An error occurred")
                }
        }
        .windowStyle(.hiddenTitleBar)
        .commands {
            // Remove default menu items we don't need
            CommandGroup(replacing: .newItem) { }
            CommandGroup(replacing: .undoRedo) { }
            CommandGroup(replacing: .pasteboard) { }
        }
    }
}