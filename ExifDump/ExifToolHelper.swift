import Foundation
import AppKit

/// Helper struct for managing system-installed ExifTool and parsing image metadata in standalone mode.
struct ExifToolHelper {
    /// Possible system paths where ExifTool might be installed.
    static let exifToolPaths = [
        "/usr/local/bin/exiftool",
        "/opt/homebrew/bin/exiftool",
        "/usr/bin/exiftool"
    ]
    
    /// Returns the path of ExifTool if it exists in the system, otherwise nil.
    static func exifToolPath() -> String? {
        for path in exifToolPaths where FileManager.default.fileExists(atPath: path) {
            return path
        }
        return nil
    }
    
    /// Parses the metadata of an image using ExifTool in JSON format.
    ///
    /// - Parameters:
    ///   - imageURL: The URL of the image file to parse.
    ///   - exifToolPath: The path to the ExifTool executable.
    /// - Returns: A tuple containing grouped metadata (excluding the "ExifTool" category) and the ExifTool version if available.
    static func parseMetadata(from imageURL: URL, exifToolPath: String) -> (metadata: [String: [String: String]]?, exifToolVersion: String?) {
        let task = Process()
        task.launchPath = exifToolPath
        // Arguments:
        // -a: Allow duplicate tags
        // -u: Extract unknown tags
        // -g1: Group tags by their first group name
        // -j: Output JSON format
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
        
        // Read data output from ExifTool process
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        let outputString = String(data: data, encoding: .utf8) ?? "<binary>"
        print("[ExifTool output]", outputString)
        print("ExifTool path: \(exifToolPath)")
        
        // Parse JSON output into an array of dictionaries
        guard let jsonArray = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]],
              let dict = jsonArray.first else {
            print("[ExifToolHelper] JSON output parsing error: \(outputString)")
            return (nil, nil)
        }
        
        // Extract ExifToolVersion from the "ExifTool" group, handling Int, Double, or String types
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
        
        // Build grouped metadata excluding the "ExifTool" group
        var grouped: [String: [String: String]] = [:]
        
        for (groupName, groupContent) in dict {
            // Skip the "ExifTool" group which contains metadata about the tool itself
            if groupName == "ExifTool" { continue }
            
            if let groupData = groupContent as? [String: Any] {
                var stringGroupData: [String: String] = [:]
                for (key, value) in groupData {
                    // Convert all values to strings for uniformity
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
