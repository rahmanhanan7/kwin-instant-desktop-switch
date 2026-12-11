#!/bin/sh
# Install the KWin script and move Meta+1..9 to the instant-switch actions.
set -e
cd "$(dirname "$0")"
ID=instantdesktopswitch

if kpackagetool6 --type KWin/Script --show "$ID" >/dev/null 2>&1; then
    kpackagetool6 --type KWin/Script --upgrade package
else
    kpackagetool6 --type KWin/Script --install package
fi
kwriteconfig6 --file kwinrc --group Plugins --key "${ID}Enabled" true
qdbus6 org.kde.KWin /KWin reconfigure
sleep 1

G="gdbus call --session --dest org.kde.kglobalaccel --object-path /kglobalaccel --method org.kde.KGlobalAccel"
assigned=""; skipped=""
for n in 1 2 3 4 5 6 7 8 9; do
    meta=$((0x10000000 + 0x30 + n))   # Meta+<n> as a Qt key code

    # Leave Meta+<n> alone if another action (e.g. a task manager entry) uses it.
    other=$($G.globalShortcutsByKey "([$meta,0,0,0],)" "(0,)" \
        | grep -oE "\('[^']*', '[^']*', '[^']*'" | awk -F"'" '{print $6": "$4}' \
        | grep -vE "^kwin: (Instant )?Switch to Desktop $n( \(no animation\))?$" || true)
    if [ -n "$other" ]; then skipped="$skipped\n  Meta+$n (used by $other)"; continue; fi

    # Remove Meta+<n> from KWin's built-in action, keep its other keys.
    keep=$($G.shortcutKeys "['kwin','Switch to Desktop $n','','']" \
        | grep -oE '\[[0-9]+, [0-9]+, [0-9]+, [0-9]+\]' \
        | grep -v "^\[$meta," | grep -v '^\[0, 0, 0, 0\]' \
        | sed 's/.*/(&,)/' | paste -sd,)
    $G.setForeignShortcutKeys "['kwin','Switch to Desktop $n','KWin','Switch to Desktop $n']" \
        "[${keep:-([0,0,0,0],)}]" >/dev/null
    $G.setForeignShortcutKeys "['kwin','Instant Switch to Desktop $n','KWin','Instant Switch to Desktop $n (no animation)']" \
        "[([$meta,0,0,0],)]" >/dev/null
    assigned="$assigned Meta+$n"
done
echo "Installed. Instant switching on:$assigned"
[ -n "$skipped" ] && printf "Skipped (already in use, change in System Settings > Shortcuts if you want):$skipped\n"
exit 0
