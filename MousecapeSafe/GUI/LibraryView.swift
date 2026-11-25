//
//  LibraryView.swift
//  MousecapeSafe
//
//  Curated Swiss Specimen Grid Library UI:
//  two-column index catalogue + calibrated specimen & live cursor testbed,
//  keeping top toolbar buttons completely untouched.
//

import SwiftUI
import AppKit
import UniformTypeIdentifiers

public final class LibraryViewModel: ObservableObject {
    @Published public var selectedCapeID: String? = nil
    @Published public var editingPackage: SafeCapePackage? = nil
    @Published public var alertMessage: String? = nil
    @Published public var isDropTargeted: Bool = false
    @Published public var contrastMode: SpecimenContrastMode = .auto
    @Published public var inspectedRoleIdentifier: String = "com.apple.coregraphics.Arrow"
    
    public init() {}
}

public struct LibraryView: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject public var store: CapeLibraryStore
    @ObservedObject private var vm = LibraryViewModel()
    
    private let showcaseRoles: [(ident: String, label: String)] = [
        ("com.apple.coregraphics.Arrow", "ARROW"),
        ("com.apple.cursor.13", "POINTER"),
        ("com.apple.coregraphics.IBeam", "IBEAM"),
        ("com.apple.coregraphics.Wait", "WAIT"),
        ("com.apple.cursor.19", "RESIZE")
    ]
    
    public init(store: CapeLibraryStore) {
        self.store = store
    }
    
    public var body: some View {
        ZStack {
            SwissGridBackdrop()
            
            if store.capes.isEmpty {
                emptyCatalogueView
            } else {
                HStack(spacing: 0) {
                    // MARK: Left Column — Modular Pack Index Catalogue
                    cataloguePane
                        .frame(minWidth: 410, maxWidth: .infinity, maxHeight: .infinity)
                    
                    Rectangle()
                        .fill(SwissPalette.hairline(colorScheme))
                        .frame(width: 1)
                        .ignoresSafeArea()
                    
                    // MARK: Right Column — Specimen & Live Testbed
                    specimenPane
                        .frame(minWidth: 330, idealWidth: 365, maxWidth: 420, maxHeight: .infinity)
                }
            }
            
            if vm.isDropTargeted {
                dropOverlay
            }
        }
        .onAppear {
            ensureSelection()
            store.refreshHelperStatus()
        }
        .onChange(of: store.capes.count) { _, _ in
            ensureSelection()
        }
        .onDrop(of: [.fileURL], isTargeted: $vm.isDropTargeted) { providers in
            handleFileDrop(providers: providers)
        }
        // Top Toolbar kept untouched as requested
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button(action: createAndEditCape) {
                    Label("New Cape", systemImage: "plus")
                }
                .help("Create New Cape")
                
                Button(action: openImportFolderPanel) {
                    Label("Import Folder", systemImage: "folder.badge.plus")
                }
                .help("Analyze and Import a Folder of Cursors")
                
                Button(action: openImportPanel) {
                    Label("Import ZIP / File", systemImage: "doc.zipper")
                }
                .help("Import Folder, .zip Archive, .cur, .ani, .cape, or .MightyMouse")
                
                Button(action: {
                    if let sel = selectedCape { applyCape(sel) }
                }) {
                    Label("Apply", systemImage: "checkmark.circle")
                }
                .disabled(selectedCape == nil)
                .help("Apply Selected Cape")
                
                Button(action: {
                    if let sel = selectedCape { vm.editingPackage = sel }
                }) {
                    Label("Edit", systemImage: "pencil")
                }
                .disabled(selectedCape == nil)
                .help("Edit Selected Cape")
                
                Button(action: { store.dumpSystemCursors() }) {
                    Label("Dump Cursors", systemImage: "tray.and.arrow.down")
                }
                .help("Dump Current System Cursors")
            }
        }
        .sheet(item: $vm.editingPackage) { pkg in
            CapeEditorView(store: store, package: pkg) {
                vm.editingPackage = nil
            }
        }
        .sheet(isPresented: $store.isDumping) {
            ZStack {
                SwissGridBackdrop()
                SwissFrame {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            Text("SYSTEM / DUMP CURSORS")
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("\(Int(store.dumpProgress * 100))%")
                                .font(.system(size: 12, weight: .bold, design: .monospaced))
                                .monospacedDigit()
                                .foregroundStyle(SwissPalette.emerald)
                        }
                        ProgressView(value: store.dumpProgress)
                            .frame(width: 280)
                        Text("Capturing active WindowServer cursor sprites...")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                    .padding(20)
                }
                .padding(24)
            }
        }
        .alert("MousecapeSafe", isPresented: Binding(
            get: { vm.alertMessage != nil || store.lastError != nil },
            set: { if !$0 { vm.alertMessage = nil; store.lastError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(vm.alertMessage ?? store.lastError ?? "")
        }
        .alert("Cursor Pack Converted!", isPresented: Binding(
            get: { store.newlyImportedPackageToApply != nil },
            set: { if !$0 { store.newlyImportedPackageToApply = nil } }
        )) {
            Button("Apply Now") {
                if let pkg = store.newlyImportedPackageToApply {
                    vm.selectedCapeID = pkg.identifier
                    applyCape(pkg)
                }
                store.newlyImportedPackageToApply = nil
            }
            .keyboardShortcut(.defaultAction)
            Button("Keep in Library", role: .cancel) {
                if let pkg = store.newlyImportedPackageToApply {
                    vm.selectedCapeID = pkg.identifier
                }
                store.newlyImportedPackageToApply = nil
            }
        } message: {
            if let pkg = store.newlyImportedPackageToApply {
                if store.importedPackagesCount > 1 {
                    Text("Detected & converted \(store.importedPackagesCount) cursor packs! Apply '\(pkg.name)' (\(pkg.cursors.count) cursors) to the system now?")
                } else {
                    Text("'\(pkg.name)' (\(pkg.cursors.count) cursors) was converted to macOS format. Apply it to the system now?")
                }
            }
        }
        .frame(minWidth: 780, minHeight: 500)
    }
    
    // MARK: - Left Catalogue Pane
    private var cataloguePane: some View {
        VStack(spacing: 0) {
            // Index Table Header
            HStack {
                Text("INDEX / PACK CATALOGUE (\(store.capes.count))")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.secondary)
                Spacer()
                if let activeIdx = activeOrdinalString {
                    Text("ACTIVE: \(activeIdx)")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(SwissPalette.emerald)
                } else {
                    Text("ACTIVE: DEFAULT")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 16)
            .frame(height: 36)
            
            Rectangle().fill(SwissPalette.hairline(colorScheme)).frame(height: 1)
            
            // Flat Hairline-Divided Pack Index Rows
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(store.capes.enumerated()), id: \.element.id) { idx, cape in
                        SwissCapeIndexRow(
                            indexLabel: String(format: "%02d", idx + 1),
                            cape: cape,
                            isApplied: cape.identifier == store.appliedIdentifier,
                            isSelected: cape.identifier == vm.selectedCapeID,
                            onSelect: { vm.selectedCapeID = cape.identifier },
                            onApply: { applyCape(cape) }
                        )
                        .contentShape(Rectangle())
                        .onTapGesture(count: 2) {
                            vm.selectedCapeID = cape.identifier
                            handleDoubleClick(cape)
                        }
                        .onTapGesture(count: 1) {
                            vm.selectedCapeID = cape.identifier
                        }
                        .contextMenu {
                            Button("Apply") { applyCape(cape) }
                            Button("Edit") { vm.editingPackage = cape }
                            Button("Duplicate") { duplicateCape(cape) }
                            Divider()
                            Button("Export PNGs...") { exportCape(cape) }
                            if let url = cape.fileURL {
                                Button("Show in Finder") {
                                    NSWorkspace.shared.activateFileViewerSelecting([url])
                                }
                            }
                            Divider()
                            Button("Move to Trash", role: .destructive) { deleteCape(cape) }
                        }
                        
                        Rectangle().fill(SwissPalette.hairline(colorScheme)).frame(height: 1)
                    }
                }
            }
            
            Rectangle().fill(SwissPalette.hairline(colorScheme)).frame(height: 1)
            
            // Persistence & Restore Footer
            HStack(spacing: 10) {
                Circle()
                    .fill(store.isHelperInstalled ? SwissPalette.emerald : Color.secondary.opacity(0.4))
                    .frame(width: 7, height: 7)
                Text(store.isHelperInstalled ? "PERSISTENCE: LAUNCHAGENT + ANYHOST" : "PERSISTENCE: MANUAL ONLY")
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                
                Spacer()
                
                Button {
                    do {
                        try store.restoreDefaults()
                    } catch {
                        vm.alertMessage = error.localizedDescription
                    }
                } label: {
                    Text("RESTORE DEFAULTS")
                        .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                        .underline(store.appliedIdentifier != nil)
                }
                .buttonStyle(.plain)
                .foregroundStyle(store.appliedIdentifier != nil ? Color.primary : Color.secondary.opacity(0.5))
                .disabled(store.appliedIdentifier == nil)
            }
            .padding(.horizontal, 16)
            .frame(height: 38)
            .background(SwissPalette.sunken(colorScheme))
        }
    }
    
    // MARK: - Right Specimen & Testbed Pane
    @ViewBuilder
    private var specimenPane: some View {
        if let cape = selectedCape ?? store.capes.first {
            let ordinal = selectedOrdinalString(for: cape)
            let scaleTags = availableScalesLabel(for: cape)
            let isApplied = cape.identifier == store.appliedIdentifier
            let darkStage = stagePrefersDark(for: cape)
            let stageBg: Color = {
                switch vm.contrastMode {
                case .grid: return Color.clear
                case .dark: return Color(red: 0.094, green: 0.094, blue: 0.106)
                case .light: return Color(red: 0.985, green: 0.985, blue: 0.985)
                case .auto:
                    return darkStage
                        ? Color(red: 0.094, green: 0.094, blue: 0.106)
                        : Color(red: 0.985, green: 0.985, blue: 0.985)
                }
            }()
            let stageFg: Color = (vm.contrastMode == .grid)
                ? .secondary
                : ((vm.contrastMode == .dark || (vm.contrastMode == .auto && darkStage)) ? Color.white.opacity(0.65) : Color.black.opacity(0.60))
            let primaryCursor = resolveShowcaseCursor(in: cape, preferredIdent: vm.inspectedRoleIdentifier)
                ?? cape.cursors["com.apple.coregraphics.Arrow"]
                ?? cape.cursors.values.first
            
            VStack(spacing: 0) {
                // Specimen Header
                HStack {
                    Text("SPECIMEN · \(ordinal)")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(scaleTags)
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 16)
                .frame(height: 36)
                
                Rectangle().fill(SwissPalette.hairline(colorScheme)).frame(height: 1)
                
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        // Selected Pack Title & Spec Readout
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 8) {
                                Text(cape.name)
                                    .font(.system(size: 15, weight: .semibold))
                                    .lineLimit(1)
                                Spacer()
                                if isApplied {
                                    Text("● LIVE")
                                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                                        .foregroundStyle(SwissPalette.emerald)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .overlay(Rectangle().strokeBorder(SwissPalette.emerald, lineWidth: 1))
                                }
                            }
                            Text("BY \(cape.author.uppercased()) · \(cape.cursors.count) GLYPHS · v\(String(format: "%.1f", cape.version))")
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        
                        // Contrast Mode Bar + Calibrated Big Specimen Stage
                        VStack(spacing: 0) {
                            HStack(spacing: 4) {
                                Text("SURFACE:")
                                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                Spacer()
                                ForEach(SpecimenContrastMode.allCases) { mode in
                                    Button {
                                        vm.contrastMode = mode
                                    } label: {
                                        Text(mode.rawValue)
                                            .font(.system(size: 10, weight: vm.contrastMode == mode ? .bold : .medium, design: .monospaced))
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 3)
                                            .foregroundStyle(vm.contrastMode == mode ? Color.primary : Color.secondary)
                                            .background(vm.contrastMode == mode ? SwissPalette.selection(colorScheme) : Color.clear)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(SwissPalette.sunken(colorScheme))
                            
                            Rectangle().fill(SwissPalette.hairline(colorScheme)).frame(height: 1)
                            
                            ZStack {
                                if vm.contrastMode == .grid {
                                    TransparencyCheckerboard(tileSize: 10)
                                } else {
                                    stageBg
                                }
                                
                                VStack(spacing: 10) {
                                    HStack(spacing: 22) {
                                        ForEach(heroCursors(in: cape), id: \.id) { cur in
                                            let bestRep = heroBitmapRep(for: cur)
                                            SpritePreviewView(
                                                imageRep: bestRep,
                                                frameCount: cur.frameCount,
                                                frameDuration: cur.frameDuration,
                                                hotSpot: cur.hotSpot,
                                                cursorSize: cur.size,
                                                showHotSpot: false,
                                                showBorder: false,
                                                overrideBackground: .clear
                                            )
                                            .frame(width: 58, height: 58)
                                        }
                                    }
                                    
                                    if let cur = primaryCursor {
                                        Text("\(cur.displayName.uppercased()) · HOTSPOT (\(Int(cur.hotSpotX)), \(Int(cur.hotSpotY))) · \(Int(cur.pointsWide))×\(Int(cur.pointsHigh)) PT")
                                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                                            .foregroundStyle(stageFg)
                                            .lineLimit(1)
                                    }
                                }
                                .padding(.vertical, 16)
                                .padding(.horizontal, 12)
                            }
                            .frame(height: 138)
                        }
                        .overlay(Rectangle().strokeBorder(SwissPalette.hairline(colorScheme), lineWidth: 1))
                        
                        // Role Selector Strip (Click to preview any key cursor type)
                        HStack(spacing: 0) {
                            ForEach(Array(showcaseRoles.enumerated()), id: \.element.ident) { idx, role in
                                let roleCursor = cape.cursors[role.ident]
                                let isRoleSel = vm.inspectedRoleIdentifier == role.ident
                                Button {
                                    vm.inspectedRoleIdentifier = role.ident
                                } label: {
                                    VStack(spacing: 4) {
                                        Group {
                                            if let c = roleCursor {
                                                CursorThumbnailView(cursor: c)
                                                    .frame(width: 22, height: 22)
                                            } else {
                                                Image(systemName: "minus")
                                                    .font(.system(size: 10, design: .monospaced))
                                                    .foregroundStyle(.secondary.opacity(0.4))
                                                    .frame(width: 22, height: 22)
                                            }
                                        }
                                        Text(role.label)
                                            .font(.system(size: 9.5, weight: isRoleSel ? .bold : .medium, design: .monospaced))
                                            .foregroundStyle(isRoleSel ? Color.primary : Color.secondary)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .background(isRoleSel ? SwissPalette.selection(colorScheme) : Color.clear)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                
                                if idx < showcaseRoles.count - 1 {
                                    Rectangle().fill(SwissPalette.hairline(colorScheme)).frame(width: 1)
                                }
                            }
                        }
                        .background(SwissPalette.elevated(colorScheme))
                        .overlay(Rectangle().strokeBorder(SwissPalette.hairline(colorScheme), lineWidth: 1))
                        
                        // Embedded Live Cursor Testbed (real NSCursor hover cells!)
                        SwissFrame {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("LIVE CURSOR TESTBED (HOVER TO TEST)")
                                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                
                                HStack(spacing: 8) {
                                    ZStack {
                                        LiveSystemCursorRect(cursor: .pointingHand)
                                        Text("Pointer Link")
                                            .font(.system(size: 11, weight: .medium))
                                            .allowsHitTesting(false)
                                    }
                                    .frame(maxWidth: .infinity, minHeight: 34)
                                    .background(SwissPalette.sunken(colorScheme))
                                    .overlay(Rectangle().strokeBorder(SwissPalette.hairline(colorScheme), lineWidth: 1))
                                    
                                    ZStack {
                                        LiveSystemCursorRect(cursor: .iBeam)
                                        Text("IBeam Input")
                                            .font(.system(size: 11, design: .monospaced))
                                            .allowsHitTesting(false)
                                    }
                                    .frame(maxWidth: .infinity, minHeight: 34)
                                    .background(SwissPalette.sunken(colorScheme))
                                    .overlay(Rectangle().strokeBorder(SwissPalette.hairline(colorScheme), lineWidth: 1))
                                }
                            }
                            .padding(10)
                        }
                    }
                    .padding(14)
                }
                
                Rectangle().fill(SwissPalette.hairline(colorScheme)).frame(height: 1)
                
                // Bottom Pinned Specimen Action Strip
                HStack(spacing: 8) {
                    Button {
                        vm.editingPackage = cape
                    } label: {
                        Text("INSPECT GLYPHS")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SwissOutlineButtonStyle())
                    
                    Button {
                        applyCape(cape)
                    } label: {
                        Text(isApplied ? "● LIVE \(ordinal)" : "APPLY \(ordinal)")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SwissSolidButtonStyle(color: SwissPalette.emeraldButton))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(SwissPalette.elevated(colorScheme))
            }
        }
    }
    
    // MARK: - Empty State & Drop Overlay
    private var emptyCatalogueView: some View {
        SwissFrame {
            VStack(alignment: .leading, spacing: 14) {
                Text("00 / EMPTY CATALOGUE")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.secondary)
                
                Text("No Cursor Packs Installed")
                    .font(.title3.weight(.semibold))
                
                Text("Drop any cursor folder, .zip archive, .cur, .ani, .cape, or .MightyMouse package into this window to analyze and convert it.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: 380, alignment: .leading)
                
                HStack(spacing: 10) {
                    Button("IMPORT FOLDER") { openImportFolderPanel() }
                        .buttonStyle(SwissOutlineButtonStyle())
                    Button("IMPORT ZIP / FILE") { openImportPanel() }
                        .buttonStyle(SwissOutlineButtonStyle())
                    Button("NEW CAPE") { createAndEditCape() }
                        .buttonStyle(SwissSolidButtonStyle())
                }
                .padding(.top, 4)
            }
            .padding(28)
        }
        .padding(40)
    }
    
    private var dropOverlay: some View {
        Rectangle()
            .strokeBorder(SwissPalette.emerald, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
            .background(SwissPalette.emerald.opacity(0.08))
            .overlay(
                SwissFrame {
                    Text("DROP FOLDER, .ZIP, .CUR, .ANI OR .CAPE TO IMPORT")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 18)
                        .padding(.vertical, 12)
                }
            )
            .allowsHitTesting(false)
    }
    
    // MARK: - Helpers
    private var selectedCape: SafeCapePackage? {
        guard let id = vm.selectedCapeID else { return store.capes.first }
        return store.capes.first(where: { $0.identifier == id }) ?? store.capes.first
    }
    
    private var activeOrdinalString: String? {
        guard let activeId = store.appliedIdentifier,
              let idx = store.capes.firstIndex(where: { $0.identifier == activeId }) else {
            return nil
        }
        return String(format: "%02d", idx + 1)
    }
    
    private func selectedOrdinalString(for cape: SafeCapePackage) -> String {
        if let idx = store.capes.firstIndex(where: { $0.identifier == cape.identifier }) {
            return String(format: "%02d", idx + 1)
        }
        return "01"
    }
    
    private func availableScalesLabel(for cape: SafeCapePackage) -> String {
        var scales = Set<Int>()
        for c in cape.cursors.values {
            for k in c.scaledRepresentations.keys { scales.insert(k) }
        }
        if scales.isEmpty { return cape.hiDPI ? "1x / 2x" : "1x" }
        return scales.sorted().map { "\($0 / 100)x" }.joined(separator: " / ")
    }
    
    private func stagePrefersDark(for cape: SafeCapePackage) -> Bool {
        if let cur = resolveShowcaseCursor(in: cape, preferredIdent: vm.inspectedRoleIdentifier),
           let isLight = CursorLuminanceAnalyzer.isLightCursor(cur) {
            return isLight
        }
        return CursorLuminanceAnalyzer.prefersDarkStage(for: cape)
    }
    
    private func resolveShowcaseCursor(in cape: SafeCapePackage, preferredIdent: String) -> SafeCursorItem? {
        if let direct = cape.cursors[preferredIdent] { return direct }
        if preferredIdent == "com.apple.cursor.13" {
            return cape.cursors["com.apple.cursor.13"] ?? cape.cursors["com.apple.cursor.11"]
        }
        return nil
    }
    
    private func heroCursors(in cape: SafeCapePackage) -> [SafeCursorItem] {
        var list: [SafeCursorItem] = []
        var seen = Set<String>()
        let desired = [
            vm.inspectedRoleIdentifier,
            "com.apple.coregraphics.Arrow",
            "com.apple.cursor.13",
            "com.apple.coregraphics.Wait"
        ]
        for ident in desired {
            if let cur = resolveShowcaseCursor(in: cape, preferredIdent: ident), !seen.contains(cur.identifier) {
                list.append(cur)
                seen.insert(cur.identifier)
            }
            if list.count == 3 { break }
        }
        if list.count < 3 {
            for cur in cape.cursors.values where !seen.contains(cur.identifier) {
                list.append(cur)
                seen.insert(cur.identifier)
                if list.count == 3 { break }
            }
        }
        return list
    }
    
    private func heroBitmapRep(for cursor: SafeCursorItem) -> NSBitmapImageRep? {
        guard let data = CursorLuminanceAnalyzer.bestPreviewData(for: cursor) else { return nil }
        return NSBitmapImageRep(data: data)
    }
    
    private func ensureSelection() {
        if let sel = vm.selectedCapeID, store.capes.contains(where: { $0.identifier == sel }) {
            return
        }
        vm.selectedCapeID = store.appliedIdentifier ?? store.capes.first?.identifier
    }
    
    private func handleDoubleClick(_ cape: SafeCapePackage) {
        if MCPreferences.doubleClickAction == 0 {
            applyCape(cape)
        } else {
            vm.editingPackage = cape
        }
    }
    
    private func applyCape(_ cape: SafeCapePackage) {
        do {
            try store.applyCape(cape)
        } catch {
            vm.alertMessage = error.localizedDescription
        }
    }
    
    private func createAndEditCape() {
        do {
            let pkg = try store.createNewCape()
            vm.selectedCapeID = pkg.identifier
            vm.editingPackage = pkg
        } catch {
            vm.alertMessage = error.localizedDescription
        }
    }
    
    private func duplicateCape(_ cape: SafeCapePackage) {
        do {
            try store.duplicateCape(cape)
        } catch {
            vm.alertMessage = error.localizedDescription
        }
    }
    
    private func deleteCape(_ cape: SafeCapePackage) {
        do {
            try store.deleteCape(cape)
        } catch {
            vm.alertMessage = error.localizedDescription
        }
    }
    
    private func exportCape(_ cape: SafeCapePackage) {
        guard let capeURL = cape.fileURL else { return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.prompt = "Export PNGs"
        panel.message = "Choose destination folder for exported cursor PNGs"
        if panel.runModal() == .OK, let dest = panel.url {
            do {
                try CapeManager.shared.export(capePath: capeURL.path, outputDir: dest.path)
            } catch {
                vm.alertMessage = error.localizedDescription
            }
        }
    }
    
    private func openImportFolderPanel() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Analyze & Import"
        panel.message = "Choose a folder containing downloaded cursors (.cur, .ani, .inf, .png, or .cape)"
        if panel.runModal() == .OK, let url = panel.url {
            do {
                _ = try store.importDirectory(at: url)
            } catch {
                vm.alertMessage = error.localizedDescription
            }
        }
    }
    
    private func openImportPanel() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowedContentTypes = [
            .folder,
            .zip,
            UTType(filenameExtension: "cape") ?? .propertyList,
            UTType(filenameExtension: "mightymouse") ?? .propertyList,
            UTType(filenameExtension: "cur") ?? .data,
            UTType(filenameExtension: "ani") ?? .data
        ]
        panel.prompt = "Import"
        panel.message = "Choose a folder, .zip archive, .cur, .ani, .cape, or .MightyMouse file"
        if panel.runModal() == .OK, let url = panel.url {
            do {
                try store.importAnyFile(at: url)
            } catch {
                vm.alertMessage = error.localizedDescription
            }
        }
    }
    
    private func handleFileDrop(providers: [NSItemProvider]) -> Bool {
        var accepted = false
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            accepted = true
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                guard let fileURL = url else { return }
                DispatchQueue.main.async {
                    do {
                        try store.importAnyFile(at: fileURL)
                    } catch {
                        vm.alertMessage = error.localizedDescription
                    }
                }
            }
        }
        return accepted
    }
}

public struct SwissCapeIndexRow: View {
    @Environment(\.colorScheme) private var colorScheme
    public let indexLabel: String
    public let cape: SafeCapePackage
    public let isApplied: Bool
    public let isSelected: Bool
    public let onSelect: () -> Void
    public let onApply: () -> Void
    
    private var arrowCursor: SafeCursorItem? {
        cape.cursors["com.apple.coregraphics.Arrow"] ?? cape.cursors.values.first
    }
    
    private var sizeReadout: String {
        if let sample = arrowCursor {
            return "\(Int(sample.pointsWide))×\(Int(sample.pointsHigh)) PT"
        }
        return cape.hiDPI ? "HIDPI" : "1X"
    }
    
    public var body: some View {
        let darkBox = CursorLuminanceAnalyzer.prefersDarkStage(for: cape)
        
        HStack(spacing: 12) {
            // Index Ordinal
            Text(indexLabel)
                .font(.system(size: 12, weight: isApplied ? .bold : .regular, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(isApplied ? SwissPalette.emerald : .secondary)
                .frame(width: 24, alignment: .leading)
            
            // Title + Tabular Technical Specs
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(cape.name)
                        .font(.system(size: 13.5, weight: .medium))
                        .lineLimit(1)
                    if cape.hiDPI {
                        Text("HD")
                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .foregroundStyle(.secondary)
                            .overlay(Rectangle().strokeBorder(SwissPalette.hairline(colorScheme), lineWidth: 1))
                    }
                }
                
                Text("\(cape.cursors.count) GLYPHS · \(sizeReadout) · v\(String(format: "%.1f", cape.version))")
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            
            Spacer(minLength: 8)
            
            // Contrast-Calibrated Micro Silhouette Square
            ZStack {
                (darkBox ? Color(red: 0.11, green: 0.11, blue: 0.125) : Color.white)
                if let arrow = arrowCursor {
                    CursorThumbnailView(cursor: arrow)
                        .frame(width: 22, height: 22)
                } else {
                    Image(systemName: "cursorarrow")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 34, height: 34)
            .overlay(Rectangle().strokeBorder(SwissPalette.hairline(colorScheme), lineWidth: 1))
            
            // Apply / Live Action Button
            Button(action: {
                onSelect()
                onApply()
            }) {
                Text(isApplied ? "● LIVE" : "APPLY")
                    .frame(minWidth: 54)
            }
            .buttonStyle(SwissOutlineButtonStyle(isHighlighted: isApplied))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .background(isSelected ? SwissPalette.selection(colorScheme) : Color.clear)
    }
}
