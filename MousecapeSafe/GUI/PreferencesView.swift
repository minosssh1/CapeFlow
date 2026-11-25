//
//  PreferencesView.swift
//  MousecapeSafe
//
//  General Preferences pane styled in Curated Swiss Specimen Grid aesthetic.
//

import SwiftUI

public final class PreferencesViewModel: ObservableObject {
    @Published public var cursorScale: Double = Double(CGSBridge.getCursorScale())
    @Published public var isLeftHanded: Bool = MCPreferences.isLeftHanded
    @Published public var doubleAction: Int = MCPreferences.doubleClickAction
    @Published public var alertMessage: String? = nil
    
    public init() {}
    
    public func refresh() {
        cursorScale = Double(CGSBridge.getCursorScale())
        isLeftHanded = MCPreferences.isLeftHanded
        doubleAction = MCPreferences.doubleClickAction
    }
    
    public func applyScale(_ value: Double) {
        try? CapeManager.shared.setScale(Float(value))
    }
}

public struct PreferencesView: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject public var store: CapeLibraryStore
    @ObservedObject private var vm = PreferencesViewModel()
    
    public init(store: CapeLibraryStore) {
        self.store = store
    }
    
    public var body: some View {
        ZStack {
            SwissGridBackdrop()
            
            VStack(spacing: 14) {
                // 01 / Cursor Appearance
                SwissFrame {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack {
                            Text("01 / CURSOR APPEARANCE")
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(String(format: "%.2f×", vm.cursorScale))
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .monospacedDigit()
                                .foregroundStyle(SwissPalette.emerald)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(SwissPalette.sunken(colorScheme))
                        
                        Rectangle().fill(SwissPalette.hairline(colorScheme)).frame(height: 1)
                        
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 10) {
                                Slider(value: $vm.cursorScale, in: 0.5...16.0, step: 0.1) { _ in
                                    vm.applyScale(vm.cursorScale)
                                }
                                Button("RESET 1.0×") {
                                    vm.cursorScale = 1.0
                                    vm.applyScale(1.0)
                                }
                                .buttonStyle(SwissOutlineButtonStyle())
                            }
                            
                            Toggle("Left-Handed Mode (Mirror Pointer Cursors)", isOn: $vm.isLeftHanded)
                                .font(.system(size: 12.5))
                                .onChange(of: vm.isLeftHanded) { _, newValue in
                                    MCPreferences.isLeftHanded = newValue
                                    if let activeId = store.appliedIdentifier,
                                       let pkg = store.capes.first(where: { $0.identifier == activeId }) {
                                        try? store.applyCape(pkg)
                                    }
                                }
                        }
                        .padding(14)
                    }
                }
                
                // 02 / Library Behavior
                SwissFrame {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("02 / DOUBLE-CLICK ACTION")
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .background(SwissPalette.sunken(colorScheme))
                        
                        Rectangle().fill(SwissPalette.hairline(colorScheme)).frame(height: 1)
                        
                        Picker("", selection: $vm.doubleAction) {
                            Text("Apply Cursor Pack").tag(0)
                            Text("Inspect & Edit Glyphs").tag(1)
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .onChange(of: vm.doubleAction) { _, newValue in
                            MCPreferences.doubleClickAction = newValue
                        }
                        .padding(14)
                    }
                }
                
                // 03 / Background Helper
                SwissFrame {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack {
                            Text("03 / PERSISTENCE DAEMON (LAUNCHAGENT)")
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(store.isHelperInstalled ? "● ENABLED" : "DISABLED")
                                .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                .foregroundStyle(store.isHelperInstalled ? SwissPalette.emerald : .secondary)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(SwissPalette.sunken(colorScheme))
                        
                        Rectangle().fill(SwissPalette.hairline(colorScheme)).frame(height: 1)
                        
                        HStack(spacing: 12) {
                            Text("Restores your active cursor theme on reboot, login, wake, unlock, and display changes.")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button(store.isHelperInstalled ? "UNINSTALL" : "INSTALL") {
                                do {
                                    try store.toggleHelper()
                                } catch {
                                    vm.alertMessage = error.localizedDescription
                                }
                            }
                            .buttonStyle(SwissOutlineButtonStyle(isHighlighted: !store.isHelperInstalled))
                        }
                        .padding(14)
                    }
                }
            }
            .padding(18)
        }
        .frame(width: 520, height: 435)
        .onAppear {
            vm.refresh()
            store.refreshHelperStatus()
        }
        .alert("Helper Error", isPresented: Binding(
            get: { vm.alertMessage != nil },
            set: { if !$0 { vm.alertMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(vm.alertMessage ?? "")
        }
    }
}
