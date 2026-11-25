//
//  GlassTheme.swift
//  MousecapeSafe
//
//  Curated Swiss Specimen Grid theme tokens, contrast calibration helpers,
//  typographic controls, and live cursor hover testbed components.
//

import SwiftUI
import AppKit

/// Stage surface mode for testing cursor silhouettes against different backgrounds.
public enum SpecimenContrastMode: String, CaseIterable, Identifiable {
    case auto = "AUTO"
    case light = "LIGHT"
    case dark = "DARK"
    case grid = "GRID"
    
    public var id: String { rawValue }
}

public enum SwissPalette {
    public static func canvas(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.067, green: 0.067, blue: 0.075) // #111113
            : Color(red: 0.965, green: 0.961, blue: 0.941) // #F6F5F0
    }
    
    public static func elevated(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.095, green: 0.095, blue: 0.105)
            : Color.white.opacity(0.76)
    }
    
    public static func sunken(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.black.opacity(0.32)
            : Color.black.opacity(0.035)
    }
    
    public static func selection(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.065)
            : Color.black.opacity(0.055)
    }
    
    public static func hoverRow(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.035)
            : Color.black.opacity(0.025)
    }
    
    public static func hairline(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.13)
            : Color.black.opacity(0.13)
    }
    
    public static let emerald = Color(red: 0.063, green: 0.725, blue: 0.506) // #10B981
    public static let emeraldButton = Color(red: 0.020, green: 0.588, blue: 0.412) // #059669
    public static let vermilion = Color(red: 0.937, green: 0.267, blue: 0.267) // #EF4444
}

/// Architectural 24pt drafting grid background with crisp 1px lines and zero blur noise.
public struct SwissGridBackdrop: View {
    @Environment(\.colorScheme) private var colorScheme
    public var gridSpacing: CGFloat = 24
    
    public init(gridSpacing: CGFloat = 24) {
        self.gridSpacing = gridSpacing
    }
    
    public var body: some View {
        ZStack {
            SwissPalette.canvas(colorScheme)
            
            Canvas { ctx, size in
                let lineColor = colorScheme == .dark
                    ? Color.white.opacity(0.032)
                    : Color.black.opacity(0.038)
                
                var path = Path()
                var x: CGFloat = 0
                while x <= size.width {
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x, y: size.height))
                    x += gridSpacing
                }
                var y: CGFloat = 0
                while y <= size.height {
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addLine(to: CGPoint(x: size.width, y: y))
                    y += gridSpacing
                }
                ctx.stroke(path, with: .color(lineColor), lineWidth: 1)
            }
        }
        .ignoresSafeArea()
    }
}

/// Computes average opaque luminance of a cursor sprite so light cursors sit on obsidian
/// and dark cursors sit on crisp ivory automatically.
public enum CursorLuminanceAnalyzer {
    public static func prefersDarkStage(for cape: SafeCapePackage) -> Bool {
        let priority = [
            "com.apple.coregraphics.Arrow",
            "com.apple.cursor.13",
            "com.apple.coregraphics.IBeam",
            "com.apple.coregraphics.Wait"
        ]
        for ident in priority {
            if let cursor = cape.cursors[ident], let isLightGlyph = isLightCursor(cursor) {
                return isLightGlyph
            }
        }
        for cursor in cape.cursors.values.prefix(3) {
            if let isLightGlyph = isLightCursor(cursor) {
                return isLightGlyph
            }
        }
        return false
    }
    
    public static func isLightCursor(_ cursor: SafeCursorItem) -> Bool? {
        guard let data = bestPreviewData(for: cursor),
              let rep = NSBitmapImageRep(data: data),
              let cg = rep.cgImage else {
            return nil
        }
        let sampleW = min(32, cg.width)
        let sampleH = min(32, max(1, cg.height / max(1, cursor.frameCount)))
        guard sampleW > 0, sampleH > 0,
              let ctx = CGContext(
                data: nil,
                width: sampleW,
                height: sampleH,
                bitsPerComponent: 8,
                bytesPerRow: sampleW * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else {
            return nil
        }
        let firstFrameH = max(1, cg.height / max(1, cursor.frameCount))
        guard let cropped = cg.cropping(to: CGRect(x: 0, y: 0, width: cg.width, height: firstFrameH)) else {
            return nil
        }
        ctx.draw(cropped, in: CGRect(x: 0, y: 0, width: sampleW, height: sampleH))
        guard let ptr = ctx.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        
        var weightedLuma: Double = 0
        var totalAlpha: Double = 0
        let count = sampleW * sampleH
        for i in 0..<count {
            let off = i * 4
            let a = Double(ptr[off + 3]) / 255.0
            if a > 0.15 {
                let r = (Double(ptr[off]) / 255.0) / max(0.001, a)
                let g = (Double(ptr[off + 1]) / 255.0) / max(0.001, a)
                let b = (Double(ptr[off + 2]) / 255.0) / max(0.001, a)
                let luma = 0.2126 * min(1, r) + 0.7152 * min(1, g) + 0.0722 * min(1, b)
                weightedLuma += luma * a
                totalAlpha += a
            }
        }
        guard totalAlpha > 0 else { return nil }
        return (weightedLuma / totalAlpha) >= 0.48
    }
    
    public static func bestPreviewData(for cursor: SafeCursorItem) -> Data? {
        return cursor.scaledRepresentations[200]
            ?? cursor.scaledRepresentations[100]
            ?? cursor.scaledRepresentations.sorted(by: { $0.key < $1.key }).last?.value
            ?? cursor.representations.first
    }
}

/// Subtle architectural checkerboard for pixel-level sprite inspection
public struct TransparencyCheckerboard: View {
    @Environment(\.colorScheme) private var colorScheme
    public var tileSize: CGFloat = 8
    
    public init(tileSize: CGFloat = 8) {
        self.tileSize = tileSize
    }
    
    public var body: some View {
        Canvas { ctx, size in
            let lightTile = colorScheme == .dark
                ? Color.white.opacity(0.05)
                : Color.white.opacity(0.60)
            let darkTile = colorScheme == .dark
                ? Color.black.opacity(0.24)
                : Color.black.opacity(0.055)
            
            let cols = Int(ceil(size.width / tileSize))
            let rows = Int(ceil(size.height / tileSize))
            for r in 0..<rows {
                for c in 0..<cols {
                    let rect = CGRect(
                        x: CGFloat(c) * tileSize,
                        y: CGFloat(r) * tileSize,
                        width: tileSize,
                        height: tileSize
                    )
                    ctx.fill(Path(rect), with: .color((r + c).isMultiple(of: 2) ? lightTile : darkTile))
                }
            }
        }
    }
}

/// Crisp Swiss 1px-bordered frame box (replaces double-halo glass containers)
public struct SwissFrame<Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    public var background: Color?
    private let content: Content
    
    public init(background: Color? = nil, @ViewBuilder content: () -> Content) {
        self.background = background
        self.content = content()
    }
    
    public var body: some View {
        content
            .background(background ?? SwissPalette.elevated(colorScheme))
            .overlay(
                Rectangle()
                    .strokeBorder(SwissPalette.hairline(colorScheme), lineWidth: 1)
                    .allowsHitTesting(false)
            )
    }
}

/// Swiss typographic outline button style (zero bubbly gradients)
public struct SwissOutlineButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled
    public var isHighlighted: Bool = false
    public var compact: Bool = false
    
    public init(isHighlighted: Bool = false, compact: Bool = false) {
        self.isHighlighted = isHighlighted
        self.compact = compact
    }
    
    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: compact ? 10 : 11, weight: isHighlighted ? .semibold : .medium, design: .monospaced))
            .lineLimit(1)
            .padding(.horizontal, compact ? 6 : 10)
            .padding(.vertical, compact ? 4 : 6)
            .foregroundStyle(
                isHighlighted
                    ? SwissPalette.emerald
                    : (isEnabled ? Color.primary : Color.secondary.opacity(0.5))
            )
            .background(
                configuration.isPressed
                    ? SwissPalette.selection(colorScheme)
                    : (isHighlighted ? SwissPalette.emerald.opacity(0.10) : Color.clear)
            )
            .overlay(
                Rectangle()
                    .strokeBorder(
                        isHighlighted ? SwissPalette.emerald : SwissPalette.hairline(colorScheme),
                        lineWidth: 1
                    )
            )
            .opacity(isEnabled ? 1.0 : 0.45)
    }
}

/// Swiss solid emerald CTA button style
public struct SwissSolidButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    public var color: Color = SwissPalette.emeraldButton
    
    public init(color: Color = SwissPalette.emeraldButton) {
        self.color = color
    }
    
    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 11, weight: .semibold, design: .monospaced))
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .foregroundStyle(Color.white)
            .background(color.opacity(configuration.isPressed ? 0.82 : 1.0))
            .opacity(isEnabled ? 1.0 : 0.45)
    }
}

/// Native Cocoa cursor region so hovering testbed cells activates real system NSCursors
public struct LiveSystemCursorRect: NSViewRepresentable {
    public let cursor: NSCursor
    
    public init(cursor: NSCursor) {
        self.cursor = cursor
    }
    
    public func makeNSView(context: Context) -> CursorRectNSView {
        let view = CursorRectNSView()
        view.assignedCursor = cursor
        return view
    }
    
    public func updateNSView(_ nsView: CursorRectNSView, context: Context) {
        if nsView.assignedCursor !== cursor {
            nsView.assignedCursor = cursor
            nsView.window?.invalidateCursorRects(for: nsView)
        }
    }
    
    public final class CursorRectNSView: NSView {
        var assignedCursor: NSCursor = .arrow
        
        override public func resetCursorRects() {
            discardCursorRects()
            addCursorRect(bounds, cursor: assignedCursor)
        }
    }
}
