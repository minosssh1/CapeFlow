//
//  CGSBridge.swift
//  MousecapeSafe
//
//  Memory-safe, hardened bridge to macOS CoreGraphics & SkyLight WindowServer APIs.
//

import Foundation
import CoreGraphics
import AppKit

// MARK: - Private CGS / CoreGraphics Declarations
@_silgen_name("CGSMainConnectionID")
public func CGSMainConnectionID() -> Int32

@_silgen_name("CGSGetCursorScale")
public func CGSGetCursorScale(_ cid: Int32, _ scale: UnsafeMutablePointer<Float>) -> Int32

@_silgen_name("CGSSetCursorScale")
public func CGSSetCursorScale(_ cid: Int32, _ scale: Float) -> Int32

@_silgen_name("CGSRegisterCursorWithImages")
public func CGSRegisterCursorWithImages(
    _ cid: Int32,
    _ cursorName: UnsafePointer<CChar>,
    _ setGlobally: Bool,
    _ instantly: Bool,
    _ cursorSize: CGSize,
    _ hotspot: CGPoint,
    _ frameCount: UInt,
    _ frameDuration: Double,
    _ imageArray: CFArray,
    _ seed: UnsafeMutablePointer<Int32>
) -> Int32

@_silgen_name("CGSRemoveRegisteredCursor")
public func CGSRemoveRegisteredCursor(_ cid: Int32, _ cursorName: UnsafePointer<CChar>, _ unknownFlag: Bool) -> Int32

@_silgen_name("CoreCursorUnregisterAll")
public func CoreCursorUnregisterAll(_ cid: Int32) -> Int32

@_silgen_name("CoreCursorSet")
public func CoreCursorSet(_ cid: Int32, _ cursorID: Int32) -> Int32

@_silgen_name("CGSGetRegisteredCursorDataSize")
public func CGSGetRegisteredCursorDataSize(_ cid: Int32, _ cursorName: UnsafePointer<CChar>, _ size: UnsafeMutablePointer<Int>) -> Int32

@_silgen_name("CGSShowCursor")
public func CGSShowCursor(_ cid: Int32) -> Int32

@_silgen_name("CGSHideCursor")
public func CGSHideCursor(_ cid: Int32) -> Int32

@_silgen_name("CGSCopyRegisteredCursorImages")
public func CGSCopyRegisteredCursorImages(
    _ cid: Int32,
    _ cursorName: UnsafePointer<CChar>,
    _ imageSize: UnsafeMutablePointer<CGSize>,
    _ hotSpot: UnsafeMutablePointer<CGPoint>,
    _ frameCount: UnsafeMutablePointer<UInt>,
    _ frameDuration: UnsafeMutablePointer<Double>,
    _ imageArray: UnsafeMutablePointer<CFArray?>
) -> Int32

@_silgen_name("CoreCursorCopyImages")
public func CoreCursorCopyImages(
    _ cid: Int32,
    _ cursorID: Int32,
    _ imageArray: UnsafeMutablePointer<CFArray?>,
    _ imageSize: UnsafeMutablePointer<CGSize>,
    _ hotSpot: UnsafeMutablePointer<CGPoint>,
    _ frameCount: UnsafeMutablePointer<UInt>,
    _ frameDuration: UnsafeMutablePointer<Double>
) -> Int32

// MARK: - Cursor Metadata & Constants
public enum CursorCatalog {
    public static let defaultCursors: [String] = [
        "com.apple.coregraphics.Arrow",
        "com.apple.coregraphics.ArrowS",
        "com.apple.coregraphics.IBeam",
        "com.apple.coregraphics.IBeamS",
        "com.apple.coregraphics.IBeamXOR",
        "com.apple.coregraphics.Alias",
        "com.apple.coregraphics.Copy",
        "com.apple.coregraphics.Move",
        "com.apple.coregraphics.ArrowCtx",
        "com.apple.coregraphics.Wait",
        "com.apple.coregraphics.Empty"
    ]
    
    public static let cursorMap: [String: String] = [
        "com.apple.cursor.23": "Resize N-S",
        "com.apple.cursor.9": "Camera 2",
        "com.apple.cursor.26": "IBeam H.",
        "com.apple.cursor.29": "Window NE",
        "com.apple.cursor.4": "Busy",
        "com.apple.coregraphics.ArrowCtx": "Ctx Arrow",
        "com.apple.cursor.12": "Open",
        "com.apple.cursor.32": "Window N-S",
        "com.apple.cursor.35": "Window SE",
        "com.apple.cursor.15": "Counting Down",
        "com.apple.cursor.38": "Window W",
        "com.apple.cursor.18": "Resize E",
        "com.apple.cursor.41": "Cell",
        "com.apple.cursor.21": "Resize N",
        "com.apple.cursor.5": "Copy Drag",
        "com.apple.cursor.24": "Ctx Menu",
        "com.apple.cursor.27": "Window E",
        "com.apple.cursor.30": "Window NE-SW",
        "com.apple.cursor.10": "Camera",
        "com.apple.cursor.33": "Window NW",
        "com.apple.cursor.13": "Pointing",
        "com.apple.coregraphics.IBeamXOR": "IBeamXOR",
        "com.apple.coregraphics.Copy": "Copy",
        "com.apple.coregraphics.Arrow": "Arrow",
        "com.apple.coregraphics.ArrowS": "Arrow (macOS 26+)",
        "com.apple.cursor.16": "Counting Up/Down",
        "com.apple.cursor.36": "Window S",
        "com.apple.cursor.39": "Resize Square",
        "com.apple.cursor.19": "Resize W-E",
        "com.apple.cursor.42": "Zoom In",
        "com.apple.cursor.22": "Resize S",
        "com.apple.coregraphics.IBeam": "IBeam",
        "com.apple.coregraphics.IBeamS": "IBeam (macOS 26+)",
        "com.apple.coregraphics.Move": "Move",
        "com.apple.cursor.7": "Crosshair",
        "com.apple.cursor.25": "Poof",
        "com.apple.coregraphics.Wait": "Wait",
        "com.apple.cursor.2": "Link",
        "com.apple.cursor.28": "Window E-W",
        "com.apple.cursor.31": "Window N",
        "com.apple.cursor.11": "Closed",
        "com.apple.coregraphics.Alias": "Alias",
        "com.apple.coregraphics.Empty": "Empty",
        "com.apple.cursor.14": "Counting Up",
        "com.apple.cursor.34": "Window NW-SE",
        "com.apple.cursor.8": "Crosshair 2",
        "com.apple.cursor.37": "Window SW",
        "com.apple.cursor.17": "Resize W",
        "com.apple.cursor.40": "Help",
        "com.apple.cursor.3": "Forbidden",
        "com.apple.cursor.20": "Cell XOR",
        "com.apple.cursor.43": "Zoom Out"
    ]
    
    public static let pointerNames: Set<String> = [
        "Alias", "Arrow", "Arrow (macOS 26+)", "Busy", "Closed", "Copy Drag", "Counting Down",
        "Counting Up", "Counting Up/Down", "Ctx Menu", "Forbidden", "Link",
        "Move", "Open", "Pointing", "Poof", "Wait", "Zoom In", "Zoom Out"
    ]
    
    public static func name(for identifier: String) -> String {
        return cursorMap[identifier] ?? "Unknown"
    }
    
    public static func identifier(for name: String) -> String {
        if let match = cursorMap.first(where: { $0.value == name })?.key {
            return match
        }
        return UUID().uuidString
    }
    
    public static func isPointer(_ identifier: String) -> Bool {
        guard let name = cursorMap[identifier] else { return false }
        return pointerNames.contains(name)
    }
    
    public static var sortedDisplayNames: [String] {
        return cursorMap.values.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }
}

// MARK: - Safe Swift Wrapper
public enum CGSBridge {
    public static var mainConnection: Int32 {
        return CGSMainConnectionID()
    }
    
    public static func isCursorRegistered(identifier: String) -> Bool {
        guard !identifier.isEmpty, identifier.count <= 256 else { return false }
        var size: Int = 0
        let err = CGSGetRegisteredCursorDataSize(mainConnection, identifier, &size)
        return err == 0 && size > 0
    }
    
    public static func getCursorScale() -> Float {
        var scale: Float = 1.0
        let err = CGSGetCursorScale(mainConnection, &scale)
        if err == 0 && scale >= 0.5 && scale <= 32.0 {
            return scale
        }
        return 1.0
    }
    
    public static func setCursorScale(_ scale: Float) -> Bool {
        guard !scale.isNaN, !scale.isInfinite, scale >= 0.5 && scale <= 16.0 else {
            return false
        }
        let err = CGSSetCursorScale(mainConnection, scale)
        return err == 0
    }
    
    public static func registerCursor(
        identifier: String,
        size: CGSize,
        hotSpot: CGPoint,
        frameCount: Int,
        frameDuration: Double,
        images: [CGImage]
    ) -> Bool {
        guard !identifier.isEmpty, identifier.count <= 256 else { return false }
        guard size.width > 0 && size.width <= 1024 && size.height > 0 && size.height <= 1024 else { return false }
        guard frameCount >= 1 && frameCount <= 24 else { return false }
        guard !images.isEmpty else { return false }
        
        let validDuration = (frameDuration > 0 && !frameDuration.isNaN && !frameDuration.isInfinite) ? frameDuration : 1.0
        let validHotSpot = CGPoint(
            x: (hotSpot.x.isNaN || hotSpot.x.isInfinite) ? 0 : hotSpot.x,
            y: (hotSpot.y.isNaN || hotSpot.y.isInfinite) ? 0 : hotSpot.y
        )
        
        let cfImages = images as CFArray
        var seed: Int32 = 0
        let err = CGSRegisterCursorWithImages(
            mainConnection,
            identifier,
            true,
            true,
            size,
            validHotSpot,
            UInt(frameCount),
            validDuration,
            cfImages,
            &seed
        )
        return err == 0
    }
    
    public static func removeCursor(identifier: String) -> Bool {
        guard !identifier.isEmpty else { return false }
        let err = CGSRemoveRegisteredCursor(mainConnection, identifier, false)
        return err == 0
    }
    
    public static func resetAllCursors() -> Bool {
        let err = CoreCursorUnregisterAll(mainConnection)
        if err == 0 {
            for x in 0..<45 {
                _ = CoreCursorSet(mainConnection, Int32(x))
            }
            return true
        }
        return false
    }
    
    public static func fetchCursorImages(identifier: String) -> (images: [CGImage], size: CGSize, hotSpot: CGPoint, frameCount: Int, frameDuration: Double)? {
        var size = CGSize.zero
        var hotSpot = CGPoint.zero
        var frameCount: UInt = 1
        var frameDuration: Double = 1.0
        var rawImages: CFArray? = nil
        
        var err: Int32 = 0
        if identifier.hasPrefix("com.apple.cursor.") {
            let numStr = identifier.replacingOccurrences(of: "com.apple.cursor.", with: "")
            if let cursorNum = Int32(numStr) {
                err = CoreCursorCopyImages(mainConnection, cursorNum, &rawImages, &size, &hotSpot, &frameCount, &frameDuration)
            } else {
                return nil
            }
        } else {
            err = CGSCopyRegisteredCursorImages(mainConnection, identifier, &size, &hotSpot, &frameCount, &frameDuration, &rawImages)
        }
        
        guard err == 0, let imagesArray = rawImages as? [CGImage], !imagesArray.isEmpty else {
            return nil
        }
        
        return (images: imagesArray, size: size, hotSpot: hotSpot, frameCount: Int(frameCount), frameDuration: frameDuration)
    }
    
    /// Safely retags an NSBitmapImageRep to sRGB and returns CGImage
    public static func retaggedSRGBRep(_ rep: NSBitmapImageRep) -> NSBitmapImageRep {
        if let retagged = rep.retagging(with: .sRGB) {
            return retagged
        }
        return rep
    }
    
    /// Safely flips an NSBitmapImageRep horizontally for left-handed mode
    public static func flipHorizontally(_ rep: NSBitmapImageRep) -> CGImage? {
        let width = rep.pixelsWide
        let height = rep.pixelsHigh
        guard width > 0, height > 0, width <= 4096, height <= 4096 * 24 else { return nil }
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(
                data: nil,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ),
              let srcCG = retaggedSRGBRep(rep).cgImage else {
            return nil
        }
        ctx.translateBy(x: CGFloat(width), y: 0)
        ctx.scaleBy(x: -1, y: 1)
        ctx.draw(srcCG, in: CGRect(x: 0, y: 0, width: width, height: height))
        return ctx.makeImage()
    }
    
    /// Safely stacks multiple frame NSBitmapImageReps vertically into a single sprite sheet representation
    public static func composeSpriteSheet(from frames: [NSBitmapImageRep]) -> NSBitmapImageRep? {
        guard !frames.isEmpty else { return nil }
        if frames.count == 1 { return retaggedSRGBRep(frames[0]) }
        
        let width = frames[0].pixelsWide
        guard width > 0, width <= 4096 else { return nil }
        
        var totalHeight = 0
        for rep in frames {
            guard rep.pixelsWide == width, rep.pixelsHigh > 0 else { return nil }
            let (newTotal, overflow) = totalHeight.addingReportingOverflow(rep.pixelsHigh)
            guard !overflow, newTotal <= 4096 * 24 else { return nil }
            totalHeight = newTotal
        }
        
        guard let newRep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: width,
            pixelsHigh: totalHeight,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .calibratedRGB,
            bytesPerRow: 4 * width,
            bitsPerPixel: 32
        ) else {
            return nil
        }
        
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        guard let ctx = NSGraphicsContext(bitmapImageRep: newRep) else { return nil }
        NSGraphicsContext.current = ctx
        
        var currentY = 0
        for rep in frames.reversed() {
            rep.draw(
                in: NSRect(x: 0, y: currentY, width: rep.pixelsWide, height: rep.pixelsHigh),
                from: .zero,
                operation: .sourceOver,
                fraction: 1.0,
                respectFlipped: true,
                hints: nil
            )
            currentY += rep.pixelsHigh
        }
        
        return retaggedSRGBRep(newRep)
    }
}
