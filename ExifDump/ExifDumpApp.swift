import SwiftUI
import AppKit

@main
struct ExifDumpApp: App {
    @State private var isExifToolAvailable: Bool = false
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .commands {
            // Replace the default About item with a custom one
            CommandGroup(replacing: .appInfo) {
                Button {
                    openWindow(id: "about-window")
                } label: {
                    Text("About ExifDump")
                }
            }
        }

        // Add the custom About window scene
        Window("About ExifDump", id: "about-window") {
            AboutView()
        }
        .windowResizability(.contentSize)
    }
}
