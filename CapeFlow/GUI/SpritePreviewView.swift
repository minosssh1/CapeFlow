//
//  SpritePreviewView.swift
//  MousecapeSafe
//
//  Crisp Swiss Specimen sprite-sheet viewer with calibrated checkerboard,
//  precision crosshair HotSpot marker, live frame playback, and Drag-and-Drop.
//

import SwiftUI
import AppKit
import UniformTypeIdentifiers

public final class SpritePreviewState: ObservableObject {
    @Published public var currentFrame: Int = 0
    @Published public var isTargeted: Bool = false
    private var timer: Timer? = nil
    private var activeFrameCount: Int = 1
    private var activeFrameDuration: Double = 1.0
    
    public init() {}
    
    public func configure(frameCount: Int, frameDuration: Double) {
        let fc = max(1, frameCount)
        let fd = max(0.02, frameDuration)
        if fc == activeFrameCount && abs(fd - activeFrameDuration) < 0.001 && timer != nil {
            return
        }
        activeFrameCount = fc
        activeFrameDuration = fd
        stop()
        currentFrame = 0
        guard fc > 1 else { return }
        timer = Timer.scheduledTimer(withTimeInterval: fd, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            self.currentFrame = (self.currentFrame + 1) % max(1, self.activeFrameCount)
        }
    }
    
    public func stop() {
        timer?.invalidate()
        timer = nil
    }
    
    deinit {
        stop()
    }
}

public struct SpritePreviewView: View {
    @Environment(\.colorScheme) private var colorScheme
    public let imageRep: NSBitmapImageRep?
    public let frameCount: Int
    public let frameDuration: Double
    public let hotSpot: CGPoint
    public let cursorSize: CGSize
    public var showHotSpot: Bool = true
    public var flipHorizontally: Bool = false
    public var showBorder: Bool = true
    public var overrideBackground: Color? = nil
    public var onDropImages: (([NSBitmapImageRep], Bool) -> Void)? = nil
    
    @ObservedObject private var animState: SpritePreviewState
    
    public init(
        imageRep: NSBitmapImageRep?,
        frameCount: Int,
        frameDuration: Double,
        hotSpot: CGPoint,
        cursorSize: CGSize,
        showHotSpot: Bool = true,
        flipHorizontally: Bool = false,
        showBorder: Bool = true,
        overrideBackground: Color? = nil,
        animState: SpritePreviewState = SpritePreviewState(),
        onDropImages: (([NSBitmapImageRep], Bool) -> Void)? = nil
    ) {
        self.imageRep = imageRep
        self.frameCount = max(1, frameCount)
        self.frameDuration = max(0.01, frameDuration)
        self.hotSpot = hotSpot
        self.cursorSize = cursorSize
        self.showHotSpot = showHotSpot
        self.flipHorizontally = flipHorizontally
        self.showBorder = showBorder
        self.overrideBackground = overrideBackground
        self.animState = animState
        self.onDropImages = onDropImages
    }
    
    public var body: some View {
        ZStack {
            if let bg = overrideBackground {
                bg
            } else {
                TransparencyCheckerboard(tileSize: 8)
            }
            
            if animState.isTargeted {
                Rectangle()
                    .strokeBorder(SwissPalette.emerald, lineWidth: 2)
                    .background(SwissPalette.emerald.opacity(0.12))
            }
            
            if let rep = imageRep,
               let extracted = extractFrame(from: rep, index: animState.currentFrame % frameCount) {
                GeometryReader { geo in
                    let dispSize = fitSize(cursorSize, in: geo.size)
                    let originX = (geo.size.width - dispSize.width) / 2.0
                    let originY = (geo.size.height - dispSize.height) / 2.0
                    let interp: Image.Interpolation = extracted.pixelWidth < 36 ? .none : .high
                    
                    ZStack(alignment: .topLeading) {
                        Image(nsImage: extracted.image)
                            .resizable()
                            .interpolation(interp)
                            .frame(width: dispSize.width, height: dispSize.height)
                            .scaleEffect(x: flipHorizontally ? -1 : 1, y: 1)
                            .shadow(color: .black.opacity(0.22), radius: 2, x: 0, y: 1)
                            .position(x: geo.size.width / 2.0, y: geo.size.height / 2.0)
                        
                        if showHotSpot && cursorSize.width > 0 && cursorSize.height > 0 {
                            let scaleX = dispSize.width / cursorSize.width
                            let scaleY = dispSize.height / cursorSize.height
                            let effectiveHotX = flipHorizontally ? (cursorSize.width - hotSpot.x - 1) : hotSpot.x
                            let hx = originX + effectiveHotX * scaleX
                            let hy = originY + hotSpot.y * scaleY
                            
                            // Swiss precision crosshair + micro dot for HotSpot
                            ZStack {
                                Rectangle()
                                    .fill(SwissPalette.vermilion.opacity(0.85))
                                    .frame(width: 11, height: 1)
                                Rectangle()
                                    .fill(SwissPalette.vermilion.opacity(0.85))
                                    .frame(width: 1, height: 11)
                                Circle()
                                    .fill(SwissPalette.vermilion)
                                    .frame(width: 5, height: 5)
                                    .overlay(Circle().stroke(Color.white.opacity(0.9), lineWidth: 0.7))
                            }
                            .position(x: hx, y: hy)
                        }
                    }
                }
            } else {
                VStack(spacing: 4) {
                    Image(systemName: "plus")
                        .font(.system(size: 15, weight: .regular, design: .monospaced))
                        .foregroundStyle(.secondary)
                    Text("DROP PNG / TIFF")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .overlay(
            Rectangle()
                .strokeBorder(showBorder ? SwissPalette.hairline(colorScheme) : Color.clear, lineWidth: 1)
                .allowsHitTesting(false)
        )
        .onAppear { animState.configure(frameCount: frameCount, frameDuration: frameDuration) }
        .onDisappear { animState.stop() }
        .onChange(of: frameCount) { _, newVal in animState.configure(frameCount: newVal, frameDuration: frameDuration) }
        .onChange(of: frameDuration) { _, newVal in animState.configure(frameCount: frameCount, frameDuration: newVal) }
        .onDrop(of: [.fileURL, .image, .png, .tiff], isTargeted: $animState.isTargeted) { providers in
            handleDrop(providers: providers)
        }
    }
    
    private func fitSize(_ target: CGSize, in bounds: CGSize) -> CGSize {
        let w = max(1, target.width)
        let h = max(1, target.height)
        let pad: CGFloat = 16
        let maxW = max(16, bounds.width - pad)
        let maxH = max(16, bounds.height - pad)
        let ratio = min(maxW / w, maxH / h, 2.4)
        return CGSize(width: w * ratio, height: h * ratio)
    }
    
    private func extractFrame(from rep: NSBitmapImageRep, index: Int) -> (image: NSImage, pixelWidth: Int)? {
        guard let cg = rep.cgImage else { return nil }
        let totalH = cg.height
        let frameH = max(1, totalH / max(1, frameCount))
        let y = min(max(0, index * frameH), max(0, totalH - frameH))
        let cropRect = CGRect(x: 0, y: y, width: cg.width, height: frameH)
        guard let cropped = cg.cropping(to: cropRect) else { return nil }
        return (NSImage(cgImage: cropped, size: NSSize(width: cg.width, height: frameH)), cg.width)
    }
    
    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        guard let onDropImages = onDropImages else { return false }
        let isOptionHeld = NSEvent.modifierFlags.contains(.option)
        var collectedReps: [NSBitmapImageRep] = []
        let group = DispatchGroup()
        let lock = NSLock()
        
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                group.enter()
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    defer { group.leave() }
                    if let url = url,
                       let data = try? SecurityValidator.safeReadFile(at: url, maxSize: 25 * 1024 * 1024),
                       let rep = NSBitmapImageRep(data: data) {
                        lock.lock()
                        collectedReps.append(rep)
                        lock.unlock()
                    }
                }
            } else if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                group.enter()
                provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                    defer { group.leave() }
                    if let data = data, data.count <= 25 * 1024 * 1024, let rep = NSBitmapImageRep(data: data) {
                        lock.lock()
                        collectedReps.append(rep)
                        lock.unlock()
                    }
                }
            }
        }
        
        group.notify(queue: .main) {
            if !collectedReps.isEmpty {
                onDropImages(collectedReps, isOptionHeld)
            }
        }
        return true
    }
}
