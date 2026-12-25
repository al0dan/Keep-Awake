<p align="center">
  <img src="assets/logo.svg" alt="Keep Awake logo" width="128" height="128" />
</p>

<h1 align="center">Keep Awake</h1>

<p align="center">
  <strong>A lightweight, native macOS menu bar app that keeps your Mac awake — with a black-screen privacy mode and near-zero RAM usage.</strong>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/platform-macOS%2013%2B-black?logo=apple&logoColor=white" alt="macOS 13+" />
  <img src="https://img.shields.io/badge/built%20with-Swift%20%26%20AppKit-F05138?logo=swift&logoColor=white" alt="Swift & AppKit" />
  <img src="https://img.shields.io/badge/macOS-only-blue" alt="macOS only" />
</p>

---

**Keep Awake** is a **macOS-only** menu bar utility written in pure Swift and AppKit — no Electron, no web views, and no background daemons. It sits quietly in your menu bar as an animated steaming coffee cup and lets you keep your Mac awake, turn your screens black until you press `⌘ + Esc`, or run on a timer.

## Features

- **Native Sleep Prevention** — Holds macOS `IOPMAssertion` power assertions so your Mac and displays stay awake while idle.
- **Black Screen Mode (`⌘ + Esc` to Wake)** — Covers every connected display (across all Spaces) with a pure black screen showing a subtle `"Press ⌘ + Esc to wake screens"` hint and hides the cursor. Your Mac and displays stay powered on, stray keys or mouse moves won't dismiss it, and `⌘ + Esc` brings your desktop right back. Memory buffers are freed immediately on exit.
- **Optional Mouse Nudge** — Gently nudges the cursor a few pixels and back every 30 seconds (pauses automatically if you move the mouse yourself). Toggle it off anytime to run with **zero permissions**.
- **Optional Animated Icon** — A steaming coffee cup that wobbles while active and hops on each nudge. Toggle **Animate Icon** off for a static steaming cup at **~0% CPU**.
- **Keep Awake For (Timer)** — Run indefinitely or set a **1, 2, or 4 hour** countdown. Remaining time shows in the menu, and Keep Awake pauses itself when time is up.
- **Start at Login** — Native macOS Login Item (`SMAppService`) toggleable right from the menu with zero extra background processes.
- **Persistent Preferences** — Your **Mouse Nudge** and **Animate Icon** toggles are remembered across restarts.

## Requirements

- **macOS 13.0 (Ventura) or later** (macOS only)
- Xcode or Xcode Command Line Tools (`xcode-select --install`)

## Build & Install

```bash
git clone https://github.com/al0dan/Keep-Awake.git
cd Keep-Awake

# Build into build/Keep Awake.app
./build.sh

# Build, install to ~/Applications/Keep Awake.app, and launch
./build.sh --install
```

## Menu Overview

| Menu Item | What It Does |
| --- | --- |
| **Status line** | Shows current state (on, paused, or screens off) plus any remaining timer |
| **Pause / Resume (`⌘P`)** | Temporarily pauses or resumes sleep prevention and mouse nudge |
| **Keep Awake For** | Choose **Indefinitely**, **1 Hour**, **2 Hours**, or **4 Hours** |
| **Turn Off Screens (`⌘ + Esc` to Wake)** | Activates Black Screen mode across all displays until `⌘ + Esc` is pressed |
| **Mouse Nudge** | Toggles the periodic cursor nudge on or off |
| **Animate Icon** | Toggles the menu bar coffee cup animation on or off |
| **Start at Login** | Launches Keep Awake automatically when you log in to macOS |
| **Made by al0dan** | Opens [@al0dan](https://github.com/al0dan) on GitHub |
| **Quit Keep Awake (`⌘Q`)** | Quits the app and releases all power assertions |

## Permissions

- **No permissions needed** for sleep prevention, Black Screen mode (`⌘ + Esc`), Duration Timer, or Start at Login.
- **Accessibility** is only required if **Mouse Nudge** is enabled, since macOS requires it to move the cursor. Grant it in **System Settings › Privacy & Security › Accessibility**. *(Because `./build.sh` ad-hoc signs the app, macOS may ask you to re-enable Accessibility after rebuilding.)*

---

<p align="center">
  Made by <a href="https://github.com/al0dan"><strong>al0dan</strong></a>
</p>
