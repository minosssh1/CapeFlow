//
//  Models.swift
//  MousecapeSafe
//
//  Strongly typed, validated data structures for .cape packages and library management.
//

import Foundation
import CoreGraphics
import AppKit

public enum CursorScaleSlot: Int, CaseIterable, Identifiable {
    case x1 = 100
    case x2 = 200
    case x5 = 500
    case x10 = 1000
    
    public var id: Int { rawValue }
    public var multiplier: Double { Double(rawValue) / 100.0 }
    public var label: String {
        switch self {
        case .x1: return "1x"
        case .x2: return "2x"
        case .x5: return "5x"
        case .x10: return "10x"
        }
    }
}

public struct SafeCursorItem: Identifiable, Hashable {
    public let id: UUID
    public var identifier: String
    public var frameCount: Int
    public var frameDuration: Double
    public var hotSpotX: Double
    public var hotSpotY: Double
    public var pointsWide: Double
    public var pointsHigh: Double
    /// Scale slot (100, 200, 500, 1000, or custom integer scale*100) -> PNG/TIFF Data
    public var scaledRepresentations: [Int: Data]
    
    public var displayName: String {
        return CursorCatalog.name(for: identifier)
    }
    
    public var hotSpot: CGPoint {
        get { CGPoint(x: hotSpotX, y: hotSpotY) }
        set { hotSpotX = newValue.x; hotSpotY = newValue.y }
    }
    
    public var size: CGSize {
        get { CGSize(width: pointsWide, height: pointsHigh) }
        set { pointsWide = newValue.width; pointsHigh = newValue.height }
    }
    
    /// Ordered list of representation datas for serialization and CGS registration
    public var representations: [Data] {
        return scaledRepresentations.keys.sorted().compactMap { scaledRepresentations[$0] }
    }
    
    public init(
        id: UUID = UUID(),
        identifier: String = UUID().uuidString,
        frameCount: Int = 1,
        frameDuration: Double = 1.0,
        hotSpot: CGPoint = .zero,
        size: CGSize = CGSize(width: 32, height: 32),
        representations: [Data] = []
    ) {
        self.id = id
        self.identifier = identifier
        self.frameCount = max(1, min(24, frameCount))
        self.frameDuration = (frameDuration > 0 && !frameDuration.isNaN && !frameDuration.isInfinite) ? frameDuration : 1.0
        self.hotSpotX = (hotSpot.x.isNaN || hotSpot.x.isInfinite) ? 0 : hotSpot.x
        self.hotSpotY = (hotSpot.y.isNaN || hotSpot.y.isInfinite) ? 0 : hotSpot.y
        self.pointsWide = (size.width > 0 && !size.width.isNaN && !size.width.isInfinite) ? min(1024, size.width) : 32
        self.pointsHigh = (size.height > 0 && !size.height.isNaN && !size.height.isInfinite) ? min(1024, size.height) : 32
        
        var map: [Int: Data] = [:]
        for (idx, data) in representations.enumerated() {
            if let rep = NSBitmapImageRep(data: data), self.pointsWide > 0 {
                let scale = Int(round((Double(rep.pixelsWide) / self.pointsWide) * 100.0))
                let slot = scale > 0 ? scale : ((idx + 1) * 100)
                map[slot] = data
            } else {
                map[(idx + 1) * 100] = data
            }
        }
        self.scaledRepresentations = map
    }
    
    public init(
        id: UUID = UUID(),
        identifier: String,
        frameCount: Int,
        frameDuration: Double,
        hotSpot: CGPoint,
        size: CGSize,
        scaledRepresentations: [Int: Data]
    ) {
        self.id = id
        self.identifier = identifier
        self.frameCount = max(1, min(24, frameCount))
        self.frameDuration = (frameDuration > 0 && !frameDuration.isNaN && !frameDuration.isInfinite) ? frameDuration : 1.0
        self.hotSpotX = (hotSpot.x.isNaN || hotSpot.x.isInfinite) ? 0 : hotSpot.x
        self.hotSpotY = (hotSpot.y.isNaN || hotSpot.y.isInfinite) ? 0 : hotSpot.y
        self.pointsWide = (size.width > 0 && !size.width.isNaN && !size.width.isInfinite) ? min(1024, size.width) : 32
        self.pointsHigh = (size.height > 0 && !size.height.isNaN && !size.height.isInfinite) ? min(1024, size.height) : 32
        self.scaledRepresentations = scaledRepresentations
    }
    
    public func toDictionary() -> [String: Any] {
        return [
            "FrameCount": frameCount,
            "FrameDuration": frameDuration,
            "HotSpotX": hotSpotX,
            "HotSpotY": hotSpotY,
            "PointsWide": pointsWide,
            "PointsHigh": pointsHigh,
            "Representations": representations
        ]
    }
    
    public static func fromDictionary(identifier: String, dict: [String: Any]) throws -> SafeCursorItem {
        let rawFC = (dict["FrameCount"] as? NSNumber)?.intValue ?? 1
        let rawFD = (dict["FrameDuration"] as? NSNumber)?.doubleValue ?? 1.0
        let rawHX = (dict["HotSpotX"] as? NSNumber)?.doubleValue ?? 0.0
        let rawHY = (dict["HotSpotY"] as? NSNumber)?.doubleValue ?? 0.0
        let rawPW = (dict["PointsWide"] as? NSNumber)?.doubleValue ?? 32.0
        let rawPH = (dict["PointsHigh"] as? NSNumber)?.doubleValue ?? 32.0
        
        try SecurityValidator.validateCursor(width: rawPW, height: rawPH, frames: rawFC)
        
        var validReps: [Data] = []
        if let reps = dict["Representations"] as? [Any] {
            for item in reps {
                if let data = item as? Data, !data.isEmpty {
                    validReps.append(data)
                }
            }
        }
        
        return SafeCursorItem(
            identifier: identifier,
            frameCount: rawFC,
            frameDuration: rawFD,
            hotSpot: CGPoint(x: rawHX, y: rawHY),
            size: CGSize(width: rawPW, height: rawPH),
            representations: validReps
        )
    }
    
    public func representationImage(for slot: CursorScaleSlot) -> NSBitmapImageRep? {
        guard let data = scaledRepresentations[slot.rawValue] else { return nil }
        return NSBitmapImageRep(data: data)
    }
    
    public mutating func setRepresentation(_ rep: NSBitmapImageRep?, for slot: CursorScaleSlot) {
        guard let rep = rep else {
            scaledRepresentations.removeValue(forKey: slot.rawValue)
            return
        }
        let srgbRep = CGSBridge.retaggedSRGBRep(rep)
        if let pngData = srgbRep.representation(using: .png, properties: [:]) {
            scaledRepresentations[slot.rawValue] = pngData
            if scaledRepresentations.count == 1 {
                let mult = slot.multiplier
                let calcW = Double(rep.pixelsWide) / mult
                let calcH = Double(rep.pixelsHigh) / Double(max(1, frameCount)) / mult
                if calcW > 0 && calcW <= 1024 && calcH > 0 && calcH <= 1024 {
                    self.pointsWide = calcW
                    self.pointsHigh = calcH
                }
            }
        }
    }
}

public struct SafeCapePackage: Identifiable {
    public var id: String { identifier }
    public var author: String
    public var name: String
    public var version: Double
    public var identifier: String
    public var hiDPI: Bool
    public var cursors: [String: SafeCursorItem]
    public var fileURL: URL?
    
    public init(
        author: String = NSUserName(),
        name: String = "Unnamed",
        version: Double = 1.0,
        identifier: String = "local.\(SecurityValidator.safeFileName(NSUserName())).Unnamed.\(Int(Date().timeIntervalSince1970))",
        hiDPI: Bool = false,
        cursors: [String: SafeCursorItem] = [:],
        fileURL: URL? = nil
    ) {
        self.author = author
        self.name = name
        self.version = version
        self.identifier = identifier
        self.hiDPI = hiDPI
        self.cursors = cursors
        self.fileURL = fileURL
    }
    
    public static func load(from fileURL: URL) throws -> SafeCapePackage {
        let data = try SecurityValidator.safeReadFile(at: fileURL)
        guard let plist = try PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any] else {
            throw SecurityError.corruptedDocument("Root is not a valid property list dictionary")
        }
        
        if let minVer = (plist["MinimumVersion"] as? NSNumber)?.doubleValue, minVer > 2.0 {
            throw SecurityError.corruptedDocument("Unsupported minimum parser version: \(minVer)")
        }
        
        let author = (plist["Author"] as? String) ?? "Unknown"
        let name = (plist["CapeName"] as? String) ?? "Unnamed"
        let version = (plist["CapeVersion"] as? NSNumber)?.doubleValue ?? 1.0
        guard let identifier = plist["Identifier"] as? String, !identifier.isEmpty else {
            throw SecurityError.corruptedDocument("Missing cape Identifier")
        }
        let hiDPI = (plist["HiDPI"] as? NSNumber)?.boolValue ?? false
        
        var parsedCursors: [String: SafeCursorItem] = [:]
        if let rawCursors = plist["Cursors"] as? [String: Any] {
            for (key, val) in rawCursors {
                guard let cursorDict = val as? [String: Any] else { continue }
                do {
                    let cursor = try SafeCursorItem.fromDictionary(identifier: key, dict: cursorDict)
                    parsedCursors[key] = cursor
                } catch {
                    print("⚠️ Warning: Skipped invalid cursor '\(key)': \(error.localizedDescription)")
                }
            }
        }
        
        return SafeCapePackage(
            author: author,
            name: name,
            version: version,
            identifier: identifier,
            hiDPI: hiDPI,
            cursors: parsedCursors,
            fileURL: fileURL
        )
    }
    
    public func save(to destinationURL: URL) throws {
        var cursorDicts: [String: Any] = [:]
        for (key, cursor) in cursors {
            cursorDicts[key] = cursor.toDictionary()
        }
        
        let plist: [String: Any] = [
            "Author": author,
            "CapeName": name,
            "CapeVersion": version,
            "Cloud": false,
            "HiDPI": hiDPI,
            "Identifier": identifier,
            "MinimumVersion": 2.0,
            "Version": 2.0,
            "Cursors": cursorDicts
        ]
        
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try data.write(to: destinationURL, options: .atomic)
    }
    
    /// Safely converts a legacy .MightyMouse file with full bounds & integer overflow checks
    public static func fromMightyMouse(
        url: URL,
        author: String = "Unknown",
        name: String? = nil,
        version: Double = 1.0,
        identifier: String? = nil
    ) throws -> SafeCapePackage {
        let data = try SecurityValidator.safeReadFile(at: url)
        guard let plist = try PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any],
              let cursorsDict = plist["Cursors"] as? [String: Any],
              let global = cursorsDict["Global"] as? [String: Any],
              let cursorDataMap = cursorsDict["Cursor Data"] as? [String: Any],
              let identifiers = global["Identifiers"] as? [String: Any] else {
            throw SecurityError.corruptedDocument("MightyMouse format is invalid or unrecognized")
        }
        
        var convertedCursors: [String: SafeCursorItem] = [:]
        
        for (key, infoAny) in identifiers {
            guard let info = infoAny as? [String: Any],
                  let customKey = info["Custom Key"] as? String,
                  let cData = cursorDataMap[customKey] as? [String: Any],
                  let rawBytes = cData["CursorData"] as? Data,
                  let wide = (cData["PixelsWide"] as? NSNumber)?.intValue,
                  let high = (cData["PixelsHigh"] as? NSNumber)?.intValue,
                  let fc = (cData["FrameCount"] as? NSNumber)?.intValue,
                  let bpr = (cData["BytesPerRow"] as? NSNumber)?.intValue,
                  let bpp = (cData["BitsPerPixel"] as? NSNumber)?.intValue,
                  let bps = (cData["BitsPerSample"] as? NSNumber)?.intValue,
                  let spp = (cData["SamplesPerPixel"] as? NSNumber)?.intValue else {
                continue
            }
            
            // Security bounds & integer overflow protection
            guard wide > 0, wide <= 1024, high > 0, high <= 1024, fc >= 1, fc <= 24, bpr > 0, bpp > 0, bps > 0, spp > 0 else {
                continue
            }
            let (totalHeight, multOverflow1) = high.multipliedReportingOverflow(by: fc)
            let (requiredBytes, multOverflow2) = bpr.multipliedReportingOverflow(by: totalHeight)
            guard !multOverflow1, !multOverflow2, requiredBytes > 0, rawBytes.count >= requiredBytes else {
                continue
            }
            
            let fd = (cData["FrameDuration"] as? NSNumber)?.doubleValue ?? 1.0
            let hotX = (cData["HotspotX"] as? NSNumber)?.doubleValue ?? 0.0
            let hotY = (cData["HotspotY"] as? NSNumber)?.doubleValue ?? 0.0
            
            var encodedData: Data? = nil
            rawBytes.withUnsafeBytes { rawBuffer in
                guard let baseAddress = rawBuffer.baseAddress else { return }
                let mutablePtr = UnsafeMutablePointer<UInt8>(mutating: baseAddress.assumingMemoryBound(to: UInt8.self))
                var planes: UnsafeMutablePointer<UInt8>? = mutablePtr
                if let rep = NSBitmapImageRep(
                    bitmapDataPlanes: &planes,
                    pixelsWide: wide,
                    pixelsHigh: totalHeight,
                    bitsPerSample: bps,
                    samplesPerPixel: spp,
                    hasAlpha: true,
                    isPlanar: false,
                    colorSpaceName: .calibratedRGB,
                    bitmapFormat: [.alphaFirst, .thirtyTwoBitBigEndian],
                    bytesPerRow: bpr,
                    bitsPerPixel: bpp
                ) {
                    encodedData = CGSBridge.retaggedSRGBRep(rep).representation(using: .png, properties: [:])
                }
            }
            
            if let png = encodedData {
                convertedCursors[key] = SafeCursorItem(
                    identifier: key,
                    frameCount: fc,
                    frameDuration: fd,
                    hotSpot: CGPoint(x: hotX, y: hotY),
                    size: CGSize(width: wide, height: high),
                    representations: [png]
                )
            }
        }
        
        guard !convertedCursors.isEmpty else {
            throw SecurityError.corruptedDocument("No valid cursors found in MightyMouse file")
        }
        
        let baseName = name ?? url.deletingPathExtension().lastPathComponent
        let ident = identifier ?? "local.import.\(SecurityValidator.safeFileName(baseName)).\(Int(Date().timeIntervalSince1970))"
        
        return SafeCapePackage(
            author: author,
            name: baseName,
            version: version,
            identifier: ident,
            hiDPI: false,
            cursors: convertedCursors
        )
    }
}
