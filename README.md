<p align="center">
  <img src="assets/hero.png" alt="Using a DualShock 4 as a trackpad" width="400">
</p>

<h1 align="center">DS4Trackpad</h1>

<p align="center">Use your DualShock 4 as a trackpad on macOS.</p>

<p align="center">
  <img src="assets/screenshot1.png" alt="Settings preview" width="720">
</p>

## Features

- Cursor movement, tap to click and dragging
- Two-finger scrolling, pinch to zoom and optional gestures
- Adjustable sensitivity and reverse orientation
- USB and Bluetooth support with controller selection
- Optional gesture-based LED and menu bar colors
- Runs in the menu bar, with no Dock icon

## Getting started

Requires macOS 13 or later and Xcode.

```sh
git clone https://github.com/scrntprcrz/DS4Trackpad.git
cd DS4Trackpad
open DS4Trackpad.xcodeproj
```

Run the app in Xcode, connect your DualShock 4 and grant Accessibility permission in System Settings. Enable Input Monitoring if needed. Select your controller from Settings and click Start.

## Controls

| Gesture | Action |
| --- | --- |
| One finger | Move cursor |
| Tap | Left click |
| OPTIONS | Right click |
| Press and move | Drag |
| Two fingers | Scroll (optional) |
| Pinch | Zoom |

Native magnification and rotation are experimental and depend on the active app. Scroll and additional gestures can be enabled in Settings.
