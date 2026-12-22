#!/bin/sh
# Install the KWin script and move Meta+1..9 to the instant-switch actions.
set -eu
cd "$(dirname "$0")"
ID=instantdesktopswitch

find_qdbus() {
    for cmd in qdbus6 qdbus-qt6 qdbus; do
        if command -v "$cmd" >/dev/null 2>&1; then
            printf '%s\n' "$cmd"
            return 0
        fi
    done
    return 1
}

for cmd in python3 gdbus kpackagetool6 kwriteconfig6; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
        echo "Error: required command '$cmd' not found." >&2
        exit 1
    fi
done
QDBUS=$(find_qdbus) || {
    echo "Error: required command 'qdbus6' (or 'qdbus-qt6'/'qdbus') not found." >&2
    exit 1
}

# Unload any running instance first so upgrades execute the new code.
if [ "$("$QDBUS" org.kde.KWin /Scripting isScriptLoaded "$ID" 2>/dev/null || true)" = "true" ]; then
    "$QDBUS" org.kde.KWin /Scripting unloadScript "$ID" >/dev/null
fi

if kpackagetool6 --type KWin/Script --show "$ID" >/dev/null 2>&1; then
    kpackagetool6 --type KWin/Script --upgrade package
else
    kpackagetool6 --type KWin/Script --install package
fi

kwriteconfig6 --file kwinrc --group Plugins --key "${ID}Enabled" true
"$QDBUS" org.kde.KWin /KWin reconfigure >/dev/null

if [ "$("$QDBUS" org.kde.KWin /Scripting isScriptLoaded "$ID" 2>/dev/null || true)" != "true" ]; then
    SCRIPT_PATH=$(LC_ALL=C kpackagetool6 --type KWin/Script --show "$ID" | sed -n 's/^[[:space:]]*Path[[:space:]]*:[[:space:]]*//p')
    if [ -n "$SCRIPT_PATH" ] && [ -f "${SCRIPT_PATH%/}/contents/code/main.js" ]; then
        "$QDBUS" org.kde.KWin /Scripting loadScript "${SCRIPT_PATH%/}/contents/code/main.js" "$ID" >/dev/null
    fi
    "$QDBUS" org.kde.KWin /Scripting start >/dev/null
fi

python3 ./shortcuts.py install
