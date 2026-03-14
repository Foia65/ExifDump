//
//  AppFileOpenDelegate.swift
//
//  This delegate bridges AppKit file-open events to SwiftUI by publishing URLs
//  when files are opened, allowing SwiftUI views to respond accordingly.
//

import SwiftUI
import AppKit
import Combine

/// An NSApplicationDelegate that publishes file-open URLs to SwiftUI.
/// It listens for both legacy `openFile` calls and new `open urls` events,
/// and posts notifications for interested SwiftUI subscribers.
final class AppFileOpenDelegate: NSObject, NSApplicationDelegate, ObservableObject {
    
    /// The URL of a file requested to be opened, published for SwiftUI consumption.
    @Published var pendingOpenURL: URL? = nil
    
    /// Handles the legacy single file open request (`openFile`).
    /// - Parameter filename: The file path requested to open.
    /// - Returns: Always returns true to indicate the file was handled.
    func application(_ sender: NSApplication, openFile filename: String) -> Bool {
        let url = URL(fileURLWithPath: filename)
        // Assign the URL to the published property.
        self.pendingOpenURL = url
        print("[AppFileOpenDelegate] openFile: \(filename)")
        // Post notification on next runloop tick to ensure subscribers are ready.
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .didRequestOpenImageURL, object: url)
        }
        return true
    }
    
    /// Handles the newer multiple file open request (`open urls`).
    /// - Parameter urls: An array of file URLs requested to open.
    func application(_ application: NSApplication, open urls: [URL]) {
        guard let first = urls.first else { return }
        // Assign the first URL to the published property.
        self.pendingOpenURL = first
        print("[AppFileOpenDelegate] open urls: \(urls)")
        // Post notification on next runloop tick to ensure subscribers are ready.
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .didRequestOpenImageURL, object: first)
        }
    }
}

extension Notification.Name {
    /// Notification posted when a file URL is requested to be opened.
    static let didRequestOpenImageURL = Notification.Name("didRequestOpenImageURL")
}
