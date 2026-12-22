#!/bin/sh
# Remove the KWin script and restore Meta+1..9 to their previous actions.
set -u
cd "$(dirname "$0")" || exit 1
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

status=0
python3 ./shortcuts.py uninstall || status=$?

kwriteconfig6 --file kwinrc --group Plugins --key "${ID}Enabled" false || status=$?
"$QDBUS" org.kde.KWin /Scripting unloadScript "$ID" >/dev/null 2>&1 || true
"$QDBUS" org.kde.KWin /KWin reconfigure >/dev/null || status=$?

if kpackagetool6 --type KWin/Script --show "$ID" >/dev/null 2>&1; then
    kpackagetool6 --type KWin/Script --remove "$ID" || status=$?
fi

if [ "$status" -eq 0 ]; then
    echo "Removed. Instant Desktop Switch has been uninstalled."
else
    echo "Uninstall finished with errors (see output above)." >&2
    exit 1
fi
