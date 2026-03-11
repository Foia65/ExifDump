import Foundation
import AppKit


// Helper per gestione ExifTool installato a livello di sistema e parsing dei metadati immagini (modalità stand-alone)
struct ExifToolHelper {
    // Percorsi possibili di ExifTool nel sistema
    static let exifToolPaths = [
        "/usr/local/bin/exiftool",
        "/opt/homebrew/bin/exiftool",
        "/usr/bin/exiftool"
    ]
    
    // Restituisce il path di ExifTool se presente nel sistema, altrimenti nil
    static func exifToolPath() -> String? {
        for path in exifToolPaths where FileManager.default.fileExists(atPath: path) {
            return path
        }
        return nil
    }
    
    // Parsa i metadati di una foto usando ExifTool in formato JSON
    // Restituisce i metadati raggruppati senza la categoria "ExifTool" e la versione salvata separatamente
    static func parseMetadata(from imageURL: URL, exifToolPath: String) -> (metadata: [String: [String: String]]?, exifToolVersion: String?) {
        let toolPath = exifToolPath
        let task = Process()
        task.launchPath = toolPath
        task.arguments = ["-a", "-u", "-g1", "-j", imageURL.path]
        
        let pipe = Pipe()
        task.standardOutput = pipe
        do {
            try task.run()
        } catch {
            print("[ExifToolHelper] task.run() failed: \(error)")
            return (nil, nil)
        }
        task.waitUntilExit()
        
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        let outputString = String(data: data, encoding: .utf8) ?? "<binary>"
        print("[ExifTool output]", outputString)
        print("ExifTool path: \(exifToolPath)")
        
        // Parse dell'output JSON
        guard let jsonArray = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]],
              let dict = jsonArray.first else {
            print("[ExifToolHelper] Errore JSON output: \(outputString)")
            return (nil, nil)
        }
        
        // Estrai ExifToolVersion - gestisce tutti i tipi numerici e stringa
        var exifToolVersion: String? = nil
        
        if let exifToolGroup = dict["ExifTool"] as? [String: Any] {
            if let versionNum = exifToolGroup["ExifToolVersion"] as? Int {
                exifToolVersion = "\(versionNum)"
            } else if let versionDouble = exifToolGroup["ExifToolVersion"] as? Double {
                exifToolVersion = "\(versionDouble)"
            } else if let versionStr = exifToolGroup["ExifToolVersion"] as? String {
                exifToolVersion = versionStr
            }
        }
        
        print("[DEBUG] Extracted ExifToolVersion: '\(exifToolVersion ?? "NOT FOUND")'")
        
        // Costruisci i metadati raggruppati escludendo "ExifTool"
        var grouped: [String: [String: String]] = [:]
        
        for (groupName, groupContent) in dict {
            // Salta il gruppo "ExifTool"
            if groupName == "ExifTool" { continue }
            
            if let groupData = groupContent as? [String: Any] {
                var stringGroupData: [String: String] = [:]
                for (key, value) in groupData {
                    if let stringValue = value as? String {
                        stringGroupData[key] = stringValue
                    } else {
                        stringGroupData[key] = String(describing: value)
                    }
                }
                grouped[groupName] = stringGroupData
            }
        }
        
        return (grouped, exifToolVersion)
    }
}
