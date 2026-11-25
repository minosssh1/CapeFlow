//
//  main.swift
//  mousecape-safe (CLI & Background Helper Daemon)
//
//  Memory-safe, hardened drop-in replacement for mousecloak and mousecloakHelper.
//

import Foundation

let version = "2.1.0-Safe"

func printHelp() {
    print("""
    \u{001B}[1;37mmousecape-safe v\(version)\u{001B}[0m
    Fully hardened, memory-safe cursor manager for macOS.

    \u{001B}[1mAPPLYING CAPES\u{001B}[0m
      -a, --apply <file.cape>    Apply a cape
      -r, --reset                Reset to the default macOS cursors
          --lefty                Apply in left-handed (horizontally mirrored) mode

    \u{001B}[1mCREATING & CONVERTING CAPES\u{001B}[0m
      -c, --create <folder>      Create a cape from a directory of cursor subfolders
      -d, --dump <file.cape>     Dump currently applied cursors to a file
      -x, --convert <file>       Convert a .MightyMouse file to a .cape file
      -z, --import-zip <file>    Convert any cursor .zip archive (.cur/.ani/.cape/.png) to macOS .cape
      -f, --import-folder <dir>  Analyze any cursor folder and convert all cursors to macOS .cape
          --apply-now            Immediately apply imported ZIP/folder cape to system
      -o, --output <path>        Specify output file/directory (for create, convert, export, import-zip)
          --non-interactive      Use folder/file defaults without prompting stdin

    \u{001B}[1mMISCELLANEOUS\u{001B}[0m
      -e, --export <file.cape>   Export a cape to a directory of PNG images
      -s, --scale [<multiplier>] Scale the cursor (0.5...16.0) or get current scale
          --listen               Keep running to apply current cape on user/display change
          --status               Show current applied cape, scale, and connection status
          --suppressCopyright    Suppress header and footer banners
      -?, -h, --help             Display this help and exit
    """)
}

func runCLI() {
    let args = CommandLine.arguments
    if args.count == 1 {
        printHelp()
        exit(EXIT_SUCCESS)
    }
    
    var idx = 1
    var applyPath: String?
    var createPath: String?
    var convertPath: String?
    var importZipPath: String?
    var exportPath: String?
    var dumpPath: String?
    var outputPath: String?
    var scaleArg: String?
    var shouldReset = false
    var shouldScale = false
    var shouldListen = false
    var shouldStatus = false
    var suppressCopyright = false
    var nonInteractive = false
    var applyNow = false
    var leftyOverride: Bool? = nil
    
    while idx < args.count {
        let arg = args[idx]
        switch arg {
        case "-?", "-h", "--help":
            printHelp()
            exit(EXIT_SUCCESS)
        case "--suppressCopyright":
            suppressCopyright = true
        case "--non-interactive":
            nonInteractive = true
        case "--apply-now":
            applyNow = true
        case "--lefty":
            leftyOverride = true
        case "-r", "--reset":
            shouldReset = true
        case "--listen":
            shouldListen = true
        case "--status":
            shouldStatus = true
        case "-a", "--apply":
            idx += 1
            guard idx < args.count else {
                print("\u{001B}[1;31mMissing value for \(arg)\u{001B}[0m")
                exit(EXIT_FAILURE)
            }
            applyPath = args[idx]
        case "-c", "--create":
            idx += 1
            guard idx < args.count else {
                print("\u{001B}[1;31mMissing value for \(arg)\u{001B}[0m")
                exit(EXIT_FAILURE)
            }
            createPath = args[idx]
        case "-x", "--convert":
            idx += 1
            guard idx < args.count else {
                print("\u{001B}[1;31mMissing value for \(arg)\u{001B}[0m")
                exit(EXIT_FAILURE)
            }
            convertPath = args[idx]
        case "-z", "--import-zip", "-f", "--import-folder":
            idx += 1
            guard idx < args.count else {
                print("\u{001B}[1;31mMissing value for \(arg)\u{001B}[0m")
                exit(EXIT_FAILURE)
            }
            importZipPath = args[idx]
        case "-d", "--dump":
            idx += 1
            guard idx < args.count else {
                print("\u{001B}[1;31mMissing value for \(arg)\u{001B}[0m")
                exit(EXIT_FAILURE)
            }
            dumpPath = args[idx]
        case "-e", "--export":
            idx += 1
            guard idx < args.count else {
                print("\u{001B}[1;31mMissing value for \(arg)\u{001B}[0m")
                exit(EXIT_FAILURE)
            }
            exportPath = args[idx]
        case "-o", "--output":
            idx += 1
            guard idx < args.count else {
                print("\u{001B}[1;31mMissing value for \(arg)\u{001B}[0m")
                exit(EXIT_FAILURE)
            }
            outputPath = args[idx]
        case "-s", "--scale":
            shouldScale = true
            if idx + 1 < args.count && !args[idx + 1].hasPrefix("-") {
                idx += 1
                scaleArg = args[idx]
            }
        default:
            print("\u{001B}[1;31mUnknown option \(arg), try --help!\u{001B}[0m")
            exit(EXIT_FAILURE)
        }
        idx += 1
    }
    
    if !suppressCopyright {
        print("\u{001B}[1;37mmousecape-safe v\(version)\u{001B}[0m")
    }
    
    let commandsCount = [
        shouldReset,
        applyPath != nil,
        createPath != nil,
        convertPath != nil,
        importZipPath != nil,
        dumpPath != nil,
        exportPath != nil,
        shouldScale,
        shouldListen,
        shouldStatus
    ].filter { $0 }.count
    
    if commandsCount > 1 {
        print("\u{001B}[1;31mOne command at a time!\u{001B}[0m")
        exit(EXIT_FAILURE)
    }
    
    let manager = CapeManager.shared
    do {
        if shouldReset {
            try manager.reset()
        } else if let path = applyPath {
            try manager.apply(capePath: path, leftHanded: leftyOverride)
            if !MCPreferences.defaults().bool(forKey: CapeLibraryStore.autoHelperDisabledKey) {
                try? CapeLibraryStore.installHelper()
            }
        } else if let zipPath = importZipPath {
            let inputURL = URL(fileURLWithPath: zipPath).standardizedFileURL
            var isDir: ObjCBool = false
            let packages: [SafeCapePackage]
            if FileManager.default.fileExists(atPath: inputURL.path, isDirectory: &isDir), isDir.boolValue {
                packages = try ZipImporter.importPackages(fromDirectory: inputURL)
            } else {
                packages = try ZipImporter.importPackages(fromZip: inputURL)
            }
            let store = CapeLibraryStore()
            var firstSaved: SafeCapePackage? = nil
            for var pkg in packages {
                if let customOut = outputPath, packages.count == 1 {
                    let outURL = URL(fileURLWithPath: customOut).standardizedFileURL
                    try pkg.save(to: outURL)
                    pkg.fileURL = outURL
                    firstSaved = pkg
                } else {
                    let saved = try store.savePackage(pkg)
                    if firstSaved == nil { firstSaved = saved }
                }
                print("✅ Converted & saved '\(pkg.name)' (\(pkg.cursors.count) cursors)")
            }
            if applyNow, let first = firstSaved {
                try manager.apply(package: first, leftHanded: leftyOverride)
                if !MCPreferences.defaults().bool(forKey: CapeLibraryStore.autoHelperDisabledKey) {
                    try? CapeLibraryStore.installHelper()
                }
            }
        } else if let dir = createPath {
            let out = outputPath ?? URL(fileURLWithPath: dir).deletingPathExtension().appendingPathExtension("cape").path
            try manager.createFromDirectory(inputDir: dir, outputPath: out, interactive: !nonInteractive)
        } else if let mmPath = convertPath {
            let out = outputPath ?? URL(fileURLWithPath: mmPath).deletingPathExtension().appendingPathExtension("cape").path
            try manager.convertMightyMouse(inputPath: mmPath, outputPath: out, interactive: !nonInteractive)
        } else if let expFile = exportPath {
            guard let outDir = outputPath else {
                print("\u{001B}[1;31mYou must specify an output directory with -o!\u{001B}[0m")
                exit(EXIT_FAILURE)
            }
            try manager.export(capePath: expFile, outputDir: outDir)
        } else if let dPath = dumpPath {
            try manager.dump(outputPath: dPath) { cur, tot in
                print("Dumped \(cur) of \(tot)")
                return true
            }
        } else if shouldScale {
            if let sStr = scaleArg {
                guard let val = Float(sStr) else {
                    print("\u{001B}[1;31mInvalid scale number: \(sStr)\u{001B}[0m")
                    exit(EXIT_FAILURE)
                }
                try manager.setScale(val)
            } else {
                print(String(format: "%.6f", manager.getScale()))
            }
        } else if shouldListen {
            manager.runListener()
        } else if shouldStatus {
            let scale = manager.getScale()
            let applied = MCPreferences.appliedCursorIdentifier ?? "None (macOS Defaults)"
            print("""
            \u{001B}[1;32mSystem Cursor Status:\u{001B}[0m
              Active Cape: \(applied)
              Cursor Scale: \(scale)x
              Left-Handed Mode: \(MCPreferences.isLeftHanded ? "Enabled" : "Disabled")
              WindowServer Connection: \(CGSBridge.mainConnection)
            """)
        }
    } catch {
        print("\u{001B}[1;31mError: \(error.localizedDescription)\u{001B}[0m")
        exit(EXIT_FAILURE)
    }
    
    if !suppressCopyright {
        print("\u{001B}[1;37mMousecapeSafe — Memory-Safe Hardened Build\u{001B}[0m")
    }
}

runCLI()
