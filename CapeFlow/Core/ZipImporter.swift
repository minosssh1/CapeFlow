//
//  ZipImporter.swift
//  MousecapeSafe
//
//  Secure, hardened ZIP archive unpacker and universal cursor converter:
//  Converts .cur, .ani, .inf, .cape, .MightyMouse, and .png cursor packs inside any ZIP
//  directly into macOS .cape packages with Zip-Slip, Symlink, and Zip-Bomb protection.
//

import Foundation
import CoreGraphics
import AppKit

public enum ZipImporterError: LocalizedError {
    case invalidArchive(String)
    case zipBombDetected(String)
    case zipSlipDetected(String)
    case noCursorsFound
    
    public var errorDescription: String? {
        switch self {
        case .invalidArchive(let msg): return "Invalid ZIP archive: \(msg)"
        case .zipBombDetected(let msg): return "Security Alert (Zip Bomb): \(msg)"
        case .zipSlipDetected(let path): return "Security Alert (Zip Slip): Unsafe path inside archive: \(path)"
        case .noCursorsFound: return "No supported cursors (.cur, .ani, .cape, .MightyMouse, .png) found inside ZIP archive."
        }
    }
}

public enum ZipImporter {
    public static let maxArchiveSize = 100 * 1024 * 1024        // 100 MB compressed
    public static let maxUncompressedSize = 250 * 1024 * 1024   // 250 MB uncompressed
    public static let maxEntryCount = 1000
    
    /// Safely extracts and converts any cursor ZIP archive into one or more SafeCapePackage objects
    public static func importPackages(fromZip url: URL) throws -> [SafeCapePackage] {
        // 1. Validate compressed archive size
        let attrs = try FileManager.default.attributesOfItem(atPath: url.path)
        if let size = (attrs[.size] as? NSNumber)?.intValue, size > maxArchiveSize {
            throw ZipImporterError.zipBombDetected("Archive exceeds 100 MB limit (\(size) bytes)")
        }
        
        // 2. Inspect archive entries safely BEFORE extracting (Zip-Slip & Zip-Bomb checks)
        try validateZipMetadata(at: url)
        
        // 3. Extract into isolated temporary sandbox directory
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("MousecapeZip_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        
        let extractProc = Process()
        extractProc.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        extractProc.arguments = ["-qq", "-o", url.path, "-d", tempDir.path]
        let errPipe = Pipe()
        extractProc.standardError = errPipe
        try extractProc.run()
        extractProc.waitUntilExit()
        
        guard extractProc.terminationStatus == 0 || extractProc.terminationStatus == 1 else {
            let errText = String(data: errPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            throw ZipImporterError.invalidArchive(errText.isEmpty ? "unzip failed with code \(extractProc.terminationStatus)" : errText)
        }
        
        return try importPackages(fromDirectory: tempDir, baseName: url.deletingPathExtension().lastPathComponent)
    }
    
    /// Safely scans any directory (including subdirectories) for cursors and converts them into macOS SafeCapePackage objects
    public static func importPackages(fromDirectory dirURL: URL, baseName: String? = nil) throws -> [SafeCapePackage] {
        let resolvedRoot = dirURL.standardizedFileURL.resolvingSymlinksInPath()
        let allFiles = enumerateSafeFiles(in: resolvedRoot)
        guard !allFiles.isEmpty else {
            throw ZipImporterError.noCursorsFound
        }
        
        let packBaseName = (baseName?.isEmpty == false) ? baseName! : resolvedRoot.lastPathComponent
        var resultPackages: [SafeCapePackage] = []
        
        // A. Native .cape files
        let capeFiles = allFiles.filter { $0.pathExtension.lowercased() == "cape" }
        for capeURL in capeFiles {
            if let pkg = try? SafeCapePackage.load(from: capeURL) {
                resultPackages.append(pkg)
            }
        }
        if !resultPackages.isEmpty {
            return resultPackages
        }
        
        // B. .MightyMouse files
        let mmFiles = allFiles.filter { $0.pathExtension.lowercased() == "mightymouse" }
        for mmURL in mmFiles {
            if let pkg = try? SafeCapePackage.fromMightyMouse(url: mmURL) {
                resultPackages.append(pkg)
            }
        }
        if !resultPackages.isEmpty {
            return resultPackages
        }
        
        // C. Windows .cur / .ani cursor packs (grouped by folder so Dark/Light variants become separate capes!)
        let winCursorFiles = allFiles.filter {
            let ext = $0.pathExtension.lowercased()
            return ext == "cur" || ext == "ani"
        }
        if !winCursorFiles.isEmpty {
            let infFiles = allFiles.filter { $0.pathExtension.lowercased() == "inf" }
            let groupedByDir = Dictionary(grouping: winCursorFiles) { $0.deletingLastPathComponent().standardizedFileURL }
            
            for (subDirURL, files) in groupedByDir.sorted(by: { $0.key.path < $1.key.path }) {
                let matchingINF = infFiles.first { $0.deletingLastPathComponent().standardizedFileURL == subDirURL }
                let folderName = subDirURL.lastPathComponent
                let displayName: String
                if subDirURL == resolvedRoot || groupedByDir.count == 1 {
                    displayName = packBaseName
                } else {
                    displayName = "\(packBaseName) (\(folderName))"
                }
                
                if let pkg = convertWindowsCursorGroup(
                    files: files,
                    infURL: matchingINF,
                    fallbackName: displayName
                ) {
                    resultPackages.append(pkg)
                }
            }
            if !resultPackages.isEmpty {
                return resultPackages
            }
        }
        
        // D. PNG/TIFF cursor packs (Mousecape folder structure or flat/themed subdirectories)
        let imageFiles = allFiles.filter {
            let ext = $0.pathExtension.lowercased()
            return ext == "png" || ext == "tiff" || ext == "tif"
        }
        if !imageFiles.isEmpty {
            if let pkg = convertImagePack(files: imageFiles, baseDir: resolvedRoot, name: packBaseName) {
                resultPackages.append(pkg)
            }
        }
        
        guard !resultPackages.isEmpty else {
            throw ZipImporterError.noCursorsFound
        }
        return resultPackages
    }
    
    // MARK: - Pre-extraction Zip-Slip & Zip-Bomb Inspection
    private static func validateZipMetadata(at url: URL) throws {
        // Check entry filenames with unzip -Z -1
        let listProc = Process()
        listProc.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        listProc.arguments = ["-Z", "-1", url.path]
        let outPipe = Pipe()
        listProc.standardOutput = outPipe
        listProc.standardError = Pipe()
        try listProc.run()
        listProc.waitUntilExit()
        
        guard listProc.terminationStatus == 0 || listProc.terminationStatus == 1 else {
            throw ZipImporterError.invalidArchive("Unable to read ZIP directory")
        }
        let entriesRaw = String(data: outPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        let entries = entriesRaw.components(separatedBy: .newlines).filter { !$0.isEmpty }
        
        if entries.count > maxEntryCount {
            throw ZipImporterError.zipBombDetected("Archive contains \(entries.count) entries (max \(maxEntryCount))")
        }
        
        for entry in entries {
            let components = entry.split(separator: "/")
            if entry.hasPrefix("/") || components.contains("..") {
                throw ZipImporterError.zipSlipDetected(entry)
            }
        }
        
        // Check total uncompressed size via unzip -Z -t
        let sizeProc = Process()
        sizeProc.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        sizeProc.arguments = ["-Z", "-t", url.path]
        let sizePipe = Pipe()
        sizeProc.standardOutput = sizePipe
        sizeProc.standardError = Pipe()
        try sizeProc.run()
        sizeProc.waitUntilExit()
        
        let summary = String(data: sizePipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        // Output format: "N files, XXXXX bytes uncompressed, YYYYY bytes compressed..."
        if let range = summary.range(of: #"(\d+)\s+bytes uncompressed"#, options: .regularExpression) {
            let numPart = summary[range].split(separator: " ").first.flatMap { Int($0) } ?? 0
            if numPart > maxUncompressedSize {
                throw ZipImporterError.zipBombDetected("Uncompressed size \(numPart) bytes exceeds 250 MB limit")
            }
        }
    }
    
    private static func enumerateSafeFiles(in rootDir: URL) -> [URL] {
        var files: [URL] = []
        guard let enumerator = FileManager.default.enumerator(
            at: rootDir,
            includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }
        
        let rootPrefix = rootDir.path.hasSuffix("/") ? rootDir.path : rootDir.path + "/"
        for case let fileURL as URL in enumerator {
            if fileURL.path.contains("/__MACOSX/") || fileURL.lastPathComponent == "__MACOSX" {
                continue
            }
            guard let res = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]),
                  res.isSymbolicLink != true,
                  res.isRegularFile == true else {
                continue
            }
            let resolved = fileURL.standardizedFileURL.resolvingSymlinksInPath()
            guard resolved.path.hasPrefix(rootPrefix) else { continue }
            files.append(resolved)
            if files.count >= maxEntryCount {
                break
            }
        }
        return files
    }
    
    // MARK: - Windows (.cur / .ani + .inf) -> SafeCapePackage
    private static func convertWindowsCursorGroup(
        files: [URL],
        infURL: URL?,
        fallbackName: String
    ) -> SafeCapePackage? {
        let infInfo = infURL.map { WindowsCursorDecoder.parseINFMappings(from: $0) }
        let infMap = infInfo?.mappings ?? [:]
        let rawName = (infInfo?.schemeName?.isEmpty == false) ? infInfo!.schemeName! : fallbackName
        
        var macCursors: [String: SafeCursorItem] = [:]
        var decodedAssets: [(url: URL, asset: DecodedCursorAsset)] = []
        
        for fileURL in files.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            guard let data = try? SecurityValidator.safeReadFile(at: fileURL, maxSize: 25 * 1024 * 1024) else { continue }
            let ext = fileURL.pathExtension.lowercased()
            let decoded: DecodedCursorAsset?
            if ext == "ani" {
                decoded = try? WindowsCursorDecoder.decodeANI(data: data)
            } else {
                decoded = try? WindowsCursorDecoder.decodeCUR(data: data)
            }
            if let asset = decoded {
                decodedAssets.append((fileURL, asset))
            }
        }
        
        guard !decodedAssets.isEmpty else { return nil }
        
        for (fileURL, asset) in decodedAssets {
            let fileKey = fileURL.lastPathComponent.lowercased()
            var targetIDs = infMap[fileKey] ?? []
            if targetIDs.isEmpty {
                targetIDs = WindowsCursorDecoder.guessMacIdentifiers(forFileName: fileURL.lastPathComponent)
            }
            // If ZIP only has a single cursor file and name wasn't recognized, map it to Arrow so it applies immediately!
            if targetIDs.isEmpty && decodedAssets.count == 1 {
                targetIDs = ["com.apple.coregraphics.Arrow", "com.apple.coregraphics.ArrowS", "com.apple.cursor.24"]
            }
            guard !targetIDs.isEmpty else { continue }
            
            guard let composed = CGSBridge.composeSpriteSheet(from: asset.frames),
                  let pngData = composed.representation(using: .png, properties: [:]) else {
                continue
            }
            
            // Build both 1x and 2x representations if large enough, or clean scaled reps
            var reps: [Data] = [pngData]
            if composed.pixelsWide >= 48 {
                if let halfRep = scaledDownRep(composed, factor: 0.5),
                   let halfPNG = halfRep.representation(using: .png, properties: [:]) {
                    reps = [halfPNG, pngData]
                }
            }
            
            for macID in targetIDs {
                if macCursors[macID] == nil {
                    macCursors[macID] = SafeCursorItem(
                        identifier: macID,
                        frameCount: asset.frames.count,
                        frameDuration: asset.frameDuration,
                        hotSpot: asset.hotSpot,
                        size: asset.pointSize,
                        representations: reps
                    )
                }
            }
        }
        
        guard !macCursors.isEmpty else { return nil }
        let safeID = "local.zip.\(SecurityValidator.safeFileName(rawName)).\(Int(Date().timeIntervalSince1970))"
        return SafeCapePackage(
            author: "ZIP Import",
            name: rawName,
            version: 1.0,
            identifier: safeID,
            hiDPI: true,
            cursors: macCursors
        )
    }
    
    // MARK: - PNG/TIFF Image Pack -> SafeCapePackage
    private static func convertImagePack(files: [URL], baseDir: URL, name: String) -> SafeCapePackage? {
        var macCursors: [String: SafeCursorItem] = [:]
        
        // Check if organized in subdirectories matching cursor identifiers (e.g. com.apple.coregraphics.Arrow/0.png)
        let byDir = Dictionary(grouping: files) { $0.deletingLastPathComponent() }
        var usedFolderFormat = false
        
        for (dirURL, dirFiles) in byDir {
            let folderName = dirURL.lastPathComponent
            if CursorCatalog.cursorMap[folderName] != nil {
                usedFolderFormat = true
                let sorted = dirFiles.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
                var frames: [NSBitmapImageRep] = []
                for f in sorted {
                    if let d = try? SecurityValidator.safeReadFile(at: f, maxSize: 25 * 1024 * 1024),
                       let rep = NSBitmapImageRep(data: d) {
                        frames.append(rep)
                    }
                }
                if !frames.isEmpty,
                   let composed = CGSBridge.composeSpriteSheet(from: frames.prefix(24).map { $0 }),
                   let png = composed.representation(using: .png, properties: [:]) {
                    let ptW = min(64.0, max(16.0, Double(composed.pixelsWide) / 2.0))
                    let ptH = min(64.0, max(16.0, Double(composed.pixelsHigh) / Double(min(24, frames.count)) / 2.0))
                    macCursors[folderName] = SafeCursorItem(
                        identifier: folderName,
                        frameCount: min(24, frames.count),
                        frameDuration: 0.05,
                        hotSpot: CGPoint(x: 4, y: 4),
                        size: CGSize(width: ptW, height: ptH),
                        representations: [png]
                    )
                }
            }
        }
        
        // Otherwise match flat PNGs by filename
        if !usedFolderFormat {
            for f in files {
                guard let d = try? SecurityValidator.safeReadFile(at: f, maxSize: 25 * 1024 * 1024),
                      let rep = NSBitmapImageRep(data: d),
                      let png = CGSBridge.retaggedSRGBRep(rep).representation(using: .png, properties: [:]) else { continue }
                
                var ids = WindowsCursorDecoder.guessMacIdentifiers(forFileName: f.lastPathComponent)
                if ids.isEmpty && files.count == 1 {
                    ids = ["com.apple.coregraphics.Arrow", "com.apple.coregraphics.ArrowS", "com.apple.cursor.24"]
                }
                guard !ids.isEmpty else { continue }
                
                let maxDim = max(rep.pixelsWide, rep.pixelsHigh)
                let scale = maxDim > 40 ? 2.0 : 1.0
                let ptSize = CGSize(width: min(64, Double(rep.pixelsWide) / scale), height: min(64, Double(rep.pixelsHigh) / scale))
                
                for macID in ids where macCursors[macID] == nil {
                    let isCenter = macID != "com.apple.coregraphics.Arrow" && macID != "com.apple.coregraphics.ArrowS"
                    let hs = isCenter ? CGPoint(x: ptSize.width / 2, y: ptSize.height / 2) : CGPoint(x: 4, y: 4)
                    macCursors[macID] = SafeCursorItem(
                        identifier: macID,
                        frameCount: 1,
                        frameDuration: 1.0,
                        hotSpot: hs,
                        size: ptSize,
                        representations: [png]
                    )
                }
            }
        }
        
        guard !macCursors.isEmpty else { return nil }
        let safeID = "local.zip.\(SecurityValidator.safeFileName(name)).\(Int(Date().timeIntervalSince1970))"
        return SafeCapePackage(
            author: "ZIP Import",
            name: name,
            version: 1.0,
            identifier: safeID,
            hiDPI: true,
            cursors: macCursors
        )
    }
    
    private static func scaledDownRep(_ rep: NSBitmapImageRep, factor: CGFloat) -> NSBitmapImageRep? {
        let w = max(1, Int(CGFloat(rep.pixelsWide) * factor))
        let h = max(1, Int(CGFloat(rep.pixelsHigh) * factor))
        guard let newRep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: w,
            pixelsHigh: h,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .calibratedRGB,
            bytesPerRow: w * 4,
            bitsPerPixel: 32
        ) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        guard let ctx = NSGraphicsContext(bitmapImageRep: newRep) else { return nil }
        NSGraphicsContext.current = ctx
        ctx.imageInterpolation = .high
        rep.draw(in: NSRect(x: 0, y: 0, width: w, height: h))
        return CGSBridge.retaggedSRGBRep(newRep)
    }
}
