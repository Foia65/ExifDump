//
// ExifDumpApp.swift
// Entry point of the app and scene configuration.
//

import SwiftUI
import AppKit
//import PreferencesView

@main
struct ExifDumpApp: App {
    // Bridge AppKit file-open events into SwiftUI using an application delegate adaptor
    @NSApplicationDelegateAdaptor(AppFileOpenDelegate.self) private var appDelegate

    @State private var isExifToolAvailable: Bool = false
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        // Main app window showing the primary content view
        WindowGroup {
            ContentView()
                .environmentObject(appDelegate)
        }
        .commands {
            // Replace the default About menu item with a custom "About ExifDump" button
            CommandGroup(replacing: .appInfo) {
                Button {
                    openWindow(id: "about-window")
                } label: {
                    Text("About ExifDump")
                }
            }
        }

        // Define a separate About window scene with fixed content size
        Window("About ExifDump", id: "about-window") {
            AboutView()
        }
        .windowResizability(.contentSize)
    }
}
