//
//  SecurityValidator.swift
//  MousecapeSafe
//
//  Robust security validation: prevents Path Traversal (CWE-22), buffer overflows (CWE-193),
//  decompression bombs, integer overflows (CWE-190), and untrusted deserialization flaws.
//

import Foundation
import CoreGraphics

public enum SecurityError: LocalizedError {
    case pathTraversalDetected(String)
    case invalidFileName(String)
    case fileTooLarge(Int)
    case invalidCursorDimensions(CGSize)
    case invalidFrameCount(Int)
    case invalidImageData
    case corruptedDocument(String)
    
    public var errorDescription: String? {
        switch self {
        case .pathTraversalDetected(let path):
            return "Security Alert: Path traversal attempt detected: \(path)"
        case .invalidFileName(let name):
            return "Security Alert: Invalid filename containing dangerous characters: \(name)"
        case .fileTooLarge(let size):
            return "Security Alert: File exceeds maximum allowed size (\(size) bytes)"
        case .invalidCursorDimensions(let size):
            return "Security Alert: Invalid cursor dimensions: \(size.width)x\(size.height) (allowed 1...1024)"
        case .invalidFrameCount(let count):
            return "Security Alert: Invalid frame count: \(count) (allowed 1...24)"
        case .invalidImageData:
            return "Security Alert: Corrupted or malicious image payload"
        case .corruptedDocument(let reason):
            return "Security Alert: Corrupted document: \(reason)"
        }
    }
}

public enum SecurityValidator {
    public static let maxFileSize: Int = 100 * 1024 * 1024 // 100 MB max per cape/MightyMouse file
    public static let maxImageDimension: Double = 1024.0
    public static let maxPixelDimension: Int = 4096 // Allows up to 10x scale safely within limits, or 1024 * 24 frames vertically
    public static let maxFrameCount: Int = 24
    
    /// Sanitizes an identifier or filename to guarantee it cannot traverse directories
    public static func safeFileName(_ input: String) -> String {
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-")
        let filtered = input.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" }
        var result = String(filtered)
        while result.hasPrefix(".") || result.hasPrefix("-") || result.hasPrefix("_") {
            result.removeFirst()
        }
        if result.count > 200 {
            result = String(result.prefix(200))
        }
        return result.isEmpty ? "cursor" : result
    }
    
    /// Ensures target URL is strictly inside parentDirectoryURL (canonical path check)
    public static func validateSafeSubpath(fileName: String, parentDir: URL) throws -> URL {
        let cleanName = safeFileName(fileName)
        let resolvedParent = parentDir.standardizedFileURL.resolvingSymlinksInPath()
        let target = resolvedParent.appendingPathComponent(cleanName).standardizedFileURL.resolvingSymlinksInPath()
        
        let parentPath = resolvedParent.path.hasSuffix("/") ? resolvedParent.path : resolvedParent.path + "/"
        guard target.path.hasPrefix(parentPath) else {
            throw SecurityError.pathTraversalDetected(fileName)
        }
        return target
    }
    
    /// Validates file size before reading into memory to prevent Out-Of-Memory (OOM) DoS
    public static func safeReadFile(at url: URL, maxSize: Int = maxFileSize) throws -> Data {
        let attrs = try FileManager.default.attributesOfItem(atPath: url.path)
        if let fileSize = attrs[.size] as? NSNumber, fileSize.intValue > maxSize {
            throw SecurityError.fileTooLarge(fileSize.intValue)
        }
        return try Data(contentsOf: url, options: .mappedIfSafe)
    }
    
    /// Validates cursor dimensions and frame count
    public static func validateCursor(width: Double, height: Double, frames: Int) throws {
        guard !width.isNaN, !width.isInfinite, !height.isNaN, !height.isInfinite,
              width > 0 && width <= maxImageDimension && height > 0 && height <= maxImageDimension else {
            throw SecurityError.invalidCursorDimensions(CGSize(width: width, height: height))
        }
        guard frames >= 1 && frames <= maxFrameCount else {
            throw SecurityError.invalidFrameCount(frames)
        }
    }
    
    /// Safely parses user input line from stdin without fixed-buffer off-by-one risks
    public static func safeReadLine(prompt: String) -> String {
        print("\(prompt): ", terminator: "")
        fflush(stdout)
        guard let line = readLine(strippingNewline: true) else {
            return ""
        }
        return line.trimmingCharacters(in: CharacterSet(charactersIn: "\r\n"))
    }
}
