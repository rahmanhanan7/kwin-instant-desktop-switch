# Instant Desktop Switch for KWin

Switch virtual desktops with **Meta+1…9 instantly**, with no slide animation.
Touchpad swipes and Meta+Alt+scroll keep the normal slide.

![Demo: keyboard is instant, mouse and touchpad slide](demo/demo.gif)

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

This moves Meta+1…9 from KWin's built-in "Switch to Desktop N" to the
instant version. Your other shortcuts for those actions, such as Ctrl+F1, stay
as they are and keep the animation. If another action already uses one of the
keys (for example "Activate Task Manager Entry 8"), that key is skipped and
the installer tells you.

To change the keys later, go to **System Settings → Keyboard → Shortcuts →
KWin** and search for "Instant".

## Uninstall

```sh
./uninstall.sh
```

This gives Meta+1…9 back to KWin's normal desktop switching and removes the
script.

## Recording the demo

`demo/record.sh` records the GIF above. It presses the shortcuts and scrolls
by itself, then asks you to swipe on the touchpad. It needs `ydotool`,
`ffmpeg` and the GPU Screen Recorder flatpak. Everything on screen is recorded,
so close anything private first.

## License

GPL-3.0-or-later
