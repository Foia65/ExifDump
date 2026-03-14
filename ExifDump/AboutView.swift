//
//  AboutView.swift
//  ExifDump
//
//  This view represents the About window of the app, displaying app icon, name, version info, and copyright.
//

import SwiftUI

struct AboutView: View {
    /// Computed property to fetch and format the app's version and build numbers from the Info.plist
    private var appVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "N/A"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "N/A"
        return "Version \(version) (\(build))"
    }

    var body: some View {
        VStack(spacing: 14) {
            // App icon displayed using the system application icon image
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 80, height: 80)
            
            // App name as a title
            Text("ExifDump")
                .font(.title)
            
            // App version information in a callout font
            Text(appVersion)
                .font(.callout)
            
            // Copyright information shown in a footnote font
            Text("© 2026 Foiasoft")
                .font(.footnote)
        }
        .padding()
        .frame(width: 300, height: 250)
    }
}

#Preview {
    AboutView()
}
