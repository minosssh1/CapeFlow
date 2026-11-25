//
//  WindowsCursorDecoder.swift
//  MousecapeSafe
//
//  Memory-safe, bounds-checked pure Swift decoder for Windows .cur, .ani, and .inf cursor files.
//

import Foundation
import CoreGraphics
import AppKit

public struct DecodedCursorAsset {
    public let frames: [NSBitmapImageRep]
    public let hotSpot: CGPoint
    public let pointSize: CGSize
    public let frameDuration: Double
}

public enum WindowsCursorError: LocalizedError {
    case invalidFormat(String)
    case unsupportedBitDepth(Int)
    case noFramesDecoded
    
    public var errorDescription: String? {
        switch self {
        case .invalidFormat(let msg): return "Invalid Windows cursor format: \(msg)"
        case .unsupportedBitDepth(let bpp): return "Unsupported DIB bit depth: \(bpp)"
        case .noFramesDecoded: return "Could not decode any cursor frames"
        }
    }
}

// MARK: - Bounds-Checked Data Reader
private struct SafeBinaryReader {
    let data: Data
    
    var count: Int { data.count }
    
    func readUInt8(at offset: Int) -> UInt8? {
        guard offset >= 0, offset < data.count else { return nil }
        return data[data.startIndex + offset]
    }
    
    func readUInt16LE(at offset: Int) -> UInt16? {
        guard offset >= 0, offset + 2 <= data.count else { return nil }
        let b0 = UInt16(data[data.startIndex + offset])
        let b1 = UInt16(data[data.startIndex + offset + 1])
        return b0 | (b1 << 8)
    }
    
    func readUInt32LE(at offset: Int) -> UInt32? {
        guard offset >= 0, offset + 4 <= data.count else { return nil }
        let b0 = UInt32(data[data.startIndex + offset])
        let b1 = UInt32(data[data.startIndex + offset + 1])
        let b2 = UInt32(data[data.startIndex + offset + 2])
        let b3 = UInt32(data[data.startIndex + offset + 3])
        return b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)
    }
    
    func readInt32LE(at offset: Int) -> Int32? {
        guard let u = readUInt32LE(at: offset) else { return nil }
        return Int32(bitPattern: u)
    }
    
    func readASCII(at offset: Int, length: Int) -> String? {
        guard offset >= 0, length >= 0, offset + length <= data.count else { return nil }
        let slice = data.subdata(in: (data.startIndex + offset)..<(data.startIndex + offset + length))
        return String(data: slice, encoding: .ascii)
    }
    
    func slice(at offset: Int, length: Int) -> Data? {
        guard offset >= 0, length >= 0, offset + length <= data.count else { return nil }
        return data.subdata(in: (data.startIndex + offset)..<(data.startIndex + offset + length))
    }
}

public enum WindowsCursorDecoder {
    private static let pngSignature: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
    
    // MARK: - Decode .CUR
    public static func decodeCUR(data: Data) throws -> DecodedCursorAsset {
        let reader = SafeBinaryReader(data: data)
        guard let reserved = reader.readUInt16LE(at: 0),
              let type = reader.readUInt16LE(at: 2),
              let count = reader.readUInt16LE(at: 4),
              reserved == 0,
              (type == 1 || type == 2),
              count > 0, count <= 64 else {
            throw WindowsCursorError.invalidFormat("Invalid ICONDIR header")
        }
        
        struct CurCandidate {
            let width: Int
            let height: Int
            let hotSpot: CGPoint
            let rep: NSBitmapImageRep
        }
        
        var candidates: [CurCandidate] = []
        
        for i in 0..<Int(count) {
            let entryOff = 6 + i * 16
            guard let rawW = reader.readUInt8(at: entryOff),
                  let rawH = reader.readUInt8(at: entryOff + 1),
                  let rawHotX = reader.readUInt16LE(at: entryOff + 4),
                  let rawHotY = reader.readUInt16LE(at: entryOff + 6),
                  let bytesInRes = reader.readUInt32LE(at: entryOff + 8),
                  let imageOffset = reader.readUInt32LE(at: entryOff + 12) else {
                continue
            }
            
            let w = rawW == 0 ? 256 : Int(rawW)
            let h = rawH == 0 ? 256 : Int(rawH)
            guard w > 0, w <= 1024, h > 0, h <= 1024 else { continue }
            guard let payload = reader.slice(at: Int(imageOffset), length: Int(bytesInRes)) else { continue }
            
            if let rep = decodeImagePayload(payload, expectedWidth: w, expectedHeight: h) {
                let hx = type == 2 ? min(Double(rawHotX), Double(rep.pixelsWide)) : 0.0
                let hy = type == 2 ? min(Double(rawHotY), Double(rep.pixelsHigh)) : 0.0
                candidates.append(CurCandidate(width: rep.pixelsWide, height: rep.pixelsHigh, hotSpot: CGPoint(x: hx, y: hy), rep: rep))
            }
        }
        
        guard !candidates.isEmpty else {
            throw WindowsCursorError.noFramesDecoded
        }
        
        // Choose highest quality/resolution representation (prefer ~32..64 px, up to 256px)
        let best = candidates.max { a, b in
            (a.width * a.height) < (b.width * b.height)
        }!
        
        // Normalize point size to ~28-32pt so Retina 64x64 / 128x128 cursors aren't gigantic on macOS
        let targetPointSize = normalizedPointSize(pixelWidth: best.width, pixelHeight: best.height)
        let scaleX = targetPointSize.width / CGFloat(best.width)
        let scaleY = targetPointSize.height / CGFloat(best.height)
        let scaledHotSpot = CGPoint(x: best.hotSpot.x * scaleX, y: best.hotSpot.y * scaleY)
        
        return DecodedCursorAsset(
            frames: [best.rep],
            hotSpot: scaledHotSpot,
            pointSize: targetPointSize,
            frameDuration: 1.0
        )
    }
    
    // MARK: - Decode .ANI (RIFF ACON)
    public static func decodeANI(data: Data) throws -> DecodedCursorAsset {
        let reader = SafeBinaryReader(data: data)
        guard reader.readASCII(at: 0, length: 4) == "RIFF",
              reader.readASCII(at: 8, length: 4) == "ACON" else {
            throw WindowsCursorError.invalidFormat("Not a RIFF ACON .ani file")
        }
        
        var defaultJiffies: UInt32 = 4 // ~66ms
        var rates: [UInt32] = []
        var seq: [UInt32] = []
        var rawFrames: [Data] = []
        
        var offset = 12
        while offset + 8 <= reader.count {
            guard let chunkID = reader.readASCII(at: offset, length: 4),
                  let chunkSizeU32 = reader.readUInt32LE(at: offset + 4) else {
                break
            }
            let chunkSize = Int(chunkSizeU32)
            let dataStart = offset + 8
            guard dataStart + chunkSize <= reader.count else { break }
            
            if chunkID == "anih" && chunkSize >= 36 {
                if let dispRate = reader.readUInt32LE(at: dataStart + 28), dispRate > 0 {
                    defaultJiffies = dispRate
                }
            } else if chunkID == "rate" {
                let count = chunkSize / 4
                for idx in 0..<min(count, 256) {
                    if let r = reader.readUInt32LE(at: dataStart + idx * 4) {
                        rates.append(r)
                    }
                }
            } else if chunkID == "seq " {
                let count = chunkSize / 4
                for idx in 0..<min(count, 256) {
                    if let s = reader.readUInt32LE(at: dataStart + idx * 4) {
                        seq.append(s)
                    }
                }
            } else if chunkID == "LIST" && chunkSize >= 4 {
                if reader.readASCII(at: dataStart, length: 4) == "fram" {
                    var subOffset = dataStart + 4
                    let listEnd = dataStart + chunkSize
                    while subOffset + 8 <= listEnd {
                        guard let subID = reader.readASCII(at: subOffset, length: 4),
                              let subSizeU32 = reader.readUInt32LE(at: subOffset + 4) else {
                            break
                        }
                        let subSize = Int(subSizeU32)
                        let subDataStart = subOffset + 8
                        guard subDataStart + subSize <= listEnd else { break }
                        if subID == "icon", let frameData = reader.slice(at: subDataStart, length: subSize) {
                            rawFrames.append(frameData)
                        }
                        subOffset = subDataStart + subSize + (subSize % 2)
                    }
                }
            }
            
            offset = dataStart + chunkSize + (chunkSize % 2)
        }
        
        guard !rawFrames.isEmpty else {
            throw WindowsCursorError.noFramesDecoded
        }
        
        // Decode individual .cur frames
        var decodedFrames: [DecodedCursorAsset] = []
        for frameData in rawFrames {
            if let asset = try? decodeCUR(data: frameData) {
                decodedFrames.append(asset)
            }
        }
        guard !decodedFrames.isEmpty else {
            throw WindowsCursorError.noFramesDecoded
        }
        
        // Apply seq order if valid
        var orderedAssets: [DecodedCursorAsset] = []
        if !seq.isEmpty {
            for idx in seq {
                if Int(idx) < decodedFrames.count {
                    orderedAssets.append(decodedFrames[Int(idx)])
                }
            }
        }
        if orderedAssets.isEmpty {
            orderedAssets = decodedFrames
        }
        
        // Cap to max 24 frames (macOS WindowServer hard limit) via uniform sampling
        var sampledAssets = orderedAssets
        var totalDuration = Double(defaultJiffies) / 60.0
        if !rates.isEmpty {
            let sumJiffies = rates.reduce(0, +)
            if sumJiffies > 0 {
                totalDuration = (Double(sumJiffies) / Double(rates.count)) / 60.0
            }
        }
        
        if sampledAssets.count > SecurityValidator.maxFrameCount {
            let step = Double(sampledAssets.count) / Double(SecurityValidator.maxFrameCount)
            var reduced: [DecodedCursorAsset] = []
            for i in 0..<SecurityValidator.maxFrameCount {
                let srcIdx = min(sampledAssets.count - 1, Int(Double(i) * step))
                reduced.append(sampledAssets[srcIdx])
            }
            totalDuration = totalDuration * (Double(sampledAssets.count) / Double(SecurityValidator.maxFrameCount))
            sampledAssets = reduced
        }
        
        let first = sampledAssets[0]
        let targetW = first.frames[0].pixelsWide
        let targetH = first.frames[0].pixelsHigh
        
        // Normalize all frames to identical pixel width/height
        var uniformReps: [NSBitmapImageRep] = []
        for asset in sampledAssets {
            let rep = asset.frames[0]
            if rep.pixelsWide == targetW && rep.pixelsHigh == targetH {
                uniformReps.append(rep)
            } else if let resized = resizeRep(rep, toWidth: targetW, height: targetH) {
                uniformReps.append(resized)
            }
        }
        
        guard !uniformReps.isEmpty else {
            throw WindowsCursorError.noFramesDecoded
        }
        
        return DecodedCursorAsset(
            frames: uniformReps,
            hotSpot: first.hotSpot,
            pointSize: first.pointSize,
            frameDuration: max(0.016, totalDuration)
        )
    }
    
    // MARK: - Decode PNG or DIB Payload
    private static func decodeImagePayload(_ data: Data, expectedWidth: Int, expectedHeight: Int) -> NSBitmapImageRep? {
        if data.count >= 8 && Array(data.prefix(8)) == pngSignature {
            return NSBitmapImageRep(data: data)
        }
        return decodeDIB(data: data, expectedWidth: expectedWidth, expectedHeight: expectedHeight)
    }
    
    private static func decodeDIB(data: Data, expectedWidth: Int, expectedHeight: Int) -> NSBitmapImageRep? {
        let reader = SafeBinaryReader(data: data)
        guard let headerSize = reader.readUInt32LE(at: 0), headerSize >= 40,
              let biWidth = reader.readInt32LE(at: 4),
              let biHeight = reader.readInt32LE(at: 8),
              let bitCount = reader.readUInt16LE(at: 14),
              let compression = reader.readUInt32LE(at: 16),
              compression == 0 else {
            return nil
        }
        
        let width = Int(biWidth)
        let actualHeight = abs(Int(biHeight)) / 2
        guard width > 0, width <= 1024, actualHeight > 0, actualHeight <= 1024 else {
            return nil
        }
        let clrUsed = Int(reader.readUInt32LE(at: 32) ?? 0)
        let bpp = Int(bitCount)
        guard [1, 4, 8, 24, 32].contains(bpp) else { return nil }
        
        let paletteCount: Int
        if bpp <= 8 {
            paletteCount = clrUsed > 0 ? min(clrUsed, 256) : (1 << bpp)
        } else {
            paletteCount = 0
        }
        
        let paletteOffset = Int(headerSize)
        let xorOffset = paletteOffset + paletteCount * 4
        let xorStride = ((width * bpp + 31) / 32) * 4
        let andStride = ((width + 31) / 32) * 4
        let andOffset = xorOffset + xorStride * actualHeight
        
        guard xorOffset <= reader.count, andOffset <= reader.count else {
            return nil
        }
        
        var rgba = [UInt8](repeating: 0, count: width * actualHeight * 4)
        var hasNonZeroAlpha = false
        
        for y in 0..<actualHeight {
            let srcRow = (biHeight > 0) ? (actualHeight - 1 - y) : y
            let rowOff = xorOffset + srcRow * xorStride
            
            for x in 0..<width {
                let dstIdx = (y * width + x) * 4
                var r: UInt8 = 0, g: UInt8 = 0, b: UInt8 = 0, a: UInt8 = 255
                
                switch bpp {
                case 32:
                    let pOff = rowOff + x * 4
                    b = reader.readUInt8(at: pOff) ?? 0
                    g = reader.readUInt8(at: pOff + 1) ?? 0
                    r = reader.readUInt8(at: pOff + 2) ?? 0
                    a = reader.readUInt8(at: pOff + 3) ?? 0
                    if a != 0 { hasNonZeroAlpha = true }
                case 24:
                    let pOff = rowOff + x * 3
                    b = reader.readUInt8(at: pOff) ?? 0
                    g = reader.readUInt8(at: pOff + 1) ?? 0
                    r = reader.readUInt8(at: pOff + 2) ?? 0
                case 8:
                    let idx = Int(reader.readUInt8(at: rowOff + x) ?? 0)
                    if idx < paletteCount {
                        let pOff = paletteOffset + idx * 4
                        b = reader.readUInt8(at: pOff) ?? 0
                        g = reader.readUInt8(at: pOff + 1) ?? 0
                        r = reader.readUInt8(at: pOff + 2) ?? 0
                    }
                case 4:
                    let byte = reader.readUInt8(at: rowOff + (x / 2)) ?? 0
                    let idx = Int((x % 2 == 0) ? (byte >> 4) : (byte & 0x0F))
                    if idx < paletteCount {
                        let pOff = paletteOffset + idx * 4
                        b = reader.readUInt8(at: pOff) ?? 0
                        g = reader.readUInt8(at: pOff + 1) ?? 0
                        r = reader.readUInt8(at: pOff + 2) ?? 0
                    }
                case 1:
                    let byte = reader.readUInt8(at: rowOff + (x / 8)) ?? 0
                    let idx = Int((byte >> (7 - (x % 8))) & 0x01)
                    if idx < paletteCount {
                        let pOff = paletteOffset + idx * 4
                        b = reader.readUInt8(at: pOff) ?? 0
                        g = reader.readUInt8(at: pOff + 1) ?? 0
                        r = reader.readUInt8(at: pOff + 2) ?? 0
                    }
                default:
                    break
                }
                
                rgba[dstIdx] = r
                rgba[dstIdx + 1] = g
                rgba[dstIdx + 2] = b
                rgba[dstIdx + 3] = a
            }
        }
        
        // Apply AND mask if not 32-bit or if 32-bit image had all-zero alpha channel
        if (bpp != 32 || !hasNonZeroAlpha) && andOffset + andStride * actualHeight <= reader.count {
            for y in 0..<actualHeight {
                let srcRow = (biHeight > 0) ? (actualHeight - 1 - y) : y
                let maskRowOff = andOffset + srcRow * andStride
                for x in 0..<width {
                    let maskByte = reader.readUInt8(at: maskRowOff + (x / 8)) ?? 0
                    let isTransparent = ((maskByte >> (7 - (x % 8))) & 0x01) == 1
                    let dstIdx = (y * width + x) * 4
                    rgba[dstIdx + 3] = isTransparent ? 0 : 255
                }
            }
        }
        
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: width,
            pixelsHigh: actualHeight,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .calibratedRGB,
            bytesPerRow: width * 4,
            bitsPerPixel: 32
        ), let dstPtr = rep.bitmapData else {
            return nil
        }
        
        rgba.withUnsafeBytes { srcBuf in
            if let base = srcBuf.baseAddress {
                memcpy(dstPtr, base, rgba.count)
            }
        }
        return rep
    }
    
    private static func resizeRep(_ rep: NSBitmapImageRep, toWidth: Int, height: Int) -> NSBitmapImageRep? {
        guard let newRep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: toWidth,
            pixelsHigh: height,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .calibratedRGB,
            bytesPerRow: toWidth * 4,
            bitsPerPixel: 32
        ) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        guard let ctx = NSGraphicsContext(bitmapImageRep: newRep) else { return nil }
        NSGraphicsContext.current = ctx
        rep.draw(in: NSRect(x: 0, y: 0, width: toWidth, height: height))
        return newRep
    }
    
    private static func normalizedPointSize(pixelWidth: Int, pixelHeight: Int) -> CGSize {
        // Windows cursors are commonly 32x32, 48x48, 64x64, or 128x128 px.
        // Map smoothly to ~28-32pt logical macOS cursor size so Retina displays look crisp!
        let maxDim = max(pixelWidth, pixelHeight)
        if maxDim <= 36 {
            return CGSize(width: pixelWidth, height: pixelHeight)
        } else if maxDim <= 72 {
            return CGSize(width: Double(pixelWidth) / 2.0, height: Double(pixelHeight) / 2.0)
        } else if maxDim <= 144 {
            return CGSize(width: Double(pixelWidth) / 3.0, height: Double(pixelHeight) / 3.0)
        } else {
            let scale = Double(maxDim) / 32.0
            return CGSize(width: Double(pixelWidth) / scale, height: Double(pixelHeight) / scale)
        }
    }
    
    // MARK: - Windows .INF Scheme Parser
    /// Parses a Windows cursor installer .inf file and maps filename -> macOS cursor identifiers
    public static func parseINFMappings(from url: URL) -> (schemeName: String?, mappings: [String: [String]]) {
        guard let data = try? SecurityValidator.safeReadFile(at: url, maxSize: 2 * 1024 * 1024) else {
            return (nil, [:])
        }
        let text = String(data: data, encoding: .utf8)
            ?? String(data: data, encoding: .windowsCP1251)
            ?? String(data: data, encoding: .isoLatin1)
            ?? ""
        
        var strings: [String: String] = [:]
        var schemeOrder: [String] = []
        var currentSection = ""
        
        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty || line.hasPrefix(";") || line.hasPrefix("#") { continue }
            if line.hasPrefix("[") && line.hasSuffix("]") {
                currentSection = String(line.dropFirst().dropLast()).lowercased()
                continue
            }
            
            if currentSection == "strings" {
                let parts = line.split(separator: "=", maxSplits: 1)
                if parts.count == 2 {
                    let key = parts[0].trimmingCharacters(in: .whitespaces).lowercased()
                    var val = parts[1].trimmingCharacters(in: .whitespaces)
                    if val.hasPrefix("\"") && val.hasSuffix("\"") && val.count >= 2 {
                        val = String(val.dropFirst().dropLast())
                    }
                    strings[key] = val
                }
            } else if currentSection == "scheme.cur" {
                var resolved = line.trimmingCharacters(in: CharacterSet(charactersIn: "\""))
                if resolved.hasPrefix("%") && resolved.hasSuffix("%") && resolved.count > 2 {
                    let varName = String(resolved.dropFirst().dropLast()).lowercased()
                    if let sub = strings[varName] { resolved = sub }
                }
                schemeOrder.append(URL(fileURLWithPath: resolved).lastPathComponent.lowercased())
            } else if currentSection == "defaultinstall" || currentSection == "defaultinstall.nt" {
                // Sometimes registry lines have HKCU,"Control Panel\Cursors",...
                // Also handle SchemeName = "..."
            }
        }
        
        // Check well-known [Strings] variable keys
        let varToMacIDs: [String: [String]] = [
            "pointer":   ["com.apple.coregraphics.Arrow", "com.apple.coregraphics.ArrowS", "com.apple.cursor.24"],
            "help":      ["com.apple.cursor.40"],
            "work":      ["com.apple.cursor.4"],
            "busy":      ["com.apple.coregraphics.Wait"],
            "cross":     ["com.apple.cursor.7", "com.apple.cursor.8", "com.apple.cursor.41"],
            "text":      ["com.apple.coregraphics.IBeam", "com.apple.coregraphics.IBeamS", "com.apple.coregraphics.IBeamXOR"],
            "hand":      ["com.apple.coregraphics.Alias"],
            "unavailiable": ["com.apple.cursor.3"],
            "unavail":   ["com.apple.cursor.3"],
            "unavailable": ["com.apple.cursor.3"],
            "vert":      ["com.apple.cursor.23", "com.apple.cursor.32", "com.apple.cursor.21", "com.apple.cursor.22", "com.apple.cursor.31", "com.apple.cursor.36"],
            "horz":      ["com.apple.cursor.19", "com.apple.cursor.28", "com.apple.cursor.17", "com.apple.cursor.18", "com.apple.cursor.27", "com.apple.cursor.38"],
            "dgn1":      ["com.apple.cursor.34", "com.apple.cursor.33", "com.apple.cursor.35"],
            "dgn2":      ["com.apple.cursor.30", "com.apple.cursor.29", "com.apple.cursor.37"],
            "move":      ["com.apple.coregraphics.Move", "com.apple.cursor.39"],
            "alternate": ["com.apple.coregraphics.ArrowCtx"],
            "link":      ["com.apple.cursor.13", "com.apple.cursor.2"]
        ]
        
        var fileToIDs: [String: [String]] = [:]
        for (varKey, macIDs) in varToMacIDs {
            if let fileName = strings[varKey] {
                let clean = URL(fileURLWithPath: fileName).lastPathComponent.lowercased()
                fileToIDs[clean, default: []].append(contentsOf: macIDs)
            }
        }
        
        // Standard Windows Scheme.Cur positional order (15 entries) if variable names weren't standard
        let positionalOrder: [[String]] = [
            ["com.apple.coregraphics.Arrow", "com.apple.coregraphics.ArrowS"], // 0: Arrow
            ["com.apple.cursor.40"],                                           // 1: Help
            ["com.apple.cursor.4"],                                            // 2: AppStarting (Work)
            ["com.apple.coregraphics.Wait"],                                   // 3: Wait (Busy)
            ["com.apple.cursor.7", "com.apple.cursor.8"],                      // 4: Crosshair
            ["com.apple.coregraphics.IBeam", "com.apple.coregraphics.IBeamS"], // 5: IBeam
            ["com.apple.coregraphics.Alias"],                                  // 6: NWPen / Hand
            ["com.apple.cursor.3"],                                            // 7: No / Unavailable
            ["com.apple.cursor.23", "com.apple.cursor.32"],                    // 8: SizeNS
            ["com.apple.cursor.19", "com.apple.cursor.28"],                    // 9: SizeWE
            ["com.apple.cursor.34", "com.apple.cursor.33", "com.apple.cursor.35"], // 10: SizeNWSE
            ["com.apple.cursor.30", "com.apple.cursor.29", "com.apple.cursor.37"], // 11: SizeNESW
            ["com.apple.coregraphics.Move", "com.apple.cursor.39"],            // 12: SizeAll
            ["com.apple.coregraphics.ArrowCtx"],                               // 13: UpArrow / Alternate
            ["com.apple.cursor.13", "com.apple.cursor.2"]                      // 14: Hand / Link
        ]
        
        if fileToIDs.isEmpty && !schemeOrder.isEmpty {
            for (idx, fileName) in schemeOrder.enumerated() where idx < positionalOrder.count {
                fileToIDs[fileName, default: []].append(contentsOf: positionalOrder[idx])
            }
        }
        
        let schemeName = strings["scheme_name"] ?? strings["schemename"]
        return (schemeName, fileToIDs)
    }
    
    // MARK: - Filename Heuristic Mapping
    public static func guessMacIdentifiers(forFileName fileName: String) -> [String] {
        let lower = fileName.lowercased()
        let base = URL(fileURLWithPath: lower).deletingPathExtension().lastPathComponent
        
        // Busy / AppStarting vs Wait
        if base.contains("appstart") || base.contains("work") || base.contains("back") || base.contains("prog") {
            return ["com.apple.cursor.4"]
        }
        if base.contains("busy") || base.contains("wait") || base.contains("spin") || base.contains("load") || base.contains("hour") {
            return ["com.apple.coregraphics.Wait"]
        }
        if base.contains("help") || base.contains("question") || base.contains("what") {
            return ["com.apple.cursor.40"]
        }
        if base.contains("unavail") || base.contains("forbid") || base.contains("block") || base.contains("disable") || base == "no" || base.contains("stop") || base.contains("deny") {
            return ["com.apple.cursor.3"]
        }
        if base.contains("link") || base.contains("finger") || base.contains("point") || (base.contains("hand") && !base.contains("handwrit")) {
            return ["com.apple.cursor.13", "com.apple.cursor.2"]
        }
        if base.contains("beam") || base.contains("text") || base.contains("caret") {
            if base.contains("horz") || base.contains("horiz") || base.hasSuffix("h") {
                return ["com.apple.cursor.26"]
            }
            return ["com.apple.coregraphics.IBeam", "com.apple.coregraphics.IBeamS", "com.apple.coregraphics.IBeamXOR"]
        }
        if base.contains("cross") || base.contains("prec") || base.contains("aim") {
            return ["com.apple.cursor.7", "com.apple.cursor.8", "com.apple.cursor.41"]
        }
        if base.contains("move") || base.contains("sizeall") || base.contains("4way") || base.contains("all") {
            return ["com.apple.coregraphics.Move", "com.apple.cursor.39"]
        }
        if base.contains("dgn1") || base.contains("nwse") || base.contains("diag1") {
            return ["com.apple.cursor.34", "com.apple.cursor.33", "com.apple.cursor.35"]
        }
        if base.contains("dgn2") || base.contains("nesw") || base.contains("diag2") {
            return ["com.apple.cursor.30", "com.apple.cursor.29", "com.apple.cursor.37"]
        }
        if base.contains("vert") || base.contains("sizens") || base.contains("ns") || base.contains("updown") {
            return ["com.apple.cursor.23", "com.apple.cursor.32", "com.apple.cursor.21", "com.apple.cursor.22", "com.apple.cursor.31", "com.apple.cursor.36"]
        }
        if base.contains("horz") || base.contains("sizewe") || base.contains("ew") || base.contains("we") || base.contains("leftright") {
            return ["com.apple.cursor.19", "com.apple.cursor.28", "com.apple.cursor.17", "com.apple.cursor.18", "com.apple.cursor.27", "com.apple.cursor.38"]
        }
        if base.contains("copy") || base.contains("plus") {
            return ["com.apple.coregraphics.Copy", "com.apple.cursor.5"]
        }
        if base.contains("alias") || base.contains("shortcut") || base.contains("pen") || base.contains("handwrit") {
            return ["com.apple.coregraphics.Alias"]
        }
        if base.contains("alt") || base.contains("up") {
            return ["com.apple.coregraphics.ArrowCtx"]
        }
        if base.contains("open") || base.contains("grab") {
            return ["com.apple.cursor.12"]
        }
        if base.contains("close") {
            return ["com.apple.cursor.11"]
        }
        if base.contains("zoomin") || base.contains("zoom_in") {
            return ["com.apple.cursor.42"]
        }
        if base.contains("zoomout") || base.contains("zoom_out") {
            return ["com.apple.cursor.43"]
        }
        if base.contains("norm") || base.contains("arrow") || base.contains("pointer") || base.contains("default") || base.contains("main") || base.contains("select") {
            return ["com.apple.coregraphics.Arrow", "com.apple.coregraphics.ArrowS", "com.apple.cursor.24"]
        }
        return []
    }
}
