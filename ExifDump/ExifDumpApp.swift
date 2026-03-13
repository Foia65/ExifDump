import SwiftUI
import AppKit
//import PreferencesView

@main
struct ExifDumpApp: App {
    // Bridge AppKit file-open events into SwiftUI
    @NSApplicationDelegateAdaptor(AppFileOpenDelegate.self) private var appDelegate

    @State private var isExifToolAvailable: Bool = false
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(appDelegate)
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
