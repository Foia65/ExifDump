//
//  ContentView.swift
//  Photo Metadata Explorer
//
//  This view provides the main user interface for importing a photo,
//  displaying its metadata extracted via ExifTool, and showing GPS
//  location on a map if available. It also handles drag & drop of image files,
//  metadata searching and filtering, and map style selection.
//

import SwiftUI
import Foundation
import MapKit
import QuickLookThumbnailing
import Combine

/// Enum to represent selectable map styles with associated MapKit MapStyle values.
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
    
    // MARK: - Environment
    
    @EnvironmentObject private var appDelegate: AppFileOpenDelegate
    
    // MARK: - State Variables
    
    @State private var lastOpenedURL: URL? = nil
    
    @State private var droppedImage: NSImage? = nil
    @State private var droppedThumbnail: NSImage? = nil
    
    /// Full metadata dictionary parsed from the image.
    @State private var metadata: [String: [String: String]] = [:]
    
    /// Filtered metadata based on search text.
    @State private var filteredMetadata: [String: [String: String]] = [:]
    
    @State private var exifToolVersion: String? = nil
    
    /// Currently selected metadata category to show details for.
    @State private var selectedCategory: String? = nil
    
    @State private var errorMessage: String? = nil
    
    /// Indicates if GPS data is present in metadata.
    @State private var hasGPSData: Bool = false
    
    @State private var gpsError: String? = nil
    
    /// Parsed GPS coordinate extracted from metadata.
    @State private var gpsCoordinate: CLLocationCoordinate2D? = nil
    
    /// Keeps track of which metadata key was last copied to clipboard.
    @State private var copiedKey: String? = nil
    
    /// Text input for filtering metadata keys and values.
    @State private var searchText: String = ""
    
    /// Controls display of ExifTool missing alert.
    @State private var showExifToolMissingAlert: Bool = false
    
    /// Tracks availability of ExifTool executable.
    @State private var exifToolAvailable: Bool = true
    
    /// User-selected map style for GPS coordinate display.
    @State private var selectedStyle: MapStyleType = .explore
    
    /// Indicates if drag-and-drop target area is currently active.
    @State private var isTargeted = false

    // MARK: - Body
    
    var body: some View {
        ZStack {
            // Transparent background to catch alert presentation.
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
            
            // Show main content only if ExifTool is available
            if exifToolAvailable {
                mainContent
            }
        }
        // Minimum window size depends on ExifTool availability
        .frame(
            minWidth: exifToolAvailable ? 600 : 0,
            minHeight: exifToolAvailable ? 400 : 0
        )
        .onAppear {
            // Check for ExifTool executable presence on app launch
            if ExifToolHelper.exifToolPath() == nil {
                exifToolAvailable = false
                showExifToolMissingAlert = true
                
                // Shrink and center window to avoid it hiding behind alert
                DispatchQueue.main.async {
                    NSApp.mainWindow?.setContentSize(NSSize(width: 1, height: 1))
                    NSApp.mainWindow?.center()
                }
            } else if let pending = appDelegate.pendingOpenURL, pending != lastOpenedURL {
                // Handle any pending image file passed from outside the app
                lastOpenedURL = pending
                generaThumbnailConQuickLook(url: pending)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .didRequestOpenImageURL)) { output in
            // Receive notifications for new image URL requests and update UI accordingly
            if let url = output.object as? URL, url != lastOpenedURL {
                lastOpenedURL = url
                generaThumbnailConQuickLook(url: url)
            }
        }
    }
    
    // MARK: - Main Content View
    
    /// The primary UI shown when ExifTool is available:
    /// - Drag & Drop area for images
    /// - Metadata display with search and category selection
    /// - GPS map display if coordinates exist
    ///
    var mainContent: some View {
        ZStack {
            VStack {
                // MARK: Drag & Drop Area
                
                ZStack {
                    RoundedRectangle(cornerRadius: 10)
                        .strokeBorder(isTargeted ? Color.accentColor : Color.gray,
                                      style: StrokeStyle(lineWidth: 2, dash: [5]))
                        .background {
                            Color.clear.background(.ultraThinMaterial)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    
                    // Show full image if available, else show generated thumbnail, else prompt text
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
                        Text(LocalizedStringKey("Drag a photo here")) // Instructional prompt
                            .foregroundColor(.gray)
                    }
                }
                .frame(height: 150)
                .padding(.bottom, 18)
                .onDrop(of: ["public.file-url"], isTargeted: $isTargeted) { providers in
                    // Handle drag & drop of file URLs
                    guard let provider = providers.first else { return false }
                    provider.loadItem(forTypeIdentifier: "public.file-url", options: nil) { item, error in
                        guard let data = item as? Data,
                              let url = NSURL(absoluteURLWithDataRepresentation: data, relativeTo: nil) as URL? else {
                            return
                        }
                        
                        // Generate thumbnail and parse metadata for dropped file
                        generaThumbnailConQuickLook(url: url)
                    }
                    return true
                }
                
                // MARK: Metadata Display
                
                if metadata.isEmpty {
                    // Show error or no metadata message when nothing is loaded
                    if let error = errorMessage {
                        Text(error)
                            .foregroundColor(.red)
                            .padding()
                    } else {
                        Text(LocalizedStringKey("No metadata available."))
                            .foregroundColor(.secondary)
                            .padding()
                    }
                } else {
                    // Search field to filter metadata keys and values
                    TextField(LocalizedStringKey("Search for key or value..."), text: $searchText)
                        .textFieldStyle(RoundedBorderTextFieldStyle())
                        .onChange(of: searchText) {
                            filterMetadata()
                        }
                    
                    // Horizontal layout showing categories and their metadata details
                    HStack(alignment: .top) {
                        // Category list with selection binding
                        List(selection: $selectedCategory) {
                            ForEach(filteredMetadata.keys.sorted(), id: \.self) { cat in
                                Text(LocalizedStringKey(cat))
                                    .tag(cat)
                                    .font(Font.title3)
                            }
                        }
                        .frame(width: 250)
                        
                        // Detail list showing key-value metadata pairs for selected category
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
                                            // Copy metadata value to clipboard and show confirmation briefly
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
                                        .help(copiedKey == key ? LocalizedStringKey("Copied!") : LocalizedStringKey("Copy"))
                                    }
                                }
                            }
                        } else {
                            // Prompt when no category is selected
                            Text(LocalizedStringKey("Select a category to see details"))
                                .foregroundColor(.secondary)
                                .padding()
                        }
                    }
                    
                    // MARK: GPS and Map Display
                    
                    if hasGPSData {
                        VStack(alignment: .leading) {
                            // Show map style picker only if valid GPS coordinate exists
                            if gpsCoordinate != nil {
                                Picker("", selection: $selectedStyle) {
                                    ForEach(MapStyleType.allCases, id: \.self) { style in
                                        Text(style.localizedName).tag(style)
                                    }
                                }
                                .pickerStyle(.segmented)
                                .padding()
                            }
                            
                            // Show map with marker if coordinates exist
                            if let coord = gpsCoordinate {
                                Map(
                                    initialPosition: .region(MKCoordinateRegion(center: coord,
                                                                               span: MKCoordinateSpan(latitudeDelta: 0.01,
                                                                                                     longitudeDelta: 0.01)))
                                ) {
                                    Marker(LocalizedStringKey("Photo"), coordinate: coord)
                                }
                                .frame(height: 400)
                                .cornerRadius(10)
                                .padding(.top)
                                .mapStyle(selectedStyle.mapStyle)
                            }
                            // Show error message if coordinates extraction failed
                            else if let gpsError = gpsError {
                                Text(LocalizedStringKey("Unable to extract GPS coordinates"))
                                    .foregroundColor(.orange)
                                    .padding(.vertical)
                            }
                            
                            // Show ExifTool version info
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
    
    // MARK: - Helper Methods
    
    /// Generate a thumbnail for the image at given URL using QuickLookThumbnailing.
    /// Also resets UI state and triggers metadata parsing.
    private func generaThumbnailConQuickLook(url: URL) {
        print("[DEBUG] Generating thumbnail with QuickLookThumbnailing for URL: \(url)")
        let size = CGSize(width: 400, height: 400)
        let scale = NSScreen.main?.backingScaleFactor ?? 2
        let request = QLThumbnailGenerator.Request(fileAt: url, size: size, scale: scale, representationTypes: .all)
        
        QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { thumbnail, error in
            DispatchQueue.main.async {
                if let thumb = thumbnail?.nsImage {
                    // Use generated thumbnail image
                    droppedImage = nil
                    droppedThumbnail = thumb
                    errorMessage = nil
                } else {
                    // Failed to generate thumbnail or load image
                    droppedImage = nil
                    droppedThumbnail = nil
                    errorMessage = NSLocalizedString("Unable to load image or generate thumbnail.", comment: "Error when image or thumbnail cannot be loaded")
                }
                // Reset GPS and metadata state for new image
                gpsCoordinate = nil
                gpsError = nil
                selectedCategory = nil
                hasGPSData = false
                searchText = ""
                
                // Asynchronously parse metadata from file
                parseMetadata(for: url)
            }
        }
    }
    
    /// Parse metadata from the given image URL using ExifTool helper.
    /// Updates relevant state variables with parsed data.
    private func parseMetadata(for url: URL) {
        guard let exifToolPath = ExifToolHelper.exifToolPath() else { return }
        
        // Perform parsing on background thread to avoid UI blocking
        DispatchQueue.global(qos: .userInitiated).async {
            let (parsedMetadata, version) = ExifToolHelper.parseMetadata(from: url, exifToolPath: exifToolPath)
            DispatchQueue.main.async {
                if let metadataDict = parsedMetadata {
                    metadata = metadataDict
                    filteredMetadata = metadataDict
                    exifToolVersion = version
                    
                    // Check for GPS data presence and extract coordinates if possible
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
                        // No GPS data found
                        hasGPSData = false
                        gpsCoordinate = nil
                        gpsError = nil
                        selectedCategory = metadataDict.keys.first
                    }
                    errorMessage = nil
                } else {
                    // Parsing failure: clear all state and show error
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
    
    /// Filter metadata dictionary based on search text matching keys or values.
    /// Updates filteredMetadata and adjusts selected category if needed.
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
        
        // Ensure selected category is still valid after filtering
        if let currentCategory = selectedCategory,
           filteredMetadata[currentCategory] == nil {
            selectedCategory = filteredMetadata.keys.first
        }
    }
    
    /// Extracts GPS coordinates from GPS metadata dictionary if possible.
    ///
    /// - Returns: CLLocationCoordinate2D if valid coordinates found, else nil.
    private func extractGPSCoordinates(from metadata: [String: String]) -> CLLocationCoordinate2D? {
        // Parse coordinate string in degrees, minutes, seconds or decimal format,
        // applying correct sign based on reference (N/S/E/W)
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
                print("[GPS] Parsing failed for value: \(value)")
                return nil
            }
            let degrees = Double(value[degRange])!
            let minutes = Double(value[minRange])!
            let seconds = Double(value[secRange])!
            let sign = (ref == "S" || ref == "W" || ref == "South" || ref == "West") ? -1.0 : 1.0
            return sign * (degrees + minutes / 60.0 + seconds / 3600.0)
        }

        // Extract latitude and longitude strings and their respective references
        guard let latStr = metadata["GPSLatitude"],
              let lonStr = metadata["GPSLongitude"],
              let latRef = metadata["GPSLatitudeRef"],
              let lonRef = metadata["GPSLongitudeRef"],
              let lat = parseCoordinate(latStr, ref: latRef),
              let lon = parseCoordinate(lonStr, ref: lonRef)
        else {
            print("[GPS] Missing keys. Available keys: \(metadata.keys.sorted())")
            return nil
        }

        return CLLocationCoordinate2D(latitude: lat, longitude: lon)
    }
}

#Preview {
    ContentView()
}

