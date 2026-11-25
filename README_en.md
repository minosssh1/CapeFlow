# 🖱️ MousecapeSafe for macOS

> **Memory-safe cursor manager for macOS with zero-effort Windows ZIP/folder conversion and Swiss Specimen UI.**  
> *Hardened Swift rewrite, automatic `.cur`/`.ani`/`.inf` decoder, macOS 26/27 (`ArrowS`/`IBeamS`) fix, and reliable persistence across reboots.*

<p align="center">
  <img src="https://img.shields.io/badge/macOS-13.0%2B%20%7C%2027.0%2B-blue?style=for-the-badge&logo=apple" alt="macOS" />
  <img src="https://img.shields.io/badge/Architecture-Apple%20Silicon%20%26%20Intel-orange?style=for-the-badge" alt="Architecture" />
  <img src="https://img.shields.io/badge/Memory%20Safe-Swift%206.4-F05138?style=for-the-badge&logo=swift" alt="Swift" />
  <img src="https://img.shields.io/badge/CPU%20Usage-0.0%25%20Idle-brightgreen?style=for-the-badge" alt="CPU Usage" />
  <img src="https://img.shields.io/badge/Vibecoded%20with-Antigravity-8A2BE2?style=for-the-badge&logo=google" alt="Vibecoded with Antigravity" />
  <img src="https://img.shields.io/badge/License-BSD%20Non--Commercial-green?style=for-the-badge" alt="License" />
</p>

---

<p align="center">
  <a href="README.md"><b>🇷🇺 Русский</b></a> &nbsp;&nbsp;&nbsp;&nbsp; | &nbsp;&nbsp;&nbsp;&nbsp; <b>🇺🇸 English</b>
</p>

---

<p align="center">
  <img src="assets/demo_apply_persist_en.gif" width="720" alt="MousecapeSafe Apply Theme and Window Persistence" />
</p>

<p align="center">
  <img src="assets/demo_zip_import_en.gif" width="720" alt="MousecapeSafe ZIP and Folder Auto-Converter" />
</p>

<p align="center">
  <details>
    <summary><b>📸 Screenshots: Library, Sprite Editor & Preferences (Click to expand)</b></summary>
    <br/>
    <p align="center">
      <img src="assets/screenshots/library_main.png" width="430" alt="MousecapeSafe Swiss Specimen Library" />
      &nbsp;&nbsp;&nbsp;&nbsp;
      <img src="assets/screenshots/editor_detail.png" width="440" alt="MousecapeSafe Sprite and HotSpot Editor" />
    </p>
    <br/>
    <p align="center">
      <img src="assets/screenshots/preferences.png" width="380" alt="MousecapeSafe Preferences and LaunchAgent" />
    </p>
  </details>
</p>

> 🔱 **Attribution & Vibecoding:**  
> **MousecapeSafe** is a hardened, modernized fork of **[Mousecape](https://github.com/alexzielenski/Mousecape)** by *Alex Zielenski*.  
> Created and maintained by **[@minosssh1](https://github.com/minosssh1)** through **vibecoding** in pair with AI assistant **Antigravity** (Google DeepMind).  
> This fork rewrites the core engine and UI in memory-safe **Swift** with Hardened Runtime bounds checks, adds automatic conversion for Windows `.zip` archives and cursor folders (`.cur`, `.ani`, `.inf`, `.png`), fixes macOS 26/27 window-switch cursor resets (`ArrowS`/`IBeamS`), restores cursor packs cleanly after reboot (`AnyHost` + LaunchAgent), and introduces a **Curated Swiss Specimen Grid** interface.

---

### 📌 Why MousecapeSafe?

Running unpatched legacy Mousecape on modern macOS introduces several frustrating bottlenecks:
1. **Legacy memory safety gaps:** Unbounded bitmap/file parsing and outdated Objective-C calls without Zip-Slip, symlink, or integer-overflow safeguards.
2. **Cursor resets when switching windows on macOS 26/27:** Modern macOS queries `ArrowS` and `IBeamS` aliases, causing custom cursors to disappear every time you focus another window.
3. **Lost themes after reboot & manual conversion:** Third-party cursor packs usually ship as Windows `.zip` folders (`.cur`, `.ani`, `.inf`) rather than ready-made `.cape` bundles, and preferences failed to persist cleanly across restarts.

**MousecapeSafe** solves all of these natively while preserving every editing and CLI feature — with **0.0% idle CPU usage**.

---

### 🚀 Key Features

| Feature | Description |
|---|---|
| 🛡️ **Memory-Safe Swift + Hardened Runtime** | Typed Swift architecture with file/dimension caps, Zip-Slip & symlink defense, plus security-patched legacy helpers. |
| 📦 **Any ZIP & Folder Auto-Converter** | Drop any `.zip`, downloaded folder, `.cur`, `.ani`, `.inf`, `.png`, or `.MightyMouse` file — auto-builds a macOS HiDPI `.cape` ready to apply immediately. |
| 🪟 **macOS 26/27 Window-Switch Fix** | Automatically aliases `com.apple.coregraphics.ArrowS` and `IBeamS` so cursors stay active across every app window. |
| 🔄 **True Reboot Persistence** | `Aqua` LaunchAgent with `AnyHost` preference sync plus reactive listeners for login, wake, screen unlock, and display changes. |
| 📐 **Curated Swiss Specimen Grid UI** | Asymmetric two-pane catalogue + auto-luminance contrast specimen (`AUTO \| LIGHT \| DARK \| GRID`) and a live `NSCursor` hover testbed. |
| 🎯 **HiDPI Sprite Editor (1x–10x)** | Full inspection & editing of animated sprite sheets (up to 24 frames), precision `HotSpot` crosshairs, and Left-Handed pointer mirroring. |
| 💻 **Hardened CLI (`mousecape-safe`)** | Full CLI support for applying, dumping system cursors, exporting PNGs, scaling, and batch directory conversion. |
| 🔋 **0.0% Idle CPU** | Event-driven CoreGraphics / NSWorkspace observers with zero background timer polling. |

---

### 📦 Installation

#### Option 1: Prebuilt DMG Installer
1. Download **`MousecapeSafe-Installer.dmg`** from the [Releases](https://github.com/minosssh1/MousecapeSafe/releases) page.
2. Open the DMG and drag **MousecapeSafe** into your **Applications** folder.
3. Launch **MousecapeSafe**, pick or drag & drop any cursor pack, and click **Apply**.
4. Ensure **Persistence Daemon (LaunchAgent)** is enabled in **Settings** (`⌘,`) for automatic restore after reboot.

#### Option 2: Build from Source
Only Apple Command Line Tools (`swiftc` and `clang`) are required — full Xcode is optional:
```bash
git clone https://github.com/minosssh1/MousecapeSafe.git
cd MousecapeSafe
./MousecapeSafe/build.sh
open ./MousecapeSafe.app
```

---

### 📄 License & Credits

- **Original Mousecape:** Copyright © 2013–2014 **[Alex Zielenski](https://github.com/alexzielenski)**.
- **MousecapeSafe fork, security hardening, converter & Swiss UI:** Copyright © 2026 **[minosssh1](https://github.com/minosssh1)**.
- **Development & Vibecoding:** Created in pair with **Antigravity** (Google DeepMind).
- Distributed under the original [LICENSE](LICENSE) terms (Modified 3-clause BSD for personal/non-commercial use).
