//
//  MousecapeSafeApp.swift
//  MousecapeSafe
//
//  Main macOS GUI Application preserving all features of Mousecape.app in memory-safe Swift.
//

import SwiftUI
import AppKit
import UniformTypeIdentifiers

public class SafeAppDelegate: NSObject, NSApplicationDelegate {
    weak var store: CapeLibraryStore?
    
    public func applicationDidFinishLaunching(_ notification: Notification) {
        if let store = store,
           let activeId = store.appliedIdentifier,
           let activeCape = store.capes.first(where: { $0.identifier == activeId }) {
            try? store.applyCape(activeCape)
        }
    }
    
    public func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return true
    }
    
    public func application(_ sender: NSApplication, openFile filename: String) -> Bool {
        let url = URL(fileURLWithPath: filename)
        let ext = url.pathExtension.lowercased()
        let supported = ["cape", "mightymouse", "zip", "cur", "ani"]
        var isDir: ObjCBool = false
        let existsAsDir = FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) && isDir.boolValue
        guard let store = store, (existsAsDir || supported.contains(ext)) else { return false }
        do {
            try store.importAnyFile(at: url)
            return true
        } catch {
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = "Import Failed"
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
        return false
    }
}

@main
public struct MousecapeSafeApp: App {
    @NSApplicationDelegateAdaptor(SafeAppDelegate.self) var appDelegate
    @ObservedObject private var store = CapeLibraryStore()
    
    public init() {}
    
    public var body: some Scene {
        WindowGroup("MousecapeSafe") {
            LibraryView(store: store)
                .onAppear {
                    appDelegate.store = store
                }
                .onOpenURL { url in
                    do {
                        try store.importAnyFile(at: url)
                    } catch {
                        let alert = NSAlert()
                        alert.alertStyle = .warning
                        alert.messageText = "Import Failed"
                        alert.informativeText = error.localizedDescription
                        alert.runModal()
                    }
                }
        }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Cape") {
                    _ = try? store.createNewCape()
                }
                .keyboardShortcut("n", modifiers: .command)
                
                Button("Import Cursor Folder...") {
                    importFolderDialog()
                }
                .keyboardShortcut("o", modifiers: [.command, .shift])
                
                Button("Import ZIP Archive...") {
                    importZipDialog()
                }
                .keyboardShortcut("i", modifiers: .command)
                
                Button("Import Cape...") {
                    importCapeDialog()
                }
                .keyboardShortcut("o", modifiers: .command)
                
                Button("Convert MightyMouse...") {
                    convertMightyMouseDialog()
                }
                .keyboardShortcut("m", modifiers: [.command, .shift])
            }
            
            CommandMenu("Capes") {
                Button("Restore Default Cursors") {
                    try? store.restoreDefaults()
                }
                .keyboardShortcut("r", modifiers: [.command, .shift])
                
                Button("Dump System Cursors") {
                    store.dumpSystemCursors()
                }
                
                Divider()
                
                Button(store.isHelperInstalled ? "Uninstall Background Helper" : "Install Background Helper") {
                    do {
                        try store.toggleHelper()
                        let alert = NSAlert()
                        alert.messageText = "Success"
                        alert.informativeText = store.isHelperInstalled
                            ? "Background Helper (LaunchAgent) was installed successfully."
                            : "Background Helper (LaunchAgent) was uninstalled successfully."
                        alert.runModal()
                    } catch {
                        let alert = NSAlert()
                        alert.alertStyle = .warning
                        alert.messageText = "Helper Error"
                        alert.informativeText = error.localizedDescription
                        alert.runModal()
                    }
                }
            }
        }
        
        Settings {
            PreferencesView(store: store)
        }
    }
    
    private func importFolderDialog() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.prompt = "Analyze & Import"
        panel.message = "Choose a folder containing downloaded cursors (.cur, .ani, .inf, .png, or .cape)"
        if panel.runModal() == .OK, let url = panel.url {
            do {
                _ = try store.importDirectory(at: url)
            } catch {
                showError(error)
            }
        }
    }
    
    private func importZipDialog() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.zip]
        panel.prompt = "Import & Convert"
        panel.message = "Choose a .zip archive containing cursors (.cur, .ani, .cape, .png)"
        if panel.runModal() == .OK, let url = panel.url {
            do {
                _ = try store.importZip(at: url)
            } catch {
                showError(error)
            }
        }
    }
    
    private func importCapeDialog() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "cape") ?? .propertyList]
        panel.prompt = "Import"
        panel.message = "Choose a Mousecape (.cape) file to import"
        if panel.runModal() == .OK, let url = panel.url {
            do {
                try store.importCape(at: url)
            } catch {
                showError(error)
            }
        }
    }
    
    private func convertMightyMouseDialog() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "MightyMouse") ?? .propertyList]
        panel.prompt = "Import"
        panel.message = "Choose a MightyMouse file to convert and import"
        if panel.runModal() == .OK, let url = panel.url {
            do {
                try store.importMightyMouse(at: url)
            } catch {
                showError(error)
            }
        }
    }
    
    private func showError(_ error: Error) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Error"
        alert.informativeText = error.localizedDescription
        alert.runModal()
    }
}
