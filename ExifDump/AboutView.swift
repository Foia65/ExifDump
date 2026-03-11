import SwiftUI

struct AboutView: View {
    private var appVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "N/A"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "N/A"
        return "Version \(version) (\(build))"
    }

    var body: some View {
        VStack(spacing: 14) {
            // Display your app icon
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 80, height: 80)
            
            Text("ExifDump")
                .font(.title)
            
            Text(appVersion)
                .font(.callout)
            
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
