#!/bin/bash
# Records demo/demo.gif: keyboard switches (instant) vs mouse/touchpad (animated).
# Needs: ydotool (with ydotoold running), ffmpeg, GPU Screen Recorder flatpak,
#        bc, fontconfig (fc-match), and libnotify (notify-send).
# Everything on screen is recorded, so close anything private first.
set -euo pipefail
cd "$(dirname "$0")"

for cmd in ydotool ffmpeg flatpak bc fc-match notify-send; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
        echo "Error: required command '$cmd' not found." >&2
        exit 1
    fi
done

OUT=demo.gif
RAW="$PWD/.raw.mp4"
FONT=$(fc-match -f '%{file}' 'Sans:bold:charset=2192' || true)   # needs the → glyph
MON=${MONITOR:-$(flatpak run --command=gpu-screen-recorder com.dec05eba.gpu_screen_recorder --list-monitors 2>/dev/null | head -1 | cut -d'|' -f1 || true)}

if [ -z "$FONT" ]; then
    echo "Error: could not find a bold Sans font with the '→' glyph." >&2
    exit 1
fi
if [ -z "$MON" ]; then
    echo "Error: could not detect a monitor to record (set MONITOR=...)." >&2
    exit 1
fi

REC=""
MODS_HELD=0

cleanup() {
    if [ "$MODS_HELD" -eq 1 ]; then
        ydotool key 56:0 125:0 >/dev/null 2>&1 || true
        MODS_HELD=0
    fi
    if [ -n "$REC" ] && kill -0 "$REC" 2>/dev/null; then
        kill -INT "$REC" 2>/dev/null || true
        wait "$REC" 2>/dev/null || true
    fi
}
trap cleanup EXIT INT TERM

key()  { ydotool key "$@" >/dev/null; }
meta() { key 125:1 $(( $1 + 1 )):1 $(( $1 + 1 )):0 125:0; }   # Meta+<n> (KEY_1=2)
now()  { echo "$(date +%s.%N) - $T0" | bc; }
ff_escape() {
    # Escape characters significant to ffmpeg's filtergraph and drawtext parsers.
    printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/:/\\:/g' -e "s/'/\\\\'\\\\''/g" -e 's/,/\\,/g' -e 's/;/\\;/g' -e 's/\[/\\[/g' -e 's/\]/\\]/g'
}

echo "Recording $MON in 3 s. Hands off the keyboard and mouse until told."
sleep 3
flatpak run --command=gpu-screen-recorder com.dec05eba.gpu_screen_recorder \
    -w "$MON" -f 60 -cursor yes -o "$RAW" >/dev/null 2>&1 &
REC=$!

for _ in $(seq 1 50); do
    [ -s "$RAW" ] && break
    if ! kill -0 "$REC" 2>/dev/null; then
        echo "Error: gpu-screen-recorder exited before writing output." >&2
        exit 1
    fi
    sleep 0.1
done
if [ ! -s "$RAW" ]; then
    echo "Error: timed out waiting for gpu-screen-recorder to start." >&2
    exit 1
fi

T0=$(date +%s.%N)
sleep 0.5

meta 1; sleep 1
# 1) Keyboard: Meta+1..4, instant
K0=$(now); for n in 2 3 4 1; do meta "$n"; sleep 1.2; done; K1=$(now)
sleep 0.5
# 2) Mouse: Meta+Alt+scroll, animated
M0=$(now); MODS_HELD=1; key 125:1 56:1
for d in -1 -1 -1 1 1 1; do ydotool mousemove --wheel -x 0 -y "$d" >/dev/null; sleep 1.2; done
key 56:0 125:0; MODS_HELD=0; M1=$(now)
sleep 0.5
# 3) Touchpad: done by hand, animated
notify-send -t 3000 "Swipe now" "4-finger swipe left/right a few times (8 s)"
P0=$(now); sleep 9; P1=$(now)

kill -INT "$REC" 2>/dev/null || true
wait "$REC" 2>/dev/null || true
REC=""

echo "Converting..."
FONT_ESC=$(ff_escape "$FONT")
cap() {
    printf "drawtext=fontfile='%s':text='%s':enable='between(t,%s,%s)':x=(w-tw)/2:y=h-th-60:fontsize=44:fontcolor=white:box=1:boxcolor=black@0.7:boxborderw=18" \
        "$FONT_ESC" "$1" "$2" "$3"
}
F="$(cap 'Keyboard  Meta+1..4  →  instant' "$K0" "$K1"),$(cap 'Mouse  Meta+Alt+scroll  →  animated' "$M0" "$M1"),$(cap 'Touchpad  4-finger swipe  →  animated' "$P0" "$P1")"
ffmpeg -loglevel error -y -i "$RAW" -vf \
    "$F,trim=start=0.5,setpts=PTS-STARTPTS,fps=15,scale=720:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=128:stats_mode=diff[p];[b][p]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle" \
    "$OUT"
rm -f "$RAW"
echo "Saved demo/$OUT ($(du -h "$OUT" | cut -f1))"
