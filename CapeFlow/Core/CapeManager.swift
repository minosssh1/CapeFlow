//
//  CapeManager.swift
//  MousecapeSafe
//
//  Secure coordinator for applying, backing up, restoring, dumping, exporting,
//  creating, converting, and listening for user/display changes.
//

import Foundation
import CoreGraphics
import AppKit
import SystemConfiguration

public enum CapeManagerError: LocalizedError {
    case fileNotFound(String)
    case applyFailed(String)
    case restoreFailed
    case exportFailed(String)
    case createFailed(String)
    case noValidImages(String)
    
    public var errorDescription: String? {
        switch self {
        case .fileNotFound(let path):
            return "File not found: \(path)"
        case .applyFailed(let reason):
            return "Failed to apply cape: \(reason)"
        case .restoreFailed:
            return "Failed to restore default macOS cursors"
        case .exportFailed(let reason):
            return "Failed to export cape: \(reason)"
        case .createFailed(let reason):
            return "Failed to create cape: \(reason)"
        case .noValidImages(let ident):
            return "Cursor '\(ident)' has no valid image representations"
        }
    }
}

public enum MCPreferences {
    public static let domain = "com.alexzielenski.Mousecape"
    public static let appliedCursorKey = "MCAppliedCursor"
    public static let cursorScaleKey = "MCCursorScale"
    public static let doubleActionKey = "MCDoubleAction"
    public static let handednessKey = "MCHandedness"
    
    public static func defaults() -> UserDefaults {
        return UserDefaults(suiteName: domain) ?? UserDefaults.standard
    }
    
    public static var isLeftHanded: Bool {
        get {
            CFPreferencesSynchronize(domain as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
            if let num = CFPreferencesCopyValue(handednessKey as CFString, domain as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost) as? NSNumber {
                return num.boolValue
            }
            return defaults().bool(forKey: handednessKey)
        }
        set {
            CFPreferencesSetValue(handednessKey as CFString, NSNumber(value: newValue), domain as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
            CFPreferencesSetValue(handednessKey as CFString, nil, domain as CFString, kCFPreferencesCurrentUser, kCFPreferencesCurrentHost)
            CFPreferencesSynchronize(domain as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
            CFPreferencesSynchronize(domain as CFString, kCFPreferencesCurrentUser, kCFPreferencesCurrentHost)
            defaults().set(newValue, forKey: handednessKey)
        }
    }
    
    public static var defaultCursorScale: Float {
        CFPreferencesSynchronize(domain as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        let val = (CFPreferencesCopyValue(cursorScaleKey as CFString, domain as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost) as? NSNumber)?.floatValue
            ?? defaults().float(forKey: cursorScaleKey)
        return (val >= 0.5 && val <= 16.0) ? val : 1.0
    }
    
    public static var appliedCursorIdentifier: String? {
        get {
            CFPreferencesSynchronize(domain as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
            if let val = CFPreferencesCopyValue(appliedCursorKey as CFString, domain as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost) as? String, !val.isEmpty {
                return val
            }
            CFPreferencesAppSynchronize(domain as CFString)
            if let val = CFPreferencesCopyAppValue(appliedCursorKey as CFString, domain as CFString) as? String, !val.isEmpty {
                return val
            }
            return defaults().string(forKey: appliedCursorKey)
        }
        set {
            if let v = newValue, !v.isEmpty {
                CFPreferencesSetValue(appliedCursorKey as CFString, v as CFString, domain as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
                defaults().set(v, forKey: appliedCursorKey)
            } else {
                CFPreferencesSetValue(appliedCursorKey as CFString, nil, domain as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
                defaults().removeObject(forKey: appliedCursorKey)
            }
            // Clear any legacy ByHost preference that could shadow AnyHost changes
            CFPreferencesSetValue(appliedCursorKey as CFString, nil, domain as CFString, kCFPreferencesCurrentUser, kCFPreferencesCurrentHost)
            CFPreferencesSynchronize(domain as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
            CFPreferencesSynchronize(domain as CFString, kCFPreferencesCurrentUser, kCFPreferencesCurrentHost)
        }
    }
    
    public static var doubleClickAction: Int {
        get { defaults().integer(forKey: doubleActionKey) }
        set { defaults().set(newValue, forKey: doubleActionKey) }
    }
}

public class CapeManager {
    public static let shared = CapeManager()
    public static let capesDirectoryURL: URL = {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return appSupport.appendingPathComponent("Mousecape/capes", isDirectory: true)
    }()
    
    public init() {}
    
    // MARK: - Apply
    public func apply(package: SafeCapePackage, leftHanded: Bool? = nil, resetFirst: Bool = true, verbose: Bool = true) throws {
        let lefty = leftHanded ?? MCPreferences.isLeftHanded
        if verbose {
            print("📦 Applying cape: '\(package.name)' by \(package.author) (v\(package.version))\(lefty ? " [Left-Handed]" : "")...")
        }
        
        // Match original Mousecape: reset existing hooks cleanly and backup defaults first
        if resetFirst {
            _ = resetInternal(clearPreference: false)
        }
        backupCurrentCursors()
        
        // Expand macOS 26/27+ (Tahoe) cursor identifier aliases automatically
        var effectiveCursors = package.cursors
        let compatAliases: [(String, String)] = [
            ("com.apple.coregraphics.Arrow", "com.apple.coregraphics.ArrowS"),
            ("com.apple.coregraphics.ArrowS", "com.apple.coregraphics.Arrow"),
            ("com.apple.coregraphics.IBeam", "com.apple.coregraphics.IBeamS"),
            ("com.apple.coregraphics.IBeamS", "com.apple.coregraphics.IBeam")
        ]
        for (src, dst) in compatAliases {
            if let item = effectiveCursors[src], effectiveCursors[dst] == nil {
                effectiveCursors[dst] = item
            }
        }
        
        var appliedCount = 0
        for (ident, item) in effectiveCursors {
            let isPointer = CursorCatalog.isPointer(ident)
            var hotSpot = item.hotSpot
            if lefty && isPointer {
                hotSpot.x = item.size.width - hotSpot.x - 1
            }
            
            let images = decodeRepresentations(item.representations, flipHorizontally: lefty && isPointer)
            guard !images.isEmpty else {
                if verbose {
                    print("⚠️ Skipping '\(ident)': no valid image representations decoded.")
                }
                continue
            }
            
            let success = CGSBridge.registerCursor(
                identifier: ident,
                size: item.size,
                hotSpot: hotSpot,
                frameCount: item.frameCount,
                frameDuration: item.frameDuration,
                images: images
            )
            
            if success {
                appliedCount += 1
                if verbose {
                    print("  ✓ Registered: \(ident) (\(item.frameCount) frame(s))")
                }
            } else if verbose {
                print("  ✗ Failed to register: \(ident)")
            }
        }
        
        if appliedCount > 0 {
            MCPreferences.appliedCursorIdentifier = package.identifier
            if verbose {
                print("✅ Successfully applied \(appliedCount) cursor(s) from '\(package.name)'!")
            }
        } else {
            throw CapeManagerError.applyFailed("Zero cursors could be registered.")
        }
    }
    
    public func apply(capePath: String, leftHanded: Bool? = nil, resetFirst: Bool = true) throws {
        let url = URL(fileURLWithPath: capePath).standardizedFileURL
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw CapeManagerError.fileNotFound(url.path)
        }
        let package = try SafeCapePackage.load(from: url)
        try apply(package: package, leftHanded: leftHanded, resetFirst: resetFirst)
    }
    
    // MARK: - Reset
    @discardableResult
    private func resetInternal(clearPreference: Bool) -> Bool {
        for key in CursorCatalog.defaultCursors {
            let backupKey = "com.alexzielenski.mousecape.\(key)"
            if CGSBridge.isCursorRegistered(identifier: backupKey) {
                if let data = CGSBridge.fetchCursorImages(identifier: backupKey) {
                    _ = CGSBridge.registerCursor(
                        identifier: key,
                        size: data.size,
                        hotSpot: data.hotSpot,
                        frameCount: data.frameCount,
                        frameDuration: data.frameDuration,
                        images: data.images
                    )
                }
                _ = CGSBridge.removeCursor(identifier: backupKey)
            }
        }
        
        let ok = CGSBridge.resetAllCursors()
        if ok && clearPreference {
            MCPreferences.appliedCursorIdentifier = nil
        }
        return ok
    }
    
    public func reset() throws {
        print("🔄 Restoring default macOS cursors...")
        guard resetInternal(clearPreference: true) else {
            throw CapeManagerError.restoreFailed
        }
        print("✅ System cursors successfully reset to macOS defaults!")
    }
    
    // MARK: - Scale
    public func getScale() -> Float {
        return CGSBridge.getCursorScale()
    }
    
    public func setScale(_ scale: Float) throws {
        guard scale >= 0.5 && scale <= 16.0 else {
            throw CapeManagerError.applyFailed("Scale multiplier must be between 0.5 and 16.0")
        }
        guard CGSBridge.setCursorScale(scale) else {
            throw CapeManagerError.applyFailed("WindowServer rejected cursor scale \(scale)")
        }
        CFPreferencesSetValue(MCPreferences.cursorScaleKey as CFString, NSNumber(value: scale), MCPreferences.domain as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        CFPreferencesSetValue(MCPreferences.cursorScaleKey as CFString, nil, MCPreferences.domain as CFString, kCFPreferencesCurrentUser, kCFPreferencesCurrentHost)
        CFPreferencesSynchronize(MCPreferences.domain as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        CFPreferencesSynchronize(MCPreferences.domain as CFString, kCFPreferencesCurrentUser, kCFPreferencesCurrentHost)
        MCPreferences.defaults().set(scale, forKey: MCPreferences.cursorScaleKey)
        print("✅ Cursor scale updated to: \(scale)x")
    }
    
    // MARK: - Export (with strict Path Traversal protection)
    public func export(capePath: String, outputDir: String) throws {
        let capeURL = URL(fileURLWithPath: capePath).standardizedFileURL
        let destURL = URL(fileURLWithPath: outputDir).standardizedFileURL
        
        let package = try SafeCapePackage.load(from: capeURL)
        try FileManager.default.createDirectory(at: destURL, withIntermediateDirectories: true)
        
        print("📤 Exporting '\(package.name)' to \(destURL.path)...")
        var exportedFiles = 0
        
        for (ident, item) in package.cursors {
            let safeBase = SecurityValidator.safeFileName(ident)
            for (idx, repData) in item.representations.enumerated() {
                let fileName = "\(safeBase)_\(idx).png"
                let targetURL = try SecurityValidator.validateSafeSubpath(fileName: fileName, parentDir: destURL)
                try repData.write(to: targetURL, options: .atomic)
                exportedFiles += 1
            }
        }
        print("✅ Exported \(exportedFiles) PNG image(s) safely to \(destURL.path)")
    }
    
    // MARK: - Dump
    public func dump(outputPath: String, progress: ((Int, Int) -> Bool)? = nil) throws {
        let outputURL = URL(fileURLWithPath: outputPath).standardizedFileURL
        print("💾 Dumping active system cursors to \(outputURL.path)...")
        
        let origScale = CGSBridge.getCursorScale()
        _ = CGSBridge.setCursorScale(16.0)
        _ = CGSHideCursor(CGSBridge.mainConnection)
        defer {
            _ = CGSBridge.setCursorScale(origScale)
            _ = CGSShowCursor(CGSBridge.mainConnection)
        }
        
        let total = CursorCatalog.defaultCursors.count + 45
        var current = 0
        var cursors: [String: SafeCursorItem] = [:]
        
        for key in CursorCatalog.defaultCursors {
            if let progress = progress, !progress(current, total) {
                throw CapeManagerError.createFailed("Cancelled by user")
            }
            if let data = CGSBridge.fetchCursorImages(identifier: key) {
                let pngData = convertImagesToPNGData(data.images)
                if !pngData.isEmpty {
                    cursors[key] = SafeCursorItem(
                        identifier: key,
                        frameCount: data.frameCount,
                        frameDuration: data.frameDuration,
                        hotSpot: data.hotSpot,
                        size: data.size,
                        representations: pngData
                    )
                }
            }
            current += 1
        }
        
        for x in 0..<45 {
            if let progress = progress, !progress(current, total) {
                throw CapeManagerError.createFailed("Cancelled by user")
            }
            let key = "com.apple.cursor.\(x)"
            _ = CoreCursorSet(CGSBridge.mainConnection, Int32(x))
            if let data = CGSBridge.fetchCursorImages(identifier: key) {
                let pngData = convertImagesToPNGData(data.images)
                if !pngData.isEmpty {
                    cursors[key] = SafeCursorItem(
                        identifier: key,
                        frameCount: data.frameCount,
                        frameDuration: data.frameDuration,
                        hotSpot: data.hotSpot,
                        size: data.size,
                        representations: pngData
                    )
                }
            }
            current += 1
        }
        
        _ = progress?(total, total)
        
        let package = SafeCapePackage(
            author: "Apple, Inc.",
            name: "Cursor Dump",
            version: 1.0,
            identifier: "com.alexzielenski.mousecape.dump.\(Int(Date().timeIntervalSince1970))",
            hiDPI: true,
            cursors: cursors
        )
        
        try package.save(to: outputURL)
        print("✅ Successfully dumped \(cursors.count) cursors to \(outputURL.path)")
    }
    
    // MARK: - Create from Directory
    public func createFromDirectory(
        inputDir: String,
        outputPath: String,
        interactive: Bool = true
    ) throws {
        let dirURL = URL(fileURLWithPath: inputDir).standardizedFileURL
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: dirURL.path, isDirectory: &isDir), isDir.boolValue else {
            throw CapeManagerError.createFailed("Directory does not exist: \(dirURL.path)")
        }
        
        let author: String
        let identifier: String
        let name: String
        let capeVersion: Double
        let hiDPI: Bool
        
        if interactive {
            print("Enter metadata for cape:")
            let a = SecurityValidator.safeReadLine(prompt: "Author")
            author = a.isEmpty ? NSUserName() : a
            let idStr = SecurityValidator.safeReadLine(prompt: "Identifier")
            identifier = idStr.isEmpty ? "local.\(SecurityValidator.safeFileName(author)).\(Int(Date().timeIntervalSince1970))" : idStr
            let n = SecurityValidator.safeReadLine(prompt: "Cape Name")
            name = n.isEmpty ? dirURL.lastPathComponent : n
            capeVersion = Double(SecurityValidator.safeReadLine(prompt: "Cape Version (e.g. 1.0)")) ?? 1.0
            let hd = SecurityValidator.safeReadLine(prompt: "HiDPI? (y/n)")
            hiDPI = hd.lowercased() == "y"
        } else {
            author = NSUserName()
            name = dirURL.lastPathComponent
            identifier = "local.\(SecurityValidator.safeFileName(author)).\(SecurityValidator.safeFileName(name)).\(Int(Date().timeIntervalSince1970))"
            capeVersion = 1.0
            hiDPI = true
        }
        
        let subdirs = try FileManager.default.contentsOfDirectory(at: dirURL, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])
        var cursors: [String: SafeCursorItem] = [:]
        
        for subURL in subdirs {
            let res = try subURL.resourceValues(forKeys: [.isDirectoryKey])
            guard res.isDirectory == true else { continue }
            
            let ident = subURL.lastPathComponent
            let files = try FileManager.default.contentsOfDirectory(at: subURL, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles])
                .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
            
            var reps: [Data] = []
            for file in files {
                guard let data = try? SecurityValidator.safeReadFile(at: file, maxSize: 25 * 1024 * 1024),
                      let rep = NSBitmapImageRep(data: data),
                      let png = CGSBridge.retaggedSRGBRep(rep).representation(using: .png, properties: [:]) else {
                    continue
                }
                reps.append(png)
            }
            guard !reps.isEmpty else { continue }
            
            var hotX = 0.0, hotY = 0.0, pW = 32.0, pH = 32.0, fD = 1.0
            var fC = 1
            if interactive {
                print("Need metadata for \(ident):")
                hotX = Double(SecurityValidator.safeReadLine(prompt: "X Hotspot")) ?? 0.0
                hotY = Double(SecurityValidator.safeReadLine(prompt: "Y Hotspot")) ?? 0.0
                pW = Double(SecurityValidator.safeReadLine(prompt: "Points Wide")) ?? 32.0
                pH = Double(SecurityValidator.safeReadLine(prompt: "Points High")) ?? 32.0
                fC = Int(SecurityValidator.safeReadLine(prompt: "Frame Count")) ?? 1
                fD = Double(SecurityValidator.safeReadLine(prompt: "Frame Duration")) ?? 1.0
            } else if let firstRep = NSBitmapImageRep(data: reps[0]) {
                pW = Double(firstRep.pixelsWide) / (hiDPI ? 2.0 : 1.0)
                pH = Double(firstRep.pixelsHigh) / (hiDPI ? 2.0 : 1.0)
            }
            
            try SecurityValidator.validateCursor(width: pW, height: pH, frames: fC)
            cursors[ident] = SafeCursorItem(
                identifier: ident,
                frameCount: fC,
                frameDuration: fD,
                hotSpot: CGPoint(x: hotX, y: hotY),
                size: CGSize(width: pW, height: pH),
                representations: reps
            )
        }
        
        guard !cursors.isEmpty else {
            throw CapeManagerError.createFailed("No valid cursor directories found in \(dirURL.path)")
        }
        
        let outURL = URL(fileURLWithPath: outputPath).standardizedFileURL
        let package = SafeCapePackage(
            author: author,
            name: name,
            version: capeVersion,
            identifier: identifier,
            hiDPI: hiDPI,
            cursors: cursors
        )
        try package.save(to: outURL)
        print("✅ Cape successfully written to \(outURL.path)")
    }
    
    // MARK: - Convert MightyMouse
    public func convertMightyMouse(inputPath: String, outputPath: String, interactive: Bool = true) throws {
        let inURL = URL(fileURLWithPath: inputPath).standardizedFileURL
        guard FileManager.default.fileExists(atPath: inURL.path) else {
            throw CapeManagerError.fileNotFound(inURL.path)
        }
        
        var author = "Unknown"
        var name = inURL.deletingPathExtension().lastPathComponent
        var identifier = "local.import.\(SecurityValidator.safeFileName(name)).\(Int(Date().timeIntervalSince1970))"
        var version = 1.0
        
        if interactive {
            print("Enter metadata for converted cape:")
            let a = SecurityValidator.safeReadLine(prompt: "Author")
            if !a.isEmpty { author = a }
            let idStr = SecurityValidator.safeReadLine(prompt: "Identifier")
            if !idStr.isEmpty { identifier = idStr }
            let n = SecurityValidator.safeReadLine(prompt: "Cape Name")
            if !n.isEmpty { name = n }
            if let v = Double(SecurityValidator.safeReadLine(prompt: "Cape Version")) {
                version = v
            }
        }
        
        let package = try SafeCapePackage.fromMightyMouse(
            url: inURL,
            author: author,
            name: name,
            version: version,
            identifier: identifier
        )
        let outURL = URL(fileURLWithPath: outputPath).standardizedFileURL
        try package.save(to: outURL)
        print("✅ MightyMouse cape converted and saved safely to \(outURL.path)")
    }
    
    // MARK: - Background Listener Daemon (--listen / mousecloakHelper)
    public static func appliedCapeURL(forUser user: String) -> URL? {
        guard !user.isEmpty else { return nil }
        guard let home = NSHomeDirectoryForUser(user) else { return nil }
        
        CFPreferencesSynchronize(MCPreferences.domain as CFString, user as CFString, kCFPreferencesAnyHost)
        CFPreferencesAppSynchronize(MCPreferences.domain as CFString)
        let rawIdent: String? =
            (CFPreferencesCopyValue(MCPreferences.appliedCursorKey as CFString, MCPreferences.domain as CFString, user as CFString, kCFPreferencesAnyHost) as? String)
            ?? (CFPreferencesCopyAppValue(MCPreferences.appliedCursorKey as CFString, MCPreferences.domain as CFString) as? String)
            ?? (CFPreferencesCopyValue(MCPreferences.appliedCursorKey as CFString, MCPreferences.domain as CFString, user as CFString, kCFPreferencesCurrentHost) as? String)
        
        guard let ident = rawIdent, !ident.isEmpty else {
            return nil
        }
        
        let capesDir = URL(fileURLWithPath: home)
            .appendingPathComponent("Library/Application Support/Mousecape/capes", isDirectory: true)
            .standardizedFileURL
        let fileName = SecurityValidator.safeFileName(ident) + ".cape"
        if let candidate = try? SecurityValidator.validateSafeSubpath(fileName: fileName, parentDir: capesDir),
           FileManager.default.fileExists(atPath: candidate.path) {
            return candidate
        }
        
        // Fallback: match by Identifier inside any .cape file in capesDir
        let files = (try? FileManager.default.contentsOfDirectory(at: capesDir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
        for url in files where url.pathExtension.lowercased() == "cape" {
            if let pkg = try? SafeCapePackage.load(from: url), pkg.identifier == ident {
                return url
            }
        }
        return nil
    }
    
    private func reapplyForActiveUser(_ user: String, reason: String, resetFirst: Bool = false) {
        guard let pathURL = CapeManager.appliedCapeURL(forUser: user) else { return }
        print("🔄 Re-applying cape (\(reason)) from \(pathURL.lastPathComponent)...")
        try? apply(capePath: pathURL.path, leftHanded: MCPreferences.isLeftHanded, resetFirst: resetFirst)
        _ = CGSBridge.setCursorScale(MCPreferences.defaultCursorScale)
    }
    
    public func runListener() {
        let storeCallback: SCDynamicStoreCallBack = { store, _, _ in
            guard let consoleUser = SCDynamicStoreCopyConsoleUser(store, nil, nil) as String? else { return }
            if consoleUser == "loginwindow" { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                CapeManager.shared.reapplyForActiveUser(consoleUser, reason: "user switch")
            }
        }
        
        guard let store = SCDynamicStoreCreate(nil, "com.capeflow.ConsoleUser" as CFString, storeCallback, nil) else {
            print("❌ Failed to initialize SCDynamicStore listener")
            return
        }
        let key = SCDynamicStoreKeyCreateConsoleUser(nil)
        let keys = [key] as CFArray
        guard SCDynamicStoreSetNotificationKeys(store, keys, nil) else {
            print("❌ Failed to set SCDynamicStore notification keys")
            return
        }
        
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        CGDisplayRegisterReconfigurationCallback({ _, flags, _ in
            if !flags.contains(.beginConfigurationFlag) {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                    CapeManager.shared.reapplyForActiveUser(NSUserName(), reason: "display reconfigured")
                }
            }
        }, nil)
        
        // Re-apply after wake from sleep or session activation (fast user switching / unlock)
        let wsCenter = NSWorkspace.shared.notificationCenter
        wsCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                CapeManager.shared.reapplyForActiveUser(NSUserName(), reason: "system wake")
            }
        }
        wsCenter.addObserver(forName: NSWorkspace.sessionDidBecomeActiveNotification, object: nil, queue: .main) { _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                CapeManager.shared.reapplyForActiveUser(NSUserName(), reason: "session became active")
            }
        }
        
        // Re-apply when screen unlocks
        DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.apple.screenIsUnlocked"),
            object: nil,
            queue: .main
        ) { _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                CapeManager.shared.reapplyForActiveUser(NSUserName(), reason: "screen unlocked")
            }
        }
        
        print("🎧 Listening for login, wake, unlock, user switch, and display changes...")
        reapplyForActiveUser(NSUserName(), reason: "initial startup")
        
        // Delayed stabilization re-applies after login/boot while WindowServer & Dock finish starting
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            CapeManager.shared.reapplyForActiveUser(NSUserName(), reason: "post-login stabilize 1.5s")
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.0) {
            CapeManager.shared.reapplyForActiveUser(NSUserName(), reason: "post-login stabilize 4.0s")
        }
        
        guard let rls = SCDynamicStoreCreateRunLoopSource(nil, store, 0) else { return }
        CFRunLoopAddSource(CFRunLoopGetCurrent(), rls, .defaultMode)
        CFRunLoopRun()
    }
    
    // MARK: - Helpers
    private func backupCurrentCursors() {
        for key in CursorCatalog.defaultCursors {
            if CGSBridge.isCursorRegistered(identifier: key) {
                let backupIdent = "com.alexzielenski.mousecape.\(key)"
                if !CGSBridge.isCursorRegistered(identifier: backupIdent) {
                    if let data = CGSBridge.fetchCursorImages(identifier: key) {
                        _ = CGSBridge.registerCursor(
                            identifier: backupIdent,
                            size: data.size,
                            hotSpot: data.hotSpot,
                            frameCount: data.frameCount,
                            frameDuration: data.frameDuration,
                            images: data.images
                        )
                    }
                }
            }
        }
    }
    
    private func decodeRepresentations(_ reps: [Data], flipHorizontally: Bool) -> [CGImage] {
        var images: [CGImage] = []
        for data in reps {
            guard let rep = NSBitmapImageRep(data: data),
                  rep.pixelsWide > 0, rep.pixelsHigh > 0 else { continue }
            if flipHorizontally {
                if let flipped = CGSBridge.flipHorizontally(rep) {
                    images.append(flipped)
                }
            } else if let cgImage = CGSBridge.retaggedSRGBRep(rep).cgImage {
                images.append(cgImage)
            }
        }
        return images
    }
    
    private func convertImagesToPNGData(_ images: [CGImage]) -> [Data] {
        var result: [Data] = []
        for cg in images {
            let rep = NSBitmapImageRep(cgImage: cg)
            if let png = rep.representation(using: .png, properties: [:]) {
                result.append(png)
            }
        }
        return result
    }
}

// MARK: - Library Store for GUI
public class CapeLibraryStore: ObservableObject {
    @Published public var capes: [SafeCapePackage] = []
    @Published public var appliedIdentifier: String? = MCPreferences.appliedCursorIdentifier
    @Published public var isHelperInstalled: Bool = false
    @Published public var lastError: String? = nil
    @Published public var dumpProgress: Double = 0
    @Published public var isDumping: Bool = false
    @Published public var newlyImportedPackageToApply: SafeCapePackage? = nil
    @Published public var importedPackagesCount: Int = 1
    
    public static let helperLabel = "com.capeflow.helper"
    public static var launchAgentURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/\(helperLabel).plist")
    }
    
    public init() {
        ensureCapesDirectory()
        loadLibrary()
        refreshHelperStatus()
    }
    
    public func ensureCapesDirectory() {
        try? FileManager.default.createDirectory(at: CapeManager.capesDirectoryURL, withIntermediateDirectories: true)
    }
    
    public func loadLibrary() {
        ensureCapesDirectory()
        appliedIdentifier = MCPreferences.appliedCursorIdentifier
        let files = (try? FileManager.default.contentsOfDirectory(at: CapeManager.capesDirectoryURL, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
        var loaded: [SafeCapePackage] = []
        for url in files where url.pathExtension.lowercased() == "cape" {
            if let pkg = try? SafeCapePackage.load(from: url) {
                loaded.append(pkg)
            }
        }
        capes = loaded.sorted {
            let cmp = $0.name.localizedCaseInsensitiveCompare($1.name)
            if cmp == .orderedSame {
                return $0.author.localizedCaseInsensitiveCompare($1.author) == .orderedAscending
            }
            return cmp == .orderedAscending
        }
    }
    
    public func safeURL(for package: SafeCapePackage) throws -> URL {
        let fileName = SecurityValidator.safeFileName(package.identifier) + ".cape"
        return try SecurityValidator.validateSafeSubpath(fileName: fileName, parentDir: CapeManager.capesDirectoryURL)
    }
    
    public func savePackage(_ package: SafeCapePackage, previousURL: URL? = nil) throws -> SafeCapePackage {
        // Duplicate cursor identifier check just like MCCursorLibrary.save
        var updated = package
        let targetURL = try safeURL(for: updated)
        updated.fileURL = targetURL
        
        if let oldURL = previousURL, oldURL.standardizedFileURL != targetURL.standardizedFileURL {
            try? FileManager.default.removeItem(at: oldURL)
        }
        try updated.save(to: targetURL)
        loadLibrary()
        return updated
    }
    
    public func importCape(at url: URL) throws {
        var pkg = try SafeCapePackage.load(from: url)
        if capes.contains(where: { $0.identifier == pkg.identifier }) {
            pkg.identifier = "\(pkg.identifier).\(UUID().uuidString.prefix(8))"
        }
        _ = try savePackage(pkg)
    }
    
    public func importMightyMouse(at url: URL) throws {
        var pkg = try SafeCapePackage.fromMightyMouse(url: url)
        if capes.contains(where: { $0.identifier == pkg.identifier }) {
            pkg.identifier = "\(pkg.identifier).\(UUID().uuidString.prefix(8))"
        }
        let saved = try savePackage(pkg)
        newlyImportedPackageToApply = saved
    }
    
    private func saveConvertedPackages(_ converted: [SafeCapePackage]) throws -> [SafeCapePackage] {
        var savedPackages: [SafeCapePackage] = []
        for var pkg in converted {
            if capes.contains(where: { $0.identifier == pkg.identifier }) ||
                savedPackages.contains(where: { $0.identifier == pkg.identifier }) {
                pkg.identifier = "\(pkg.identifier).\(UUID().uuidString.prefix(8))"
            }
            let saved = try savePackage(pkg)
            savedPackages.append(saved)
        }
        if let first = savedPackages.first {
            importedPackagesCount = savedPackages.count
            newlyImportedPackageToApply = first
        }
        return savedPackages
    }
    
    @discardableResult
    public func importZip(at url: URL) throws -> [SafeCapePackage] {
        let converted = try ZipImporter.importPackages(fromZip: url)
        return try saveConvertedPackages(converted)
    }
    
    @discardableResult
    public func importDirectory(at url: URL) throws -> [SafeCapePackage] {
        let converted = try ZipImporter.importPackages(fromDirectory: url)
        return try saveConvertedPackages(converted)
    }
    
    public func importAnyFile(at url: URL) throws {
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
            _ = try importDirectory(at: url)
            return
        }
        
        let ext = url.pathExtension.lowercased()
        if ext == "cape" {
            try importCape(at: url)
        } else if ext == "mightymouse" {
            try importMightyMouse(at: url)
        } else if ext == "zip" {
            _ = try importZip(at: url)
        } else if ext == "cur" || ext == "ani" {
            let data = try SecurityValidator.safeReadFile(at: url, maxSize: 25 * 1024 * 1024)
            let asset = (ext == "ani") ? try WindowsCursorDecoder.decodeANI(data: data) : try WindowsCursorDecoder.decodeCUR(data: data)
            guard let composed = CGSBridge.composeSpriteSheet(from: asset.frames),
                  let png = composed.representation(using: .png, properties: [:]) else {
                throw CapeManagerError.createFailed("Failed to convert \(url.lastPathComponent)")
            }
            let targetIDs = WindowsCursorDecoder.guessMacIdentifiers(forFileName: url.lastPathComponent)
            let finalIDs = targetIDs.isEmpty ? ["com.apple.coregraphics.Arrow", "com.apple.coregraphics.ArrowS", "com.apple.cursor.24"] : targetIDs
            var cursors: [String: SafeCursorItem] = [:]
            for macID in finalIDs {
                cursors[macID] = SafeCursorItem(
                    identifier: macID,
                    frameCount: asset.frames.count,
                    frameDuration: asset.frameDuration,
                    hotSpot: asset.hotSpot,
                    size: asset.pointSize,
                    representations: [png]
                )
            }
            let name = url.deletingPathExtension().lastPathComponent
            let pkg = SafeCapePackage(
                author: "Windows Cursor Import",
                name: name,
                version: 1.0,
                identifier: "local.win.\(SecurityValidator.safeFileName(name)).\(Int(Date().timeIntervalSince1970))",
                hiDPI: true,
                cursors: cursors
            )
            let saved = try savePackage(pkg)
            importedPackagesCount = 1
            newlyImportedPackageToApply = saved
        }
    }
    
    public func createNewCape() throws -> SafeCapePackage {
        let pkg = SafeCapePackage()
        return try savePackage(pkg)
    }
    
    public func duplicateCape(_ package: SafeCapePackage) throws {
        var copy = package
        copy.name = "\(package.name) Copy"
        copy.identifier = "\(package.identifier).\(Int(Date().timeIntervalSince1970))"
        copy.fileURL = nil
        _ = try savePackage(copy)
    }
    
    public func deleteCape(_ package: SafeCapePackage) throws {
        if package.identifier == appliedIdentifier {
            try? restoreDefaults()
        }
        if let url = package.fileURL {
            var trashedURL: NSURL? = nil
            try FileManager.default.trashItem(at: url, resultingItemURL: &trashedURL)
        }
        loadLibrary()
    }
    
    public func applyCape(_ package: SafeCapePackage) throws {
        try CapeManager.shared.apply(package: package)
        appliedIdentifier = package.identifier
        if !MCPreferences.defaults().bool(forKey: Self.autoHelperDisabledKey) {
            try? Self.installHelper()
            refreshHelperStatus()
        }
    }
    
    public func restoreDefaults() throws {
        try CapeManager.shared.reset()
        appliedIdentifier = nil
    }
    
    public func dumpSystemCursors() {
        isDumping = true
        dumpProgress = 0
        DispatchQueue.global(qos: .userInitiated).async {
            let tempFile = FileManager.default.temporaryDirectory.appendingPathComponent("MousecapeDump_\(Int(Date().timeIntervalSince1970)).cape")
            do {
                try CapeManager.shared.dump(outputPath: tempFile.path) { cur, tot in
                    DispatchQueue.main.async {
                        self.dumpProgress = tot > 0 ? Double(cur) / Double(tot) : 0
                    }
                    return true
                }
                DispatchQueue.main.async {
                    try? self.importCape(at: tempFile)
                    try? FileManager.default.removeItem(at: tempFile)
                    self.isDumping = false
                }
            } catch {
                DispatchQueue.main.async {
                    self.lastError = error.localizedDescription
                    self.isDumping = false
                }
            }
        }
    }
    
    // MARK: - Safe LaunchAgent Helper Management
    public static let autoHelperDisabledKey = "MCDisableAutoLoginHelper"
    
    public static func resolveHelperBinaryPath() -> String? {
        let installedBundleHelper = "/Applications/CapeFlow.app/Contents/Library/LoginItems/CapeFlowHelper.app/Contents/MacOS/capeflow-cli"
        if FileManager.default.isExecutableFile(atPath: installedBundleHelper) {
            return installedBundleHelper
        }
        let localBundleHelper = Bundle.main.bundleURL
            .appendingPathComponent("Contents/Library/LoginItems/CapeFlowHelper.app/Contents/MacOS/capeflow-cli").path
        if FileManager.default.isExecutableFile(atPath: localBundleHelper) {
            return localBundleHelper
        }
        let installedAppHelper = "/Applications/CapeFlow.app/Contents/MacOS/capeflow-cli"
        if FileManager.default.isExecutableFile(atPath: installedAppHelper) {
            return installedAppHelper
        }
        if let bundled = Bundle.main.executableURL?.deletingLastPathComponent().appendingPathComponent("capeflow-cli").path,
           FileManager.default.isExecutableFile(atPath: bundled) {
            return bundled
        }
        let arg0 = URL(fileURLWithPath: ProcessInfo.processInfo.arguments[0]).standardizedFileURL.path
        if arg0.hasSuffix("/capeflow-cli") && FileManager.default.isExecutableFile(atPath: arg0) {
            return arg0
        }
        return nil
    }
    
    public static func isHelperActiveAndUpToDate() -> Bool {
        guard FileManager.default.fileExists(atPath: launchAgentURL.path),
              let helperBinary = resolveHelperBinaryPath(),
              let data = try? Data(contentsOf: launchAgentURL),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let args = plist["ProgramArguments"] as? [String],
              args.first == helperBinary,
              (plist["LimitLoadToSessionType"] as? String) == "Aqua" else {
            return false
        }
        return true
    }
    
    public static func installHelper() throws {
        guard let helperBinary = resolveHelperBinaryPath() else {
            throw CapeManagerError.createFailed("Could not locate capeflow-cli helper binary.")
        }
        
        // Clean up legacy MousecapeSafe LaunchAgent if migrating to CapeFlow
        let legacyLabel = "com.mousecape.safe.helper"
        let legacyPlist = launchAgentURL.deletingLastPathComponent().appendingPathComponent("\(legacyLabel).plist")
        if FileManager.default.fileExists(atPath: legacyPlist.path) {
            let cleanTask = Process()
            cleanTask.executableURL = URL(fileURLWithPath: "/bin/launchctl")
            cleanTask.arguments = ["bootout", "gui/\(getuid())/\(legacyLabel)"]
            cleanTask.standardOutput = Pipe()
            cleanTask.standardError = Pipe()
            try? cleanTask.run()
            cleanTask.waitUntilExit()
            try? FileManager.default.removeItem(at: legacyPlist)
        }
        if isHelperActiveAndUpToDate() {
            // Ensure it is bootstrapped in the current GUI session
            let uid = getuid()
            let checkTask = Process()
            checkTask.executableURL = URL(fileURLWithPath: "/bin/launchctl")
            checkTask.arguments = ["print", "gui/\(uid)/\(helperLabel)"]
            checkTask.standardOutput = Pipe()
            checkTask.standardError = Pipe()
            try? checkTask.run()
            checkTask.waitUntilExit()
            if checkTask.terminationStatus == 0 {
                return
            }
        }
        
        let logsDir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs", isDirectory: true)
        try? FileManager.default.createDirectory(at: logsDir, withIntermediateDirectories: true)
        let logFile = logsDir.appendingPathComponent("CapeFlowHelper.log").path
        
        let plist: [String: Any] = [
            "Label": helperLabel,
            "ProgramArguments": [helperBinary, "--listen"],
            "RunAtLoad": true,
            "KeepAlive": true,
            "LimitLoadToSessionType": "Aqua",
            "ProcessType": "Interactive",
            "StandardOutPath": logFile,
            "StandardErrorPath": logFile
        ]
        let launchAgentsDir = launchAgentURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: launchAgentsDir, withIntermediateDirectories: true)
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try data.write(to: launchAgentURL, options: .atomic)
        
        let uid = getuid()
        // Bootout existing job if loaded, then bootstrap cleanly into GUI session
        let bootout = Process()
        bootout.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        bootout.arguments = ["bootout", "gui/\(uid)/\(helperLabel)"]
        bootout.standardOutput = Pipe()
        bootout.standardError = Pipe()
        try? bootout.run()
        bootout.waitUntilExit()
        
        let bootstrap = Process()
        bootstrap.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        bootstrap.arguments = ["bootstrap", "gui/\(uid)", launchAgentURL.path]
        bootstrap.standardOutput = Pipe()
        bootstrap.standardError = Pipe()
        try bootstrap.run()
        bootstrap.waitUntilExit()
        
        if bootstrap.terminationStatus != 0 {
            let legacy = Process()
            legacy.executableURL = URL(fileURLWithPath: "/bin/launchctl")
            legacy.arguments = ["load", "-w", launchAgentURL.path]
            try legacy.run()
            legacy.waitUntilExit()
        }
    }
    
    public static func uninstallHelper() {
        let uid = getuid()
        let bootout = Process()
        bootout.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        bootout.arguments = ["bootout", "gui/\(uid)/\(helperLabel)"]
        bootout.standardOutput = Pipe()
        bootout.standardError = Pipe()
        try? bootout.run()
        bootout.waitUntilExit()
        
        let legacy = Process()
        legacy.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        legacy.arguments = ["unload", launchAgentURL.path]
        legacy.standardOutput = Pipe()
        legacy.standardError = Pipe()
        try? legacy.run()
        legacy.waitUntilExit()
        
        try? FileManager.default.removeItem(at: launchAgentURL)
    }
    
    public func refreshHelperStatus() {
        isHelperInstalled = FileManager.default.fileExists(atPath: Self.launchAgentURL.path)
    }
    
    public func toggleHelper() throws {
        if isHelperInstalled {
            MCPreferences.defaults().set(true, forKey: Self.autoHelperDisabledKey)
            CFPreferencesAppSynchronize(MCPreferences.domain as CFString)
            Self.uninstallHelper()
            isHelperInstalled = false
        } else {
            MCPreferences.defaults().set(false, forKey: Self.autoHelperDisabledKey)
            CFPreferencesAppSynchronize(MCPreferences.domain as CFString)
            try Self.installHelper()
            isHelperInstalled = true
        }
    }
}
