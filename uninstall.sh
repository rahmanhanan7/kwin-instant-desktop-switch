#!/bin/sh
# Remove the KWin script and give Meta+1..9 back to KWin's built-in actions.
ID=instantdesktopswitch
G="gdbus call --session --dest org.kde.kglobalaccel --object-path /kglobalaccel --method org.kde.KGlobalAccel"
for n in 1 2 3 4 5 6 7 8 9; do
    meta=$((0x10000000 + 0x30 + n))
    # Only give Meta+<n> back if this script had it.
    $G.shortcutKeys "['kwin','Instant Switch to Desktop $n','','']" | grep -q "\[$meta," || continue
    $G.setForeignShortcutKeys "['kwin','Instant Switch to Desktop $n','KWin','Instant Switch to Desktop $n (no animation)']" \
        "[([0,0,0,0],)]" >/dev/null 2>&1
    keys=$($G.shortcutKeys "['kwin','Switch to Desktop $n','','']" \
        | grep -oE '\[[0-9]+, [0-9]+, [0-9]+, [0-9]+\]' | grep -v '^\[0, 0, 0, 0\]' \
        | sed 's/.*/(&,)/' | paste -sd,)
    $G.setForeignShortcutKeys "['kwin','Switch to Desktop $n','KWin','Switch to Desktop $n']" \
        "[${keys:+$keys,}([$meta,0,0,0],)]" >/dev/null
done
kwriteconfig6 --file kwinrc --group Plugins --key "${ID}Enabled" false
qdbus6 org.kde.KWin /KWin reconfigure
kpackagetool6 --type KWin/Script --remove "$ID"
echo "Removed. Meta+1..9 are back on KWin's normal (animated) desktop switching."
