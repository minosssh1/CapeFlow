//
//  render_screenshots.swift
//  Renders real pixel-accurate AppKit/SwiftUI screenshots of MousecapeSafe's windows
//  by hosting them inside real offscreen NSWindows and flushing layout + display passes.
//

import SwiftUI
import AppKit

enum ToolbarShowcaseKind {
    case library
    case editor
    case settings
}

struct WindowShowcaseFrame<Content: View>: View {
    let title: String
    let toolbarKind: ToolbarShowcaseKind
    let content: Content

    init(title: String, toolbarKind: ToolbarShowcaseKind, @ViewBuilder content: () -> Content) {
        self.title = title
        self.toolbarKind = toolbarKind
        self.content = content()
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                HStack(spacing: 7) {
                    Circle().fill(Color(red: 1.0, green: 0.37, blue: 0.34)).frame(width: 11, height: 11)
                    Circle().fill(Color(red: 1.0, green: 0.74, blue: 0.18)).frame(width: 11, height: 11)
                    Circle().fill(Color(red: 0.16, green: 0.78, blue: 0.25)).frame(width: 11, height: 11)
                }
                Text(title)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.92))
                    .lineLimit(1)

                Spacer()

                switch toolbarKind {
                case .library:
                    HStack(spacing: 6) {
                        toolbarBtn("plus", "New Cape")
                        toolbarBtn("folder.badge.plus", "Import Folder")
                        toolbarBtn("doc.zipper", "Import ZIP / File")
                        toolbarBtn("checkmark.circle", "Apply")
                        toolbarBtn("pencil", "Edit")
                        toolbarBtn("tray.and.arrow.down", "Dump Cursors")
                    }
                case .editor:
                    HStack(spacing: 6) {
                        pillText("Done")
                        pillText("Revert")
                        pillText("Save")
                        pillText("Apply", prominent: true)
                    }
                case .settings:
                    EmptyView()
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(Color(red: 0.095, green: 0.098, blue: 0.112))

            Rectangle().fill(Color.white.opacity(0.12)).frame(height: 1)

            content
        }
        .background(Color(red: 0.067, green: 0.067, blue: 0.075))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.white.opacity(0.16), lineWidth: 1)
        )
        .padding(14)
        .background(Color(red: 0.045, green: 0.048, blue: 0.062))
        .environment(\.colorScheme, .dark)
    }

    private func toolbarBtn(_ icon: String, _ label: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 11))
            Text(label).font(.system(size: 11))
        }
        .foregroundStyle(Color.white.opacity(0.86))
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background(Color.white.opacity(0.07))
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
    }

    private func pillText(_ text: String, prominent: Bool = false) -> some View {
        Text(text)
            .font(.system(size: 11, weight: prominent ? .semibold : .regular))
            .foregroundStyle(.white)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(prominent ? Color.accentColor : Color.white.opacity(0.08))
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
    }
}

@MainActor
func captureViewViaNSWindow<V: View>(view: V, width: CGFloat, height: CGFloat, path: String) {
    let rect = NSRect(x: -5000, y: -5000, width: width, height: height)
    let win = NSWindow(
        contentRect: rect,
        styleMask: [.borderless],
        backing: .buffered,
        defer: false
    )
    win.appearance = NSAppearance(named: .darkAqua)
    win.backgroundColor = .black

    let hosting = NSHostingView(rootView: view.frame(width: width, height: height))
    hosting.frame = NSRect(x: 0, y: 0, width: width, height: height)
    hosting.appearance = NSAppearance(named: .darkAqua)
    win.contentView = hosting
    win.orderFront(nil)

    // Pump RunLoop so SwiftUI .onAppear, LazyVStack children, NSScrollView, and AppKit controls lay out completely
    for _ in 0..<8 {
        win.layoutIfNeeded()
        win.displayIfNeeded()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
    }

    let bounds = hosting.bounds
    guard let rep = hosting.bitmapImageRepForCachingDisplay(in: bounds) else {
        fatalError("Failed allocating bitmap")
    }
    hosting.cacheDisplay(in: bounds, to: rep)

    guard let png = rep.representation(using: .png, properties: [:]) else {
        fatalError("Failed encoding PNG")
    }
    try! png.write(to: URL(fileURLWithPath: path))
    win.orderOut(nil)
    print("✅ Rendered AppKit/SwiftUI screenshot: \(path)")
}

@main
struct ScreenshotGeneratorMain {
    @MainActor
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        app.appearance = NSAppearance(named: .darkAqua)

        let store = CapeLibraryStore()
        store.loadLibrary()
        store.refreshHelperStatus()

        let outDir = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("assets/screenshots")
        try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

        // 1. Real LibraryView Screenshot
        let libWindow = WindowShowcaseFrame(title: "MousecapeSafe", toolbarKind: .library) {
            LibraryView(store: store)
        }
        captureViewViaNSWindow(view: libWindow, width: 880, height: 555, path: outDir.appendingPathComponent("library_main.png").path)

        // 2. Real CapeEditorView Screenshot (highlighting Arrow cursor)
        if let sampleCape = store.capes.first {
            let editor = CapeEditorView(store: store, package: sampleCape)
            if let arrow = editor.vm.orderedCursors.first(where: { $0.identifier == "com.apple.coregraphics.Arrow" }) ?? editor.vm.orderedCursors.first {
                editor.vm.selection = .cursor(arrow.id)
            }
            let editorWindow = WindowShowcaseFrame(title: "\(sampleCape.name) — Editor", toolbarKind: .editor) {
                editor
            }
            captureViewViaNSWindow(view: editorWindow, width: 920, height: 620, path: outDir.appendingPathComponent("editor_detail.png").path)
        }

        // 3. Real PreferencesView Screenshot
        let prefsWindow = WindowShowcaseFrame(title: "MousecapeSafe Settings", toolbarKind: .settings) {
            PreferencesView(store: store)
        }
        captureViewViaNSWindow(view: prefsWindow, width: 548, height: 505, path: outDir.appendingPathComponent("preferences.png").path)
    }
}
