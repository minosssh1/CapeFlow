import AppKit
import ImageIO
import UniformTypeIdentifiers

enum Language {
    case ru
    case en
}

// MARK: - Helper Math
func lerp(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat {
    return a + (b - a) * t
}

func easeInOutCubic(_ t: CGFloat) -> CGFloat {
    let x = max(0, min(1, t))
    return x < 0.5 ? 4 * x * x * x : 1 - pow(-2 * x + 2, 3) / 2
}

func easeOutBack(_ t: CGFloat) -> CGFloat {
    let x = max(0, min(1, t))
    let c1: CGFloat = 1.70158
    let c3 = c1 + 1
    return 1 + c3 * pow(x - 1, 3) + c1 * pow(x - 1, 2)
}

// MARK: - Drawing Utilities
struct DrawUtils {
    static let emerald = NSColor(red: 0.063, green: 0.725, blue: 0.506, alpha: 1.0)
    static let sky = NSColor(red: 0.220, green: 0.741, blue: 0.973, alpha: 1.0)
    static let hairline = NSColor(white: 1.0, alpha: 0.13)

    static func drawBackground(ctx: CGContext, rect: CGRect) {
        let colors = [
            NSColor(red: 0.075, green: 0.082, blue: 0.115, alpha: 1.0).cgColor,
            NSColor(red: 0.043, green: 0.047, blue: 0.063, alpha: 1.0).cgColor
        ] as CFArray
        let cs = CGColorSpaceCreateDeviceRGB()
        let grad = CGGradient(colorsSpace: cs, colors: colors, locations: [0.0, 1.0])!
        ctx.drawLinearGradient(grad, start: CGPoint(x: rect.midX, y: rect.maxY), end: CGPoint(x: rect.midX, y: rect.minY), options: [])

        // Subtle emerald/sky studio glow matching DockFlow dark slate mood
        let spotColors = [
            NSColor(red: 0.06, green: 0.55, blue: 0.45, alpha: 0.18).cgColor,
            NSColor(red: 0.10, green: 0.25, blue: 0.45, alpha: 0.0).cgColor
        ] as CFArray
        let spot = CGGradient(colorsSpace: cs, colors: spotColors, locations: [0.0, 1.0])!
        ctx.drawRadialGradient(spot, startCenter: CGPoint(x: rect.midX, y: rect.midY + 60), startRadius: 0, endCenter: CGPoint(x: rect.midX, y: rect.midY + 60), endRadius: 400, options: [])

        // Subtle 24px drafting grid
        ctx.saveGState()
        ctx.setStrokeColor(NSColor(white: 1.0, alpha: 0.028).cgColor)
        ctx.setLineWidth(1)
        var x: CGFloat = 0
        while x <= rect.width {
            ctx.move(to: CGPoint(x: x, y: 0))
            ctx.addLine(to: CGPoint(x: x, y: rect.height))
            x += 24
        }
        var y: CGFloat = 0
        while y <= rect.height {
            ctx.move(to: CGPoint(x: 0, y: y))
            ctx.addLine(to: CGPoint(x: rect.width, y: y))
            y += 24
        }
        ctx.strokePath()
        ctx.restoreGState()
    }

    static func drawText(ctx: CGContext, text: String, point: CGPoint, font: NSFont, color: NSColor, alignCenter: Bool = false) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color
        ]
        let str = NSAttributedString(string: text, attributes: attrs)
        let size = str.size()
        let drawPoint = alignCenter ? CGPoint(x: point.x - size.width / 2, y: point.y - size.height / 2) : point
        str.draw(at: drawPoint)
    }

    static func drawHeader(ctx: CGContext, width: CGFloat, topY: CGFloat, title: String, subtitle: String) {
        let iconRect = CGRect(x: width / 2 - 15, y: topY - 14, width: 30, height: 30)
        let iconPath = CGPath(roundedRect: iconRect, cornerWidth: 7.5, cornerHeight: 7.5, transform: nil)
        ctx.saveGState()
        ctx.addPath(iconPath)
        ctx.clip()
        let iconColors = [
            NSColor(red: 0.06, green: 0.72, blue: 0.51, alpha: 1.0).cgColor,
            NSColor(red: 0.12, green: 0.48, blue: 0.88, alpha: 1.0).cgColor
        ] as CFArray
        let iconGrad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: iconColors, locations: [0, 1])!
        ctx.drawLinearGradient(iconGrad, start: CGPoint(x: iconRect.minX, y: iconRect.maxY), end: CGPoint(x: iconRect.maxX, y: iconRect.minY), options: [])
        ctx.restoreGState()

        // Mini cursor glyph inside icon
        let p = CGMutablePath()
        let ox = iconRect.midX - 5
        let oy = iconRect.midY + 6
        p.move(to: CGPoint(x: ox, y: oy))
        p.addLine(to: CGPoint(x: ox, y: oy - 13))
        p.addLine(to: CGPoint(x: ox + 3.5, y: oy - 9.5))
        p.addLine(to: CGPoint(x: ox + 6.5, y: oy - 14.5))
        p.addLine(to: CGPoint(x: ox + 9, y: oy - 13.2))
        p.addLine(to: CGPoint(x: ox + 6.2, y: oy - 8.5))
        p.addLine(to: CGPoint(x: ox + 10.5, y: oy - 8.2))
        p.closeSubpath()
        ctx.saveGState()
        ctx.setFillColor(NSColor.white.cgColor)
        ctx.addPath(p)
        ctx.fillPath()
        ctx.restoreGState()

        drawText(ctx: ctx, text: title, point: CGPoint(x: width / 2, y: topY - 33), font: NSFont.systemFont(ofSize: 19, weight: .bold), color: .white, alignCenter: true)
        drawText(ctx: ctx, text: subtitle, point: CGPoint(x: width / 2, y: topY - 51), font: NSFont.systemFont(ofSize: 12, weight: .medium), color: NSColor(white: 0.72, alpha: 1.0), alignCenter: true)
    }

    static func drawSplitCardShell(ctx: CGContext, rect: CGRect, titleBottom: String) {
        ctx.saveGState()
        let path = CGPath(roundedRect: rect, cornerWidth: 14, cornerHeight: 14, transform: nil)
        ctx.setFillColor(NSColor(red: 0.082, green: 0.088, blue: 0.115, alpha: 0.88).cgColor)
        ctx.addPath(path)
        ctx.fillPath()
        ctx.setStrokeColor(NSColor(white: 1.0, alpha: 0.10).cgColor)
        ctx.setLineWidth(1)
        ctx.addPath(path)
        ctx.strokePath()
        ctx.restoreGState()

        drawText(ctx: ctx, text: titleBottom, point: CGPoint(x: rect.midX, y: rect.minY + 20), font: NSFont.systemFont(ofSize: 13, weight: .semibold), color: .white, alignCenter: true)
    }

    static func drawMaterialArrow(ctx: CGContext, tip: CGPoint, scale: CGFloat = 1.0, isDarkTheme: Bool, isClicking: Bool = false) {
        if isClicking {
            ctx.saveGState()
            ctx.setFillColor(emerald.withAlphaComponent(0.32).cgColor)
            ctx.fillEllipse(in: CGRect(x: tip.x - 14, y: tip.y - 14, width: 28, height: 28))
            ctx.restoreGState()
        }

        ctx.saveGState()
        ctx.translateBy(x: tip.x, y: tip.y)
        ctx.scaleBy(x: scale, y: scale)
        ctx.setShadow(offset: CGSize(width: 0, height: -2), blur: 5, color: NSColor(white: 0, alpha: 0.55).cgColor)

        let p = CGMutablePath()
        p.move(to: CGPoint(x: 0, y: 0))
        p.addLine(to: CGPoint(x: 0, y: -20))
        p.addLine(to: CGPoint(x: 5, y: -15.5))
        p.addLine(to: CGPoint(x: 9, y: -23))
        p.addLine(to: CGPoint(x: 12.5, y: -21.2))
        p.addLine(to: CGPoint(x: 8.6, y: -14))
        p.addLine(to: CGPoint(x: 15.5, y: -13.6))
        p.closeSubpath()

        let fillCol = isDarkTheme ? NSColor(red: 0.11, green: 0.12, blue: 0.15, alpha: 1) : NSColor.white
        let strokeCol = isDarkTheme ? NSColor.white : NSColor(red: 0.10, green: 0.10, blue: 0.13, alpha: 1)
        ctx.setFillColor(fillCol.cgColor)
        ctx.addPath(p)
        ctx.fillPath()

        ctx.setStrokeColor(strokeCol.cgColor)
        ctx.setLineWidth(1.8)
        ctx.setLineJoin(.round)
        ctx.addPath(p)
        ctx.strokePath()
        ctx.restoreGState()
    }

    static func drawIBeamCursor(ctx: CGContext, center: CGPoint, isDarkTheme: Bool) {
        ctx.saveGState()
        ctx.translateBy(x: center.x, y: center.y)
        ctx.setShadow(offset: CGSize(width: 0, height: -2), blur: 4, color: NSColor(white: 0, alpha: 0.45).cgColor)

        let strokeCol = isDarkTheme ? NSColor.white : NSColor.black
        let fillCol = isDarkTheme ? NSColor(red: 0.11, green: 0.12, blue: 0.15, alpha: 1) : NSColor.white

        for (col, lw) in [(strokeCol, CGFloat(3.8)), (fillCol, CGFloat(1.8))] {
            ctx.setStrokeColor(col.cgColor)
            ctx.setLineWidth(lw)
            ctx.setLineCap(.round)
            ctx.move(to: CGPoint(x: 0, y: -9)); ctx.addLine(to: CGPoint(x: 0, y: 9))
            ctx.move(to: CGPoint(x: -4.5, y: 9)); ctx.addLine(to: CGPoint(x: 4.5, y: 9))
            ctx.move(to: CGPoint(x: -4.5, y: -9)); ctx.addLine(to: CGPoint(x: 4.5, y: -9))
            ctx.move(to: CGPoint(x: -3, y: 0)); ctx.addLine(to: CGPoint(x: 3, y: 0))
            ctx.strokePath()
        }
        ctx.restoreGState()
    }

    static func drawPointerHand(ctx: CGContext, pos: CGPoint, isDarkTheme: Bool) {
        ctx.saveGState()
        ctx.translateBy(x: pos.x, y: pos.y)
        ctx.setShadow(offset: CGSize(width: 0, height: -2), blur: 4, color: NSColor(white: 0, alpha: 0.45).cgColor)

        let p = CGMutablePath()
        p.move(to: CGPoint(x: 0, y: 0))
        p.addLine(to: CGPoint(x: 0, y: -11))
        p.addLine(to: CGPoint(x: -3.5, y: -9))
        p.addLine(to: CGPoint(x: 2, y: -18))
        p.addLine(to: CGPoint(x: 11, y: -18))
        p.addLine(to: CGPoint(x: 11, y: -8))
        p.addLine(to: CGPoint(x: 3.5, y: -8))
        p.addLine(to: CGPoint(x: 3.5, y: 0))
        p.closeSubpath()

        ctx.setFillColor((isDarkTheme ? NSColor(red: 0.11, green: 0.12, blue: 0.15, alpha: 1) : NSColor.white).cgColor)
        ctx.addPath(p)
        ctx.fillPath()
        ctx.setStrokeColor((isDarkTheme ? NSColor.white : NSColor.black).cgColor)
        ctx.setLineWidth(1.6)
        ctx.setLineJoin(.round)
        ctx.addPath(p)
        ctx.strokePath()
        ctx.restoreGState()
    }

    static func drawSpinner(ctx: CGContext, center: CGPoint, angle: CGFloat, radius: CGFloat = 11) {
        ctx.saveGState()
        ctx.setStrokeColor(NSColor(white: 1.0, alpha: 0.20).cgColor)
        ctx.setLineWidth(3.0)
        ctx.strokeEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))

        ctx.setStrokeColor(sky.cgColor)
        ctx.setLineWidth(3.2)
        ctx.setLineCap(.round)
        let arc = CGMutablePath()
        arc.addArc(center: center, radius: radius, startAngle: angle, endAngle: angle + 1.8, clockwise: false)
        ctx.addPath(arc)
        ctx.strokePath()
        ctx.restoreGState()
    }

    static func drawMockMacWindow(ctx: CGContext, rect: CGRect, title: String, fill: NSColor = NSColor(red: 0.067, green: 0.067, blue: 0.075, alpha: 1)) {
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -4), blur: 14, color: NSColor(white: 0, alpha: 0.55).cgColor)
        let path = CGPath(roundedRect: rect, cornerWidth: 10, cornerHeight: 10, transform: nil)
        ctx.setFillColor(fill.cgColor)
        ctx.addPath(path)
        ctx.fillPath()
        ctx.restoreGState()

        ctx.saveGState()
        ctx.setStrokeColor(hairline.cgColor)
        ctx.setLineWidth(1)
        let borderPath = CGPath(roundedRect: rect, cornerWidth: 10, cornerHeight: 10, transform: nil)
        ctx.addPath(borderPath)
        ctx.strokePath()

        let barH: CGFloat = 24
        ctx.setFillColor(NSColor(white: 1.0, alpha: 0.04).cgColor)
        ctx.fill(CGRect(x: rect.minX, y: rect.maxY - barH, width: rect.width, height: barH))
        ctx.setStrokeColor(hairline.cgColor)
        ctx.move(to: CGPoint(x: rect.minX, y: rect.maxY - barH))
        ctx.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - barH))
        ctx.strokePath()

        let dotY = rect.maxY - 12
        let cols: [NSColor] = [
            NSColor(red: 1.0, green: 0.37, blue: 0.34, alpha: 1),
            NSColor(red: 1.0, green: 0.74, blue: 0.18, alpha: 1),
            NSColor(red: 0.16, green: 0.78, blue: 0.25, alpha: 1)
        ]
        for (i, c) in cols.enumerated() {
            ctx.setFillColor(c.cgColor)
            ctx.fillEllipse(in: CGRect(x: rect.minX + 10 + CGFloat(i * 13) - 4, y: dotY - 4, width: 8, height: 8))
        }
        drawText(ctx: ctx, text: title, point: CGPoint(x: rect.midX, y: dotY - 1), font: NSFont.monospacedSystemFont(ofSize: 9.5, weight: .semibold), color: NSColor(white: 0.80, alpha: 1), alignCenter: true)
        ctx.restoreGState()
    }
}

// MARK: - GIF Rendering Engine
func createGIF(width: Int, height: Int, frameCount: Int, fps: Double, outputPath: String, drawFrame: (CGContext, Int) -> Void) {
    let url = URL(fileURLWithPath: outputPath) as CFURL
    guard let destination = CGImageDestinationCreateWithURL(url, UTType.gif.identifier as CFString, frameCount, nil) else {
        fatalError("Failed to create GIF destination at \(outputPath)")
    }
    let gifProps = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary
    CGImageDestinationSetProperties(destination, gifProps)
    let frameProps = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 1.0 / fps]] as CFDictionary

    let scale: CGFloat = 2.0
    let pxW = Int(CGFloat(width) * scale)
    let pxH = Int(CGFloat(height) * scale)
    let cs = CGColorSpaceCreateDeviceRGB()

    for f in 0..<frameCount {
        guard let ctx = CGContext(
            data: nil,
            width: pxW,
            height: pxH,
            bitsPerComponent: 8,
            bytesPerRow: pxW * 4,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        ) else { continue }

        ctx.scaleBy(x: scale, y: scale)
        let nsCtx = NSGraphicsContext(cgContext: ctx, flipped: false)
        NSGraphicsContext.current = nsCtx
        drawFrame(ctx, f)
        NSGraphicsContext.current = nil

        if let cgImage = ctx.makeImage() {
            CGImageDestinationAddImage(destination, cgImage, frameProps)
        }
    }

    if !CGImageDestinationFinalize(destination) {
        fatalError("Failed finalizing GIF \(outputPath)")
    }
    print("✅ Generated GIF: \(outputPath)")
}

// MARK: - GIF 1: Apply & Persistence across macOS Windows + Reboot
func renderApplyAndPersistGIF(lang: Language, outputPath: String) {
    let w = 760
    let h = 440
    let frames = 90 // 3.6s loop @ 25fps

    let title = (lang == .ru) ? "MousecapeSafe — Мгновенная смена курсора" : "MousecapeSafe — Instant Cursor Themes"
    let subtitle = (lang == .ru)
        ? "Swiss Specimen UI • Работает после смены окон и перезагрузки macOS"
        : "Swiss Specimen UI • Survives window switches & macOS reboots"
    let leftLbl = (lang == .ru) ? "Выбор темы + Live-проверка" : "Pick Pack + Live Hover Testbed"
    let rightLbl = (lang == .ru) ? "Смена окон (ArrowS) и автозапуск" : "Window Switch & LaunchAgent Persistence"

    createGIF(width: w, height: h, frameCount: frames, fps: 25.0, outputPath: outputPath) { ctx, frame in
        let ptW = CGFloat(w), ptH = CGFloat(h)
        DrawUtils.drawBackground(ctx: ctx, rect: CGRect(x: 0, y: 0, width: ptW, height: ptH))
        DrawUtils.drawHeader(ctx: ctx, width: ptW, topY: ptH - 22, title: title, subtitle: subtitle)

        let cardW = (ptW - 60) / 2
        let cardH: CGFloat = 318
        let cardY: CGFloat = 20
        let leftCard = CGRect(x: 20, y: cardY, width: cardW, height: cardH)
        let rightCard = CGRect(x: ptW - cardW - 20, y: cardY, width: cardW, height: cardH)

        DrawUtils.drawSplitCardShell(ctx: ctx, rect: leftCard, titleBottom: leftLbl)
        DrawUtils.drawSplitCardShell(ctx: ctx, rect: rightCard, titleBottom: rightLbl)

        let t = CGFloat(frame) / CGFloat(frames)

        // LEFT CARD: Mini Swiss UI showing theme click -> apply -> cursor morph
        let appRect = CGRect(x: leftCard.minX + 18, y: leftCard.minY + 48, width: leftCard.width - 36, height: 246)
        DrawUtils.drawMockMacWindow(ctx: ctx, rect: appRect, title: "MousecapeSafe")

        let row1 = CGRect(x: appRect.minX + 10, y: appRect.maxY - 68, width: appRect.width - 20, height: 34)
        let row2 = CGRect(x: appRect.minX + 10, y: appRect.maxY - 106, width: appRect.width - 20, height: 34)
        let isAppliedDark = t >= 0.34

        for (idx, r) in [row1, row2].enumerated() {
            let active = (idx == 0 && isAppliedDark)
            ctx.saveGState()
            ctx.setFillColor((active ? NSColor(white: 1.0, alpha: 0.08) : NSColor(white: 1.0, alpha: 0.02)).cgColor)
            ctx.fill(r)
            ctx.setStrokeColor((active ? DrawUtils.emerald : DrawUtils.hairline).cgColor)
            ctx.setLineWidth(1)
            ctx.stroke(r)
            let name = idx == 0 ? "01  Material Rounded Dark" : "02  Material Rounded Light"
            DrawUtils.drawText(ctx: ctx, text: name, point: CGPoint(x: r.minX + 10, y: r.midY - 6), font: NSFont.monospacedSystemFont(ofSize: 10.5, weight: active ? .bold : .regular), color: active ? .white : NSColor(white: 0.72, alpha: 1))
            let badgeText = active ? "● LIVE" : "APPLY"
            DrawUtils.drawText(ctx: ctx, text: badgeText, point: CGPoint(x: r.maxX - 30, y: r.midY), font: NSFont.monospacedSystemFont(ofSize: 9.5, weight: .bold), color: active ? DrawUtils.emerald : NSColor(white: 0.60, alpha: 1), alignCenter: true)
            ctx.restoreGState()
        }

        // Mini Testbed inside left app window
        let linkCell = CGRect(x: appRect.minX + 10, y: appRect.minY + 14, width: (appRect.width - 28) / 2, height: 52)
        let textCell = CGRect(x: linkCell.maxX + 8, y: appRect.minY + 14, width: (appRect.width - 28) / 2, height: 52)
        let hoverLink = (t >= 0.50 && t < 0.72)
        let hoverText = (t >= 0.72 && t <= 0.96)

        for (cell, lbl, active) in [(linkCell, "Pointer Link", hoverLink), (textCell, "IBeam Input", hoverText)] {
            ctx.saveGState()
            ctx.setFillColor(NSColor(white: 1.0, alpha: active ? 0.09 : 0.03).cgColor)
            ctx.fill(cell)
            ctx.setStrokeColor((active ? DrawUtils.sky : DrawUtils.hairline).cgColor)
            ctx.stroke(cell)
            DrawUtils.drawText(ctx: ctx, text: lbl, point: CGPoint(x: cell.midX, y: cell.midY), font: NSFont.monospacedSystemFont(ofSize: 10, weight: .medium), color: active ? .white : NSColor(white: 0.65, alpha: 1), alignCenter: true)
            ctx.restoreGState()
        }

        // Specimen Center Bar
        let specRect = CGRect(x: appRect.minX + 10, y: textCell.maxY + 10, width: appRect.width - 20, height: 48)
        ctx.saveGState()
        ctx.setFillColor(NSColor(white: 0.96, alpha: 1).cgColor)
        ctx.fill(specRect)
        DrawUtils.drawMaterialArrow(ctx: ctx, tip: CGPoint(x: specRect.midX - 38, y: specRect.midY + 10), scale: 0.95, isDarkTheme: true)
        DrawUtils.drawIBeamCursor(ctx: ctx, center: CGPoint(x: specRect.midX, y: specRect.midY), isDarkTheme: true)
        DrawUtils.drawSpinner(ctx: ctx, center: CGPoint(x: specRect.midX + 38, y: specRect.midY), angle: t * 2 * .pi * 3, radius: 10)
        ctx.restoreGState()

        // Animate Cursor moving on Left Card
        let applyPt = CGPoint(x: row1.maxX - 30, y: row1.midY)
        let linkPt = CGPoint(x: linkCell.midX, y: linkCell.midY + 4)
        let textPt = CGPoint(x: textCell.midX, y: textCell.midY)
        var curPos = CGPoint(x: appRect.midX + 40, y: appRect.midY + 40)
        var clicking = false

        if t < 0.28 {
            let p = easeInOutCubic(t / 0.28)
            curPos = CGPoint(x: lerp(appRect.midX + 40, applyPt.x, p), y: lerp(appRect.midY + 30, applyPt.y, p))
        } else if t < 0.38 {
            curPos = applyPt
            clicking = (t >= 0.30 && t <= 0.36)
        } else if t < 0.56 {
            let p = easeInOutCubic((t - 0.38) / 0.18)
            curPos = CGPoint(x: lerp(applyPt.x, linkPt.x, p), y: lerp(applyPt.y, linkPt.y, p))
        } else if t < 0.72 {
            curPos = linkPt
        } else if t < 0.86 {
            let p = easeInOutCubic((t - 0.72) / 0.14)
            curPos = CGPoint(x: lerp(linkPt.x, textPt.x, p), y: lerp(linkPt.y, textPt.y, p))
        } else {
            curPos = textPt
        }

        if hoverText {
            DrawUtils.drawIBeamCursor(ctx: ctx, center: curPos, isDarkTheme: true)
        } else if hoverLink {
            DrawUtils.drawPointerHand(ctx: ctx, pos: curPos, isDarkTheme: true)
        } else {
            DrawUtils.drawMaterialArrow(ctx: ctx, tip: curPos, scale: 1.0, isDarkTheme: isAppliedDark, isClicking: clicking)
        }

        // RIGHT CARD: Window Switch (Safari -> Terminal) + Reboot Sync Persistence
        let winA = CGRect(x: rightCard.minX + 20, y: rightCard.minY + 128, width: 152, height: 112)
        let winB = CGRect(x: rightCard.maxX - 172, y: rightCard.minY + 148, width: 152, height: 112)
        DrawUtils.drawMockMacWindow(ctx: ctx, rect: winA, title: "Safari", fill: NSColor(red: 0.10, green: 0.12, blue: 0.17, alpha: 1))
        DrawUtils.drawMockMacWindow(ctx: ctx, rect: winB, title: "Terminal", fill: NSColor(red: 0.08, green: 0.09, blue: 0.12, alpha: 1))

        // Persistence Telemetry Pill inside right card
        let pillRect = CGRect(x: rightCard.minX + 20, y: rightCard.minY + 52, width: rightCard.width - 40, height: 54)
        ctx.saveGState()
        ctx.setFillColor(NSColor(white: 1.0, alpha: 0.04).cgColor)
        ctx.fill(pillRect)
        ctx.setStrokeColor(DrawUtils.emerald.withAlphaComponent(0.6).cgColor)
        ctx.stroke(pillRect)
        let line1 = (lang == .ru) ? "● DAEMON: ACTIVE (AnyHost Sync)" : "● DAEMON: ACTIVE (AnyHost Sync)"
        let line2 = (lang == .ru) ? "ArrowS + IBeamS • Автовосстановление после ребута" : "ArrowS + IBeamS synced • Post-Reboot Restore"
        DrawUtils.drawText(ctx: ctx, text: line1, point: CGPoint(x: pillRect.minX + 10, y: pillRect.midY + 6), font: NSFont.monospacedSystemFont(ofSize: 10.2, weight: .bold), color: DrawUtils.emerald)
        DrawUtils.drawText(ctx: ctx, text: line2, point: CGPoint(x: pillRect.minX + 10, y: pillRect.midY - 12), font: NSFont.monospacedSystemFont(ofSize: 8.6, weight: .regular), color: NSColor(white: 0.72, alpha: 1))
        ctx.restoreGState()

        // Cursor smoothly crossing Safari <-> Terminal without resetting to stock macOS cursor!
        let pCross = (sin(t * 2 * .pi) + 1) / 2
        let rightCur = CGPoint(
            x: lerp(winA.midX - 10, winB.midX + 10, easeInOutCubic(pCross)),
            y: lerp(winA.midY - 5, winB.midY, easeInOutCubic(pCross))
        )
        DrawUtils.drawMaterialArrow(ctx: ctx, tip: rightCur, scale: 1.12, isDarkTheme: true)
    }
}

// MARK: - GIF 2: Drag & Drop ZIP / Folder Auto-Converter
func renderZipImportGIF(lang: Language, outputPath: String) {
    let w = 760
    let h = 440
    let frames = 90

    let title = (lang == .ru) ? "MousecapeSafe — Конвертер ZIP и папок" : "MousecapeSafe — ZIP & Folder Auto-Converter"
    let subtitle = (lang == .ru)
        ? "Перетащите любой архив Windows курсоров (.cur / .ani / .inf) и примените сразу"
        : "Drop any Windows cursor archive (.cur / .ani / .inf) and apply in one click"
    let leftLbl = (lang == .ru) ? "1. Перетащите .zip или папку" : "1. Drag & Drop .zip or Folder"
    let rightLbl = (lang == .ru) ? "2. Автосборка HiDPI + Apply Now" : "2. HiDPI Decode + Apply Now"

    createGIF(width: w, height: h, frameCount: frames, fps: 25.0, outputPath: outputPath) { ctx, frame in
        let ptW = CGFloat(w), ptH = CGFloat(h)
        DrawUtils.drawBackground(ctx: ctx, rect: CGRect(x: 0, y: 0, width: ptW, height: ptH))
        DrawUtils.drawHeader(ctx: ctx, width: ptW, topY: ptH - 22, title: title, subtitle: subtitle)

        let cardW = (ptW - 60) / 2
        let cardH: CGFloat = 318
        let cardY: CGFloat = 20
        let leftCard = CGRect(x: 20, y: cardY, width: cardW, height: cardH)
        let rightCard = CGRect(x: ptW - cardW - 20, y: cardY, width: cardW, height: cardH)

        DrawUtils.drawSplitCardShell(ctx: ctx, rect: leftCard, titleBottom: leftLbl)
        DrawUtils.drawSplitCardShell(ctx: ctx, rect: rightCard, titleBottom: rightLbl)

        let t = CGFloat(frame) / CGFloat(frames)

        // LEFT CARD: Drop Zone + Flying ZIP Bundle
        let dropZone = CGRect(x: leftCard.minX + 24, y: leftCard.minY + 56, width: leftCard.width - 48, height: 170)
        let dropTargeted = (t >= 0.25 && t < 0.55)
        ctx.saveGState()
        ctx.setFillColor((dropTargeted ? DrawUtils.emerald.withAlphaComponent(0.14) : NSColor(white: 1.0, alpha: 0.03)).cgColor)
        ctx.fill(dropZone)
        ctx.setStrokeColor((dropTargeted ? DrawUtils.emerald : DrawUtils.hairline).cgColor)
        ctx.setLineWidth(dropTargeted ? 2.0 : 1.2)
        ctx.setLineDash(phase: t * 24, lengths: [6, 4])
        ctx.stroke(dropZone)
        ctx.restoreGState()

        DrawUtils.drawText(
            ctx: ctx,
            text: dropTargeted ? "DROP TO CONVERT PACK" : ".ZIP / FOLDER / .CUR / .ANI",
            point: CGPoint(x: dropZone.midX, y: dropZone.minY + 26),
            font: NSFont.monospacedSystemFont(ofSize: 10.5, weight: .bold),
            color: dropTargeted ? DrawUtils.emerald : NSColor(white: 0.65, alpha: 1),
            alignCenter: true
        )

        // ZIP Package card flying into DropZone
        let zipStart = CGPoint(x: leftCard.midX - 55, y: leftCard.maxY - 38)
        let zipEnd = CGPoint(x: dropZone.midX, y: dropZone.midY + 18)
        let pMove = easeInOutCubic(min(1, t / 0.42))
        let zipPos = CGPoint(x: lerp(zipStart.x, zipEnd.x, pMove), y: lerp(zipStart.y, zipEnd.y, pMove))
        let zipScale: CGFloat = t > 0.45 ? max(0.0, 1.0 - (t - 0.45) * 6.0) : 1.0

        if zipScale > 0.05 {
            let zw: CGFloat = 112 * zipScale
            let zh: CGFloat = 56 * zipScale
            let zr = CGRect(x: zipPos.x - zw / 2, y: zipPos.y - zh / 2, width: zw, height: zh)
            ctx.saveGState()
            ctx.setFillColor(NSColor(red: 0.16, green: 0.22, blue: 0.34, alpha: 0.96).cgColor)
            let zp = CGPath(roundedRect: zr, cornerWidth: 10 * zipScale, cornerHeight: 10 * zipScale, transform: nil)
            ctx.addPath(zp)
            ctx.fillPath()
            ctx.setStrokeColor(DrawUtils.sky.cgColor)
            ctx.setLineWidth(1.5)
            ctx.addPath(zp)
            ctx.strokePath()
            if zipScale > 0.6 {
                DrawUtils.drawText(ctx: ctx, text: "📦 Material.zip", point: CGPoint(x: zr.midX, y: zr.midY + 7), font: NSFont.systemFont(ofSize: 11.5, weight: .bold), color: .white, alignCenter: true)
                DrawUtils.drawText(ctx: ctx, text: ".cur · .ani · .inf", point: CGPoint(x: zr.midX, y: zr.midY - 9), font: NSFont.monospacedSystemFont(ofSize: 9.5, weight: .medium), color: DrawUtils.sky, alignCenter: true)
            }
            ctx.restoreGState()
        }

        // Cursor carrying ZIP
        if t < 0.48 {
            DrawUtils.drawMaterialArrow(ctx: ctx, tip: CGPoint(x: zipPos.x + 14, y: zipPos.y - 6), scale: 0.95, isDarkTheme: true)
        } else {
            DrawUtils.drawSpinner(ctx: ctx, center: CGPoint(x: dropZone.midX, y: dropZone.midY + 12), angle: t * 2 * .pi * 4, radius: 13)
        }

        // RIGHT CARD: Parsed & Ready Dialog + Apply Now
        let outWin = CGRect(x: rightCard.minX + 18, y: rightCard.minY + 50, width: rightCard.width - 36, height: 244)
        DrawUtils.drawMockMacWindow(ctx: ctx, rect: outWin, title: "Auto-Converter")

        let stageR = CGRect(x: outWin.minX + 12, y: outWin.maxY - 122, width: outWin.width - 24, height: 84)
        ctx.saveGState()
        ctx.setFillColor(NSColor(white: 0.96, alpha: 1).cgColor)
        ctx.fill(stageR)
        ctx.setStrokeColor(DrawUtils.hairline.cgColor)
        ctx.stroke(stageR)

        let ready = (t >= 0.46)
        if ready {
            DrawUtils.drawMaterialArrow(ctx: ctx, tip: CGPoint(x: stageR.midX - 54, y: stageR.midY + 12), scale: 1.15, isDarkTheme: true)
            DrawUtils.drawPointerHand(ctx: ctx, pos: CGPoint(x: stageR.midX - 6, y: stageR.midY + 10), isDarkTheme: true)
            DrawUtils.drawSpinner(ctx: ctx, center: CGPoint(x: stageR.midX + 46, y: stageR.midY), angle: t * 2 * .pi * 3.5, radius: 12)
        } else {
            DrawUtils.drawSpinner(ctx: ctx, center: CGPoint(x: stageR.midX, y: stageR.midY), angle: t * 2 * .pi * 4, radius: 13)
        }
        ctx.restoreGState()

        let specLine = ready ? "44 GLYPHS · 28×28 PT · HOTSPOT (4, 4)" : "PARSING .CUR / .ANI FRAMES..."
        DrawUtils.drawText(ctx: ctx, text: specLine, point: CGPoint(x: outWin.midX, y: stageR.minY - 18), font: NSFont.monospacedSystemFont(ofSize: 9.8, weight: .semibold), color: ready ? DrawUtils.emerald : NSColor(white: 0.65, alpha: 1), alignCenter: true)

        let btnRect = CGRect(x: outWin.minX + 20, y: outWin.minY + 18, width: outWin.width - 40, height: 34)
        let applied = (t >= 0.70)
        ctx.saveGState()
        ctx.setFillColor((applied ? DrawUtils.emerald : DrawUtils.sky).withAlphaComponent(ready ? 1.0 : 0.35).cgColor)
        let bp = CGPath(roundedRect: btnRect, cornerWidth: 6, cornerHeight: 6, transform: nil)
        ctx.addPath(bp)
        ctx.fillPath()
        let btnText = applied
            ? (lang == .ru ? "● ПРИМЕНЕНО К СИСТЕМЕ" : "● APPLIED TO SYSTEM")
            : (lang == .ru ? "ПРИМЕНИТЬ СРАЗУ" : "APPLY NOW")
        DrawUtils.drawText(ctx: ctx, text: btnText, point: CGPoint(x: btnRect.midX, y: btnRect.midY), font: NSFont.monospacedSystemFont(ofSize: 10.5, weight: .bold), color: .white, alignCenter: true)
        ctx.restoreGState()

        if t >= 0.50 && t < 0.90 {
            let pClick = min(1, (t - 0.50) / 0.16)
            let cp = CGPoint(
                x: lerp(outWin.midX + 55, btnRect.midX + 10, easeInOutCubic(pClick)),
                y: lerp(outWin.midY + 40, btnRect.midY, easeInOutCubic(pClick))
            )
            DrawUtils.drawMaterialArrow(ctx: ctx, tip: cp, scale: 1.0, isDarkTheme: applied, isClicking: (t >= 0.66 && t <= 0.72))
        }
    }
}

// MARK: - Main Entry
let fm = FileManager.default
let scriptDir = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent()
let projectRoot: URL = {
    let cwd = URL(fileURLWithPath: fm.currentDirectoryPath)
    if fm.fileExists(atPath: cwd.appendingPathComponent("MousecapeSafe").path) { return cwd }
    return scriptDir.deletingLastPathComponent().deletingLastPathComponent()
}()
let assetsDir = projectRoot.appendingPathComponent("assets")
try? fm.createDirectory(at: assetsDir, withIntermediateDirectories: true)

renderApplyAndPersistGIF(lang: .ru, outputPath: assetsDir.appendingPathComponent("demo_apply_persist_ru.gif").path)
renderApplyAndPersistGIF(lang: .en, outputPath: assetsDir.appendingPathComponent("demo_apply_persist_en.gif").path)
renderZipImportGIF(lang: .ru, outputPath: assetsDir.appendingPathComponent("demo_zip_import_ru.gif").path)
renderZipImportGIF(lang: .en, outputPath: assetsDir.appendingPathComponent("demo_zip_import_en.gif").path)
print("🎉 All MousecapeSafe GIFs generated successfully!")
