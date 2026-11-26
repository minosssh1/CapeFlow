//
//  CapeEditorView.swift
//  MousecapeSafe
//
//  Full-featured, secure Cape and Cursor Editor styled in the Curated Swiss
//  Specimen Grid aesthetic, preserving the top toolbar buttons completely untouched.
//

import SwiftUI
import AppKit
import UniformTypeIdentifiers

public enum EditorSelection: Hashable {
    case capeProperties
    case cursor(UUID)
}

public final class CapeEditorViewModel: ObservableObject {
    public let store: CapeLibraryStore
    @Published public var originalPackage: SafeCapePackage
    @Published public var draftPackage: SafeCapePackage
    @Published public var orderedCursors: [SafeCursorItem]
    @Published public var selection: EditorSelection = .capeProperties
    @Published public var alertMessage: String? = nil
    @Published public var isDirty: Bool = false
    
    public init(store: CapeLibraryStore, package: SafeCapePackage) {
        self.store = store
        self.originalPackage = package
        self.draftPackage = package
        self.orderedCursors = package.cursors.values.sorted {
            $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending
        }
    }
    
    public var selectedCursorIndex: Int? {
        if case .cursor(let id) = selection {
            return orderedCursors.firstIndex(where: { $0.id == id })
        }
        return nil
    }
    
    public func addNewCursor() {
        let newCursor = SafeCursorItem(identifier: UUID().uuidString)
        orderedCursors.append(newCursor)
        selection = .cursor(newCursor.id)
        isDirty = true
    }
    
    public func duplicateSelectedCursor() {
        guard let idx = selectedCursorIndex else { return }
        duplicateCursor(orderedCursors[idx])
    }
    
    public func duplicateCursor(_ cursor: SafeCursorItem) {
        let copy = SafeCursorItem(
            id: UUID(),
            identifier: UUID().uuidString,
            frameCount: cursor.frameCount,
            frameDuration: cursor.frameDuration,
            hotSpot: cursor.hotSpot,
            size: cursor.size,
            scaledRepresentations: cursor.scaledRepresentations
        )
        orderedCursors.append(copy)
        selection = .cursor(copy.id)
        isDirty = true
    }
    
    public func removeSelectedCursor() {
        guard let idx = selectedCursorIndex else { return }
        removeCursor(orderedCursors[idx])
    }
    
    public func removeCursor(_ cursor: SafeCursorItem) {
        orderedCursors.removeAll { $0.id == cursor.id }
        selection = .capeProperties
        isDirty = true
    }
    
    public func pickImage(forCursorAt idx: Int, slot: CursorScaleSlot, appendFrame: Bool) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.png, .tiff, .image]
        panel.allowsMultipleSelection = true
        panel.title = "Choose Cursor Image(s)"
        if panel.runModal() == .OK {
            var reps: [NSBitmapImageRep] = []
            for url in panel.urls {
                if let data = try? SecurityValidator.safeReadFile(at: url, maxSize: 25 * 1024 * 1024),
                   let rep = NSBitmapImageRep(data: data) {
                    reps.append(rep)
                }
            }
            if !reps.isEmpty {
                applyImages(reps, toCursorAt: idx, slot: slot, appendFrame: appendFrame)
            }
        }
    }
    
    public func applyImages(_ reps: [NSBitmapImageRep], toCursorAt idx: Int, slot: CursorScaleSlot, appendFrame: Bool) {
        guard idx < orderedCursors.count else { return }
        var frames = reps
        if appendFrame, let existing = orderedCursors[idx].representationImage(for: slot) {
            frames.insert(existing, at: 0)
        }
        guard let composed = CGSBridge.composeSpriteSheet(from: frames) else {
            alertMessage = "Images must have matching pixel widths and fit within safety limits (max 4096px wide)."
            return
        }
        orderedCursors[idx].setRepresentation(composed, for: slot)
        if appendFrame {
            let h = orderedCursors[idx].pointsHigh * slot.multiplier
            if h > 0 {
                let estimatedFrames = Int(round(Double(composed.pixelsHigh) / h))
                orderedCursors[idx].frameCount = max(1, min(24, estimatedFrames))
            }
        } else if reps.count > 1 {
            orderedCursors[idx].frameCount = min(24, reps.count)
        }
        isDirty = true
    }
    
    private func buildUpdatedPackage() -> SafeCapePackage? {
        var seen = Set<String>()
        var duplicates: [String] = []
        var cursorMap: [String: SafeCursorItem] = [:]
        for cursor in orderedCursors {
            if seen.contains(cursor.identifier) {
                duplicates.append(cursor.displayName)
            } else {
                seen.insert(cursor.identifier)
                cursorMap[cursor.identifier] = cursor
            }
        }
        if !duplicates.isEmpty {
            alertMessage = "Save failed: Multiple cursors with the type(s) \(duplicates.joined(separator: ", ")) exist."
            return nil
        }
        if draftPackage.identifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            alertMessage = "Identifier cannot be empty."
            return nil
        }
        
        var pkg = draftPackage
        pkg.cursors = cursorMap
        return pkg
    }
    
    public func saveChanges() {
        guard let updated = buildUpdatedPackage() else { return }
        do {
            let saved = try store.savePackage(updated, previousURL: originalPackage.fileURL)
            originalPackage = saved
            draftPackage = saved
            isDirty = false
        } catch {
            alertMessage = error.localizedDescription
        }
    }
    
    public func revertChanges() {
        draftPackage = originalPackage
        orderedCursors = originalPackage.cursors.values.sorted {
            $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending
        }
        selection = .capeProperties
        isDirty = false
    }
    
    public func saveAndApply() {
        if isDirty {
            saveChanges()
            if isDirty { return }
        }
        do {
            try store.applyCape(originalPackage)
        } catch {
            alertMessage = error.localizedDescription
        }
    }
}

public struct CapeEditorView: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject public var vm: CapeEditorViewModel
    public var onClose: (() -> Void)? = nil
    
    public init(store: CapeLibraryStore, package: SafeCapePackage, onClose: (() -> Void)? = nil) {
        self.vm = CapeEditorViewModel(store: store, package: package)
        self.onClose = onClose
    }
    
    public var body: some View {
        ZStack {
            SwissGridBackdrop()
            
            VStack(spacing: 0) {
                // Sheet Top Action Bar (ensures Done / Revert / Save / Apply are always accessible in .sheet)
                HStack(spacing: 12) {
                    Text("\(vm.draftPackage.name)\(vm.isDirty ? " — Edited" : "")")
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                    
                    Spacer()
                    
                    HStack(spacing: 8) {
                        if let onClose = onClose {
                            Button("Done") { onClose() }
                                .buttonStyle(SwissOutlineButtonStyle())
                                .keyboardShortcut(.escape, modifiers: [])
                        }
                        
                        Button("Revert") {
                            vm.revertChanges()
                        }
                        .buttonStyle(SwissOutlineButtonStyle())
                        .disabled(!vm.isDirty)
                        
                        Button("Save") {
                            vm.saveChanges()
                        }
                        .buttonStyle(SwissOutlineButtonStyle())
                        .keyboardShortcut("s", modifiers: .command)
                        .disabled(!vm.isDirty)
                        
                        Button("Apply") {
                            vm.saveAndApply()
                        }
                        .buttonStyle(SwissSolidButtonStyle())
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(SwissPalette.elevated(colorScheme))
                
                Rectangle()
                    .fill(SwissPalette.hairline(colorScheme))
                    .frame(height: 1)
                
                HStack(spacing: 0) {
                    // MARK: Left Column — Flat Architectural Cursor Sidebar
                    editorSidebar
                        .frame(width: 265)
                    
                    Rectangle()
                        .fill(SwissPalette.hairline(colorScheme))
                        .frame(width: 1)
                    
                    // MARK: Right Column — Detail Inspector
                    Group {
                        switch vm.selection {
                        case .capeProperties:
                            capePropertiesEditor
                        case .cursor(let id):
                            if let idx = vm.orderedCursors.firstIndex(where: { $0.id == id }) {
                                cursorDetailEditor(index: idx)
                            } else {
                                capePropertiesEditor
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .frame(minWidth: 840, idealWidth: 880, minHeight: 500, idealHeight: 540)
        .alert("CapeFlow", isPresented: Binding(
            get: { vm.alertMessage != nil },
            set: { if !$0 { vm.alertMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(vm.alertMessage ?? "")
        }
    }
    
    // MARK: - Sidebar
    private var editorSidebar: some View {
        VStack(spacing: 0) {
            // Section 00: Cape Metadata
            Button {
                vm.selection = .capeProperties
            } label: {
                HStack(spacing: 10) {
                    Text("00")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(vm.selection == .capeProperties ? SwissPalette.emerald : .secondary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(vm.draftPackage.name.isEmpty ? "Unnamed Pack" : vm.draftPackage.name)
                            .font(.system(size: 13, weight: .semibold))
                            .lineLimit(1)
                        Text("CAPE METADATA · \(vm.draftPackage.author.uppercased())")
                            .font(.system(size: 9.5, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(vm.selection == .capeProperties ? SwissPalette.selection(colorScheme) : Color.clear)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            
            Rectangle().fill(SwissPalette.hairline(colorScheme)).frame(height: 1)
            
            // Cursor List Header
            HStack {
                Text("CURSORS (\(vm.orderedCursors.count))")
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(vm.isDirty ? "MODIFIED" : "SAVED")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(vm.isDirty ? SwissPalette.vermilion : .secondary)
            }
            .padding(.horizontal, 14)
            .frame(height: 30)
            .background(SwissPalette.sunken(colorScheme))
            
            Rectangle().fill(SwissPalette.hairline(colorScheme)).frame(height: 1)
            
            // Cursor Rows
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(vm.orderedCursors.enumerated()), id: \.element.id) { idx, cursor in
                        let isSel = vm.selection == .cursor(cursor.id)
                        let darkThumb = CursorLuminanceAnalyzer.isLightCursor(cursor) ?? false
                        
                        Button {
                            vm.selection = .cursor(cursor.id)
                        } label: {
                            HStack(spacing: 10) {
                                Text(String(format: "%02d", idx + 1))
                                    .font(.system(size: 10, design: .monospaced))
                                    .monospacedDigit()
                                    .foregroundStyle(isSel ? SwissPalette.emerald : .secondary)
                                    .frame(width: 18, alignment: .leading)
                                
                                ZStack {
                                    (darkThumb ? Color(red: 0.11, green: 0.11, blue: 0.125) : Color.white)
                                    CursorThumbnailView(cursor: cursor)
                                        .frame(width: 20, height: 20)
                                }
                                .frame(width: 28, height: 28)
                                .overlay(Rectangle().strokeBorder(SwissPalette.hairline(colorScheme), lineWidth: 1))
                                
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(cursor.displayName)
                                        .font(.system(size: 12, weight: isSel ? .semibold : .medium))
                                        .lineLimit(1)
                                    Text(cursor.identifier)
                                        .font(.system(size: 9.5, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(isSel ? SwissPalette.selection(colorScheme) : Color.clear)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button("Duplicate Cursor") { vm.duplicateCursor(cursor) }
                            Divider()
                            Button("Delete Cursor", role: .destructive) { vm.removeCursor(cursor) }
                        }
                        
                        Rectangle().fill(SwissPalette.hairline(colorScheme)).frame(height: 1)
                    }
                }
            }
            
            Rectangle().fill(SwissPalette.hairline(colorScheme)).frame(height: 1)
            
            // Sidebar Footer Actions
            HStack(spacing: 6) {
                Button("+ ADD") { vm.addNewCursor() }
                    .buttonStyle(SwissOutlineButtonStyle())
                Button("DUPLICATE") { vm.duplicateSelectedCursor() }
                    .buttonStyle(SwissOutlineButtonStyle())
                    .disabled(vm.selectedCursorIndex == nil)
                Spacer()
                Button("DEL") { vm.removeSelectedCursor() }
                    .buttonStyle(SwissOutlineButtonStyle())
                    .disabled(vm.selectedCursorIndex == nil)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(SwissPalette.sunken(colorScheme))
        }
        .background(SwissPalette.elevated(colorScheme))
    }
    
    // MARK: - Cape Metadata Form
    private var capePropertiesEditor: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                SwissFrame {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack {
                            Text("00 / CAPE METADATA")
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("\(vm.orderedCursors.count) CURSORS")
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(SwissPalette.sunken(colorScheme))
                        
                        Rectangle().fill(SwissPalette.hairline(colorScheme)).frame(height: 1)
                        
                        VStack(spacing: 12) {
                            metadataRow(label: "CAPE NAME") {
                                TextField("Cape Name", text: Binding(
                                    get: { vm.draftPackage.name },
                                    set: { vm.draftPackage.name = $0; vm.isDirty = true }
                                ))
                                .textFieldStyle(.squareBorder)
                            }
                            metadataRow(label: "AUTHOR") {
                                TextField("Author", text: Binding(
                                    get: { vm.draftPackage.author },
                                    set: { vm.draftPackage.author = $0; vm.isDirty = true }
                                ))
                                .textFieldStyle(.squareBorder)
                            }
                            metadataRow(label: "IDENTIFIER") {
                                TextField("Identifier", text: Binding(
                                    get: { vm.draftPackage.identifier },
                                    set: { vm.draftPackage.identifier = $0; vm.isDirty = true }
                                ))
                                .font(.system(.body, design: .monospaced))
                                .textFieldStyle(.squareBorder)
                            }
                            metadataRow(label: "VERSION") {
                                TextField("Version", value: Binding(
                                    get: { vm.draftPackage.version },
                                    set: { vm.draftPackage.version = $0; vm.isDirty = true }
                                ), format: .number)
                                .font(.system(.body, design: .monospaced))
                                .textFieldStyle(.squareBorder)
                                .frame(width: 120)
                            }
                            metadataRow(label: "RESOLUTION") {
                                Toggle("HiDPI Cape (Retina 2x / 5x)", isOn: Binding(
                                    get: { vm.draftPackage.hiDPI },
                                    set: { vm.draftPackage.hiDPI = $0; vm.isDirty = true }
                                ))
                            }
                        }
                        .padding(16)
                    }
                }
                
                SwissFrame {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("01 / STORAGE LOCATION")
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(SwissPalette.sunken(colorScheme))
                        
                        Rectangle().fill(SwissPalette.hairline(colorScheme)).frame(height: 1)
                        
                        HStack(spacing: 12) {
                            Text(vm.draftPackage.fileURL?.path ?? "Unsaved")
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Spacer()
                            if let url = vm.draftPackage.fileURL {
                                Button("REVEAL IN FINDER") {
                                    NSWorkspace.shared.activateFileViewerSelecting([url])
                                }
                                .buttonStyle(SwissOutlineButtonStyle())
                            }
                        }
                        .padding(16)
                    }
                }
            }
            .padding(18)
        }
    }
    
    private func metadataRow<Field: View>(label: String, @ViewBuilder field: () -> Field) -> some View {
        HStack(alignment: .center, spacing: 14) {
            Text(label)
                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(.secondary)
                .frame(width: 100, alignment: .trailing)
            field()
            Spacer(minLength: 0)
        }
    }
    
    // MARK: - Cursor Detail Form
    @ViewBuilder
    private func cursorDetailEditor(index idx: Int) -> some View {
        let cursor = vm.orderedCursors[idx]
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // Properties Card
                SwissFrame {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack {
                            Text("01 / CURSOR PROPERTIES")
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(cursor.displayName.uppercased())
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundStyle(SwissPalette.emerald)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(SwissPalette.sunken(colorScheme))
                        
                        Rectangle().fill(SwissPalette.hairline(colorScheme)).frame(height: 1)
                        
                        VStack(spacing: 10) {
                            HStack(spacing: 16) {
                                fieldPair(label: "TYPE") {
                                    Picker("", selection: Binding(
                                        get: { CursorCatalog.name(for: vm.orderedCursors[idx].identifier) },
                                        set: { newName in
                                            vm.orderedCursors[idx].identifier = CursorCatalog.identifier(for: newName)
                                            vm.isDirty = true
                                        }
                                    )) {
                                        ForEach(CursorCatalog.sortedDisplayNames, id: \.self) { name in
                                            Text(name).tag(name)
                                        }
                                        if CursorCatalog.cursorMap[vm.orderedCursors[idx].identifier] == nil {
                                            Text("Unknown (\(vm.orderedCursors[idx].identifier))").tag("Unknown")
                                        }
                                    }
                                    .labelsHidden()
                                }
                                
                                fieldPair(label: "IDENTIFIER") {
                                    TextField("Identifier", text: Binding(
                                        get: { vm.orderedCursors[idx].identifier },
                                        set: { vm.orderedCursors[idx].identifier = $0; vm.isDirty = true }
                                    ))
                                    .font(.system(size: 12, design: .monospaced))
                                    .textFieldStyle(.squareBorder)
                                }
                            }
                            
                            HStack(spacing: 16) {
                                fieldPair(label: "POINTS W") {
                                    TextField("", value: Binding(
                                        get: { vm.orderedCursors[idx].pointsWide },
                                        set: { vm.orderedCursors[idx].pointsWide = max(1, min(1024, $0)); vm.isDirty = true }
                                    ), format: .number)
                                    .font(.system(size: 12, design: .monospaced))
                                    .textFieldStyle(.squareBorder)
                                }
                                
                                fieldPair(label: "POINTS H") {
                                    TextField("", value: Binding(
                                        get: { vm.orderedCursors[idx].pointsHigh },
                                        set: { vm.orderedCursors[idx].pointsHigh = max(1, min(1024, $0)); vm.isDirty = true }
                                    ), format: .number)
                                    .font(.system(size: 12, design: .monospaced))
                                    .textFieldStyle(.squareBorder)
                                }
                            }
                            
                            HStack(spacing: 16) {
                                fieldPair(label: "HOTSPOT X") {
                                    TextField("", value: Binding(
                                        get: { vm.orderedCursors[idx].hotSpotX },
                                        set: { vm.orderedCursors[idx].hotSpotX = $0; vm.isDirty = true }
                                    ), format: .number)
                                    .font(.system(size: 12, design: .monospaced))
                                    .textFieldStyle(.squareBorder)
                                }
                                
                                fieldPair(label: "HOTSPOT Y") {
                                    TextField("", value: Binding(
                                        get: { vm.orderedCursors[idx].hotSpotY },
                                        set: { vm.orderedCursors[idx].hotSpotY = $0; vm.isDirty = true }
                                    ), format: .number)
                                    .font(.system(size: 12, design: .monospaced))
                                    .textFieldStyle(.squareBorder)
                                }
                            }
                            
                            HStack(spacing: 16) {
                                fieldPair(label: "FRAMES") {
                                    Stepper(
                                        "\(vm.orderedCursors[idx].frameCount)",
                                        value: Binding(
                                            get: { vm.orderedCursors[idx].frameCount },
                                            set: { vm.orderedCursors[idx].frameCount = $0; vm.isDirty = true }
                                        ),
                                        in: 1...24
                                    )
                                    .font(.system(size: 12, design: .monospaced))
                                }
                                
                                fieldPair(label: "DURATION") {
                                    TextField("", value: Binding(
                                        get: { vm.orderedCursors[idx].frameDuration },
                                        set: { vm.orderedCursors[idx].frameDuration = max(0.01, $0); vm.isDirty = true }
                                    ), format: .number)
                                    .font(.system(size: 12, design: .monospaced))
                                    .textFieldStyle(.squareBorder)
                                }
                            }
                        }
                        .padding(16)
                    }
                }
                
                // Scale Representations Matrix
                SwissFrame {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack {
                            Text("02 / SCALE REPRESENTATIONS")
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("DRAG PNG/TIFF · HOLD ⌥ TO APPEND FRAME")
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(SwissPalette.sunken(colorScheme))
                        
                        Rectangle().fill(SwissPalette.hairline(colorScheme)).frame(height: 1)
                        
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                            ForEach(CursorScaleSlot.allCases) { slot in
                                let rep = cursor.representationImage(for: slot)
                                SwissFrame(background: SwissPalette.sunken(colorScheme)) {
                                    VStack(spacing: 0) {
                                        HStack(spacing: 5) {
                                            Text(slot.label)
                                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                                .lineLimit(1)
                                            if let rep = rep {
                                                Text("\(rep.pixelsWide)×\(rep.pixelsHigh)")
                                                    .font(.system(size: 10, design: .monospaced))
                                                    .foregroundStyle(.secondary)
                                                    .lineLimit(1)
                                            } else {
                                                Text("EMPTY")
                                                    .font(.system(size: 9.5, design: .monospaced))
                                                    .foregroundStyle(.secondary.opacity(0.6))
                                                    .lineLimit(1)
                                            }
                                            Spacer(minLength: 4)
                                            Button("SET") {
                                                vm.pickImage(forCursorAt: idx, slot: slot, appendFrame: false)
                                            }
                                            .buttonStyle(SwissOutlineButtonStyle(compact: true))
                                            
                                            Button("+FRM") {
                                                vm.pickImage(forCursorAt: idx, slot: slot, appendFrame: true)
                                            }
                                            .buttonStyle(SwissOutlineButtonStyle(compact: true))
                                            
                                            if rep != nil {
                                                Button("CLR") {
                                                    vm.orderedCursors[idx].setRepresentation(nil, for: slot)
                                                    vm.isDirty = true
                                                }
                                                .buttonStyle(SwissOutlineButtonStyle(compact: true))
                                            }
                                        }
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 8)
                                        
                                        Rectangle().fill(SwissPalette.hairline(colorScheme)).frame(height: 1)
                                        
                                        SpritePreviewView(
                                            imageRep: rep,
                                            frameCount: cursor.frameCount,
                                            frameDuration: cursor.frameDuration,
                                            hotSpot: cursor.hotSpot,
                                            cursorSize: cursor.size,
                                            showHotSpot: true,
                                            showBorder: false
                                        ) { droppedReps, isOptionHeld in
                                            vm.applyImages(droppedReps, toCursorAt: idx, slot: slot, appendFrame: isOptionHeld)
                                        }
                                        .frame(height: 122)
                                    }
                                }
                            }
                        }
                        .padding(14)
                    }
                }
            }
            .padding(18)
        }
    }
    
    private func fieldPair<Content: View>(label: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 10) {
            Text(label)
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(.secondary)
                .frame(width: 72, alignment: .trailing)
            content()
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity)
    }
}

public struct CursorThumbnailView: View {
    public let cursor: SafeCursorItem
    
    public var body: some View {
        if let bestData = CursorLuminanceAnalyzer.bestPreviewData(for: cursor),
           let rep = NSBitmapImageRep(data: bestData),
           let cg = rep.cgImage {
            let totalH = cg.height
            let frameH = max(1, totalH / max(1, cursor.frameCount))
            if let cropped = cg.cropping(to: CGRect(x: 0, y: 0, width: cg.width, height: frameH)) {
                let interp: Image.Interpolation = cg.width < 36 ? .none : .high
                Image(nsImage: NSImage(cgImage: cropped, size: NSSize(width: cg.width, height: frameH)))
                    .resizable()
                    .interpolation(interp)
                    .aspectRatio(contentMode: .fit)
            } else {
                Image(systemName: "cursorarrow")
            }
        } else {
            Image(systemName: "cursorarrow")
                .foregroundStyle(.secondary)
        }
    }
}
