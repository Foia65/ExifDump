import SwiftUI
import Foundation
import MapKit
import QuickLookThumbnailing
import Combine

enum MapStyleType: String, CaseIterable {
    case explore = "Explore"
    case satellite = "Satellite"
    
    var mapStyle: MapStyle {
        switch self {
        case .explore:
            return .standard(elevation: .realistic)
        case .satellite:
            return .imagery(elevation: .realistic)
        }
    }
    
    var localizedName: LocalizedStringKey {
        LocalizedStringKey(self.rawValue)
    }
}

struct ContentView: View {
    
    @EnvironmentObject private var appDelegate: AppFileOpenDelegate
    @State private var lastOpenedURL: URL? = nil
    
    @State private var droppedImage: NSImage? = nil
    @State private var droppedThumbnail: NSImage? = nil
    @State private var metadata: [String: [String: String]] = [:]
    @State private var filteredMetadata: [String: [String: String]] = [:]
    @State private var exifToolVersion: String? = nil
    @State private var selectedCategory: String? = nil
    @State private var errorMessage: String? = nil
    @State private var hasGPSData: Bool = false
    @State private var gpsError: String? = nil
    @State private var gpsCoordinate: CLLocationCoordinate2D? = nil
    @State private var copiedKey: String? = nil
    @State private var searchText: String = ""
    
    @State private var showExifToolMissingAlert: Bool = false
    @State private var exifToolAvailable: Bool = true
    
    @State private var selectedStyle: MapStyleType = .explore
    @State private var isTargeted = false

    var body: some View {
        ZStack {
            Color.clear
                .alert(
                    NSLocalizedString("ExifTool not found", comment: "Alert title when ExifTool is missing"),
                    isPresented: $showExifToolMissingAlert,
                    actions: {
                        Button(LocalizedStringKey("OK")) {
                            NSApp.terminate(nil)
                        }
                        Link(LocalizedStringKey("Official ExifTool Website"),
                             destination: URL(string: "https://exiftool.org")!)
                    },
                    message: {
                        Text(NSLocalizedString(
                            "To analyze photo metadata you must install ExifTool. Visit the official website to download it.",
                            comment: "Alert message when ExifTool is missing"
                        ))
                    }
                )

            if exifToolAvailable {
                mainContent
            }
        }
        .frame(
            minWidth: exifToolAvailable ? 600 : 0,
            minHeight: exifToolAvailable ? 400 : 0
        )
        .onAppear {
            if ExifToolHelper.exifToolPath() == nil {
                exifToolAvailable = false
                showExifToolMissingAlert = true
                // Shrink the window so it doesn't appear behind the alert
                DispatchQueue.main.async {
                    NSApp.mainWindow?.setContentSize(NSSize(width: 1, height: 1))
                    NSApp.mainWindow?.center()
                }
            } else if let pending = appDelegate.pendingOpenURL, pending != lastOpenedURL {
                lastOpenedURL = pending
                generaThumbnailConQuickLook(url: pending)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .didRequestOpenImageURL)) { output in
            if let url = output.object as? URL, url != lastOpenedURL {
                lastOpenedURL = url
                generaThumbnailConQuickLook(url: url)
            }
        }
    }
    
    
    
    var mainContent: some View {
        ZStack {
            VStack {
                // Drag & Drop area with image/thumbnail background
                ZStack {
                    RoundedRectangle(cornerRadius: 10)
                        .strokeBorder(isTargeted ? Color.accentColor : Color.gray, style: StrokeStyle(lineWidth: 2, dash: [5]))
                        .background {
                            Color.clear.background(.ultraThinMaterial)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    
                    if let image = droppedImage {
                        Image(nsImage: image)
                            .resizable()
                            .scaledToFit()
                            .frame(height: 130)
                            .padding(.vertical, 14)
                    } else if let thumbnail = droppedThumbnail {
                        Image(nsImage: thumbnail)
                            .resizable()
                            .scaledToFit()
                            .frame(height: 130)
                            .padding(.vertical, 14)
                    } else {
                        Text(LocalizedStringKey("Drag a photo here")) // Localization key
                            .foregroundColor(.gray)
                    }
                }
                .frame(height: 150)
                .padding(.bottom, 18)
                .onDrop(of: ["public.file-url"], isTargeted: $isTargeted) { providers in
                    guard let provider = providers.first else { return false }
                    provider.loadItem(forTypeIdentifier: "public.file-url", options: nil) { item, error in
                        guard let data = item as? Data,
                              let url = NSURL(absoluteURLWithDataRepresentation: data, relativeTo: nil) as URL?
                        else { return }
                        
                        generaThumbnailConQuickLook(url: url)
                    }
                    return true
                }
                
                if metadata.isEmpty {
                    if let error = errorMessage {
                        Text(error)
                            .foregroundColor(.red)
                            .padding()
                    } else {
                        Text(LocalizedStringKey("No metadata available.")) // Localization key
                            .foregroundColor(.secondary)
                            .padding()
                    }
                } else {
                    TextField(LocalizedStringKey("Search for key or value..."), text: $searchText) // Localization key
                        .textFieldStyle(RoundedBorderTextFieldStyle())
                       // .border(Color.gray, width: 1)
                        .onChange(of: searchText) {
                            filterMetadata()
                        }
                    
                    HStack(alignment: .top) {
                        List(selection: $selectedCategory) {
                            ForEach(filteredMetadata.keys.sorted(), id: \.self) { cat in
                                Text(LocalizedStringKey(cat))
                                    .tag(cat)
                                    .font(Font.title3)
                            }
                        }
                        .frame(width: 250)
                        
                        if let category = selectedCategory,
                           let details = filteredMetadata[category] {
                            List {
                                ForEach(details.sorted(by: { $0.key < $1.key }), id: \.key) { key, value in
                                    HStack {
                                        Text(key)
                                        Spacer()
                                        Text(value)
                                            .foregroundColor(.secondary)
                                        Button(action: {
                                            NSPasteboard.general.clearContents()
                                            NSPasteboard.general.setString(value, forType: .string)
                                            
                                            withAnimation {
                                                copiedKey = key
                                            }
                                            
                                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                                                withAnimation {
                                                    copiedKey = nil
                                                }
                                            }
                                        }) {
                                            Image(systemName: copiedKey == key ? "checkmark" : "doc.on.doc")
                                                .foregroundColor(copiedKey == key ? .green : .accentColor)
                                        }
                                        .buttonStyle(.borderless)
                                        .help(copiedKey == key ? LocalizedStringKey("Copied!") : LocalizedStringKey("Copy")) // Localization keys
                                    }
                                }
                            }
                        } else {
                            Text(LocalizedStringKey("Select a category to see details")) // Localization key
                                .foregroundColor(.secondary)
                                .padding()
                        }
                    }
                    
                    if hasGPSData {
                        VStack(alignment: .leading) {
                            if gpsCoordinate != nil {
                                Picker("", selection: $selectedStyle) {
                                    ForEach(MapStyleType.allCases, id: \.self) { style in
                                        Text(style.localizedName).tag(style) // Localization via enum raw value keys
                                    }
                                }
                                .pickerStyle(.segmented)
                                .padding()
                            }
                            
                            if let coord = gpsCoordinate {
                                Map(
                                    initialPosition: .region(MKCoordinateRegion(center: coord, span: MKCoordinateSpan(latitudeDelta: 0.01, longitudeDelta: 0.01)))
                                ){
                                    Marker(LocalizedStringKey("Photo"), coordinate: coord) // Localization key
                                }
                                .frame(height: 400)
                                .cornerRadius(10)
                                .padding(.top)
                                .mapStyle(selectedStyle.mapStyle)
                            } else if let gpsError = gpsError {
                                Text(LocalizedStringKey("Unable to extract GPS coordinates")) // Localization key replacing "Not possible to extract GPS coordinates"
                                    .foregroundColor(.orange)
                                    .padding(.vertical)
                            }
                            
                            if let version = exifToolVersion {
                                Text("ExifTool v\(version)")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                    .padding(.top)
                            }
                        }
                        .padding(.top)
                    }
                }
                Spacer()
            }
            .padding()
        }
    }
    
    private func generaThumbnailConQuickLook(url: URL) {
        print("[DEBUG] Generating thumbnail with QuickLookThumbnailing for URL: \(url)")
        let size = CGSize(width: 400, height: 400)
        let scale = NSScreen.main?.backingScaleFactor ?? 2
        let request = QLThumbnailGenerator.Request(fileAt: url, size: size, scale: scale, representationTypes: .all)
        
        QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { thumbnail, error in
            DispatchQueue.main.async {
                if let thumb = thumbnail?.nsImage {
                    droppedImage = nil
                    droppedThumbnail = thumb
                    errorMessage = nil
                } else {
                    droppedImage = nil
                    droppedThumbnail = nil
                    errorMessage = NSLocalizedString("Unable to load image or generate thumbnail.", comment: "Error when image or thumbnail cannot be loaded")
                }
                gpsCoordinate = nil
                gpsError = nil
                selectedCategory = nil
                hasGPSData = false
                searchText = ""
                
                parseMetadata(for: url)
            }
        }
    }
    
    private func parseMetadata(for url: URL) {
        if let exifToolPath = ExifToolHelper.exifToolPath() {
            DispatchQueue.global(qos: .userInitiated).async {
                let (parsedMetadata, version) = ExifToolHelper.parseMetadata(from: url, exifToolPath: exifToolPath)
                DispatchQueue.main.async {
                    if let metadataDict = parsedMetadata {
                        metadata = metadataDict
                        filteredMetadata = metadataDict
                        exifToolVersion = version
                        
                        if let gpsData = metadataDict["GPS"] {
                            selectedCategory = "GPS"
                            hasGPSData = true
                            if let gpsCoords = extractGPSCoordinates(from: gpsData) {
                                gpsCoordinate = gpsCoords
                                gpsError = nil
                            } else {
                                gpsCoordinate = nil
                                gpsError = NSLocalizedString("Unable to extract GPS coordinates", comment: "Error when GPS coordinates cannot be extracted")
                            }
                        } else {
                            hasGPSData = false
                            gpsCoordinate = nil
                            gpsError = nil
                            selectedCategory = metadataDict.keys.first
                        }
                        errorMessage = nil
                    } else {
                        errorMessage = NSLocalizedString("Failed to parse metadata.", comment: "Error when metadata parsing fails")
                        metadata = [:]
                        filteredMetadata = [:]
                        exifToolVersion = nil
                        selectedCategory = nil
                        hasGPSData = false
                        gpsCoordinate = nil
                        gpsError = nil
                    }
                }
            }
        }
    }
    
    private func filterMetadata() {
        if searchText.isEmpty {
            filteredMetadata = metadata
        } else {
            var filtered = [String: [String: String]]()
            
            for (category, details) in metadata {
                let filteredDetails = details.filter { key, value in
                    key.localizedCaseInsensitiveContains(searchText) ||
                    value.localizedCaseInsensitiveContains(searchText)
                }
                
                if !filteredDetails.isEmpty {
                    filtered[category] = filteredDetails
                }
            }
            
            filteredMetadata = filtered
        }
        
        if let currentCategory = selectedCategory,
           filteredMetadata[currentCategory] == nil {
            selectedCategory = filteredMetadata.keys.first
        }
    }
    
    private func extractGPSCoordinates(from metadata: [String: String]) -> CLLocationCoordinate2D? {
        func parseCoordinate(_ value: String, ref: String) -> Double? {
            if let d = Double(value) {
                let sign = (ref == "S" || ref == "W" || ref == "South" || ref == "West") ? -1.0 : 1.0
                return sign * d
            }
            let pattern = #"(\d+)\s+deg\s+(\d+)'\s+([\d.]+)"#
            guard let regex = try? NSRegularExpression(pattern: pattern),
                  let match = regex.firstMatch(in: value, range: NSRange(value.startIndex..., in: value)),
                  let degRange = Range(match.range(at: 1), in: value),
                  let minRange = Range(match.range(at: 2), in: value),
                  let secRange = Range(match.range(at: 3), in: value)
            else {
                print("[GPS] Parsing fallito per: \(value)")
                return nil
            }
            let degrees = Double(value[degRange])!
            let minutes = Double(value[minRange])!
            let seconds = Double(value[secRange])!
            let sign = (ref == "S" || ref == "W" || ref == "South" || ref == "West") ? -1.0 : 1.0
            return sign * (degrees + minutes / 60.0 + seconds / 3600.0)
        }

        guard let latStr = metadata["GPSLatitude"],
              let lonStr = metadata["GPSLongitude"],
              let latRef = metadata["GPSLatitudeRef"],
              let lonRef = metadata["GPSLongitudeRef"],
              let lat = parseCoordinate(latStr, ref: latRef),
              let lon = parseCoordinate(lonStr, ref: lonRef)
        else {
            print("[GPS] Chiavi mancanti. Keys disponibili: \(metadata.keys.sorted())")
            return nil
        }

        return CLLocationCoordinate2D(latitude: lat, longitude: lon)
    }
}

#Preview {
    ContentView()
}

