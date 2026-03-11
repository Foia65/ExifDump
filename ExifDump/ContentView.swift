import SwiftUI
import Foundation
import MapKit
import QuickLookThumbnailing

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
}

struct ContentView: View {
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

    var body: some View {
        Group {
            if !exifToolAvailable {
                EmptyView()
            } else {
                mainContent
            }
        }
        .onAppear {
            if ExifToolHelper.exifToolPath() == nil {
                exifToolAvailable = false
                showExifToolMissingAlert = true
            }
        }
        .alert("ExifTool non trovato",
               isPresented: $showExifToolMissingAlert,
               actions: {
            Button("OK") {
                NSApp.terminate(nil)
            }
            Link("Sito ufficiale ExifTool", destination: URL(string: "https://exiftool.org")!)
        },
               message: {
            Text("Per analizzare i metadati delle foto è necessario installare ExifTool. Visita il sito ufficiale per scaricarlo.")
        })
    }
    
    var mainContent: some View {
        ZStack {
            VStack {
                // Drag & Drop area
                ZStack {
                    RoundedRectangle(cornerRadius: 10)
                        .strokeBorder(style: StrokeStyle(lineWidth: 2, dash: [5]))
                        .foregroundColor(.gray)
                        .frame(height: 150)
                    Text("Trascina qui una foto")
                        .foregroundColor(.gray)
                }
                .onDrop(of: ["public.file-url"], isTargeted: nil) { providers in
                    guard let provider = providers.first else { return false }
                    provider.loadItem(forTypeIdentifier: "public.file-url", options: nil) { item, error in
                        guard let data = item as? Data,
                              let url = NSURL(absoluteURLWithDataRepresentation: data, relativeTo: nil) as URL?
                        else { return }
                        
                        generaThumbnailConQuickLook(url: url)
                    }
                    return true
                }
                
                // Image/Thumbnail display
                if let image = droppedImage {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: 200)
                        .padding(.top)
                } else if let thumbnail = droppedThumbnail {
                    Image(nsImage: thumbnail)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: 200)
                        .padding(.top)
                }
                
                if metadata.isEmpty {
                    if let error = errorMessage {
                        Text(error)
                            .foregroundColor(.red)
                            .padding()
                    } else {
                        Text("Non ci sono metadata disponibili.")
                            .foregroundColor(.secondary)
                            .padding()
                    }
                } else {
                    // Search field
                    TextField("Cerca chiave o valore...", text: $searchText)
                        .textFieldStyle(RoundedBorderTextFieldStyle())
                        .padding(.horizontal)
                        .padding(.bottom)
                        .onChange(of: searchText) {
                            filterMetadata()
                        }
                    
                    HStack(alignment: .top) {
                        List(selection: $selectedCategory) {
                            ForEach(filteredMetadata.keys.sorted(), id: \.self) { cat in
                                Text(LocalizedStringKey(cat))
                                    .tag(cat)
                                    .font(Font.title2)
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
                                        .help(copiedKey == key ? "Copiato!" : "Copia")
                                    }
                                }
                            }
                        } else {
                            Text("Seleziona una categoria per vedere i dettagli")
                                .foregroundColor(.secondary)
                                .padding()
                        }
                    }
                    .padding(.top)
                    
                    if hasGPSData {
                        VStack(alignment: .leading) {
                            Picker("", selection: $selectedStyle) {
                                ForEach(MapStyleType.allCases, id: \.self) { style in
                                    Text(style.rawValue).tag(style)
                                }
                            }
                            .pickerStyle(.segmented)
                            .padding()
                            
                            if let coord = gpsCoordinate {
                                Map(
                                    initialPosition: .region(MKCoordinateRegion(center: coord, span: MKCoordinateSpan(latitudeDelta: 0.01, longitudeDelta: 0.01)))
                                ){
                                    Marker("Foto", coordinate: coord)
                                }
                                .frame(height: 400)
                                .cornerRadius(10)
                                .padding(.top)
                                .mapStyle(selectedStyle.mapStyle)
                            } else if let gpsError = gpsError {
                                Text(gpsError)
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
                    errorMessage = "Unable to load image or generate thumbnail."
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
                                gpsError = "Not possible to extract GPS coordinates"
                            }
                        } else {
                            hasGPSData = false
                            gpsCoordinate = nil
                            gpsError = nil
                            selectedCategory = metadataDict.keys.first
                        }
                        errorMessage = nil
                    } else {
                        errorMessage = "Failed to parse metadata."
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
