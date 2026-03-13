import SwiftUI
import AppKit
import Combine

final class AppFileOpenDelegate: NSObject, NSApplicationDelegate, ObservableObject {
    // We'll publish the pending URL to let SwiftUI pick it up on launch
    @Published var pendingOpenURL: URL? = nil
    
    func application(_ sender: NSApplication, openFile filename: String) -> Bool {
        let url = URL(fileURLWithPath: filename)
        // Only accept files (basic check). You might refine by UTI if needed.
        self.pendingOpenURL = url
        print("[AppFileOpenDelegate] openFile: \(filename)")
        // Post on next runloop tick to ensure SwiftUI subscribers are installed
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .didRequestOpenImageURL, object: url)
        }
        return true
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        guard let first = urls.first else { return }
        self.pendingOpenURL = first
        print("[AppFileOpenDelegate] open urls: \(urls)")
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .didRequestOpenImageURL, object: first)
        }
    }
}

extension Notification.Name {
    static let didRequestOpenImageURL = Notification.Name("didRequestOpenImageURL")
}
