# Instant Desktop Switch for KWin

Switch virtual desktops with **Meta+1…9 instantly**, with no slide animation.
Touchpad swipes and Meta+Alt+scroll keep the normal slide.

![Demo: keyboard is instant, mouse and touchpad slide](demo/demo.gif)

## Screenshots

| KWin Scripts (System Settings) | Live status & `Meta+1…9` bindings |
| --- | --- |
| ![Instant Desktop Switch enabled in System Settings KWin Scripts](screenshots/kwin-scripts.png) | ![Live kpackagetool6, Slide effect, and KGlobalAccel bindings in Konsole](screenshots/terminal-status.png) |

## Why

The Slide effect is nice when you drag between desktops with a touchpad,
because the motion follows your fingers. When you jump straight to a desktop
from the keyboard, the animation just gets in the way. KWin applies Slide to
both, so this script turns it off for the keyboard shortcuts only.

## How it works

A small KWin script adds "Instant Switch to Desktop N" shortcuts. When one is
pressed it unloads the Slide effect, switches desktop, then loads Slide
again. Nothing else changes.

## Requirements

KDE Plasma 6 with the Slide effect enabled (the default).

## Install

```sh
git clone https://github.com/rahmanhanan7/kwin-instant-desktop-switch
cd kwin-instant-desktop-switch
./install.sh
```

This replaces any existing Meta+1…9 bindings (such as "Activate Task Manager
Entry 1…9" or KWin's built-in "Switch to Desktop 1…9") with the instant
version. Other shortcuts on those actions, such as Ctrl+F1, stay as they are.
The installer prints what it replaced and remembers the previous bindings so
uninstall can restore them.

To change the keys later, go to **System Settings → Keyboard → Shortcuts →
KWin** and search for "Instant".

## Uninstall

```sh
./uninstall.sh
```

This gives Meta+1…9 back to the actions that previously held them and removes
the script.

## Recording the demo

`demo/record.sh` records the GIF above. It presses the shortcuts and scrolls
by itself, then asks you to swipe on the touchpad. It needs `ydotool`,
`ffmpeg`, `bc`, `fontconfig` (`fc-match`), `notify-send`, and the GPU Screen
Recorder flatpak. Everything on screen is recorded, so close anything private
first.

## License

GPL-3.0-or-later
