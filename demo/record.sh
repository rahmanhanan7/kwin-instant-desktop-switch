#!/bin/bash
# Records demo/demo.gif: keyboard switches (instant) vs mouse/touchpad (animated).
# Needs: ydotool (with ydotoold running), ffmpeg, GPU Screen Recorder flatpak.
# Everything on screen is recorded, so close anything private first.
set -e
cd "$(dirname "$0")"
OUT=demo.gif; RAW="$PWD/.raw.mp4"; FONT=$(fc-match -f '%{file}' 'Sans:bold:charset=2192')   # needs the → glyph
MON=${MONITOR:-$(flatpak run --command=gpu-screen-recorder com.dec05eba.gpu_screen_recorder --list-monitors 2>/dev/null | head -1 | cut -d'|' -f1)}

key()   { ydotool key "$@" >/dev/null; }
meta()  { key 125:1 $(( $1 + 1 )):1 $(( $1 + 1 )):0 125:0; }   # Meta+<n> (KEY_1=2)
now()   { echo "$(date +%s.%N) - $T0" | bc; }

echo "Recording $MON in 3 s. Hands off the keyboard and mouse until told."
sleep 3
flatpak run --command=gpu-screen-recorder com.dec05eba.gpu_screen_recorder \
    -w "$MON" -f 60 -cursor yes -o "$RAW" >/dev/null 2>&1 &
REC=$!; T0=$(date +%s.%N); sleep 2

meta 1; sleep 1
# 1) Keyboard: Meta+1..4, instant
K0=$(now); for n in 2 3 4 1; do meta $n; sleep 1.2; done; K1=$(now)
sleep 0.5
# 2) Mouse: Meta+Alt+scroll, animated
M0=$(now); key 125:1 56:1
for d in -1 -1 -1 1 1 1; do ydotool mousemove --wheel -x 0 -y $d >/dev/null; sleep 1.2; done
key 56:0 125:0; M1=$(now)
sleep 0.5
# 3) Touchpad: done by hand, animated
notify-send -t 3000 "Swipe now" "4-finger swipe left/right a few times (8 s)"
P0=$(now); sleep 9; P1=$(now)

pkill -INT -f "gpu-screen-recorder .*-o $RAW" ; wait $REC 2>/dev/null || true
echo "Converting..."
cap() { echo "drawtext=fontfile=$FONT:text='$1':enable='between(t,$2,$3)':x=(w-tw)/2:y=h-th-60:fontsize=44:fontcolor=white:box=1:boxcolor=black@0.7:boxborderw=18"; }
F="$(cap 'Keyboard  Meta+1..4  →  instant' $K0 $K1),$(cap 'Mouse  Meta+Alt+scroll  →  animated' $M0 $M1),$(cap 'Touchpad  4-finger swipe  →  animated' $P0 $P1)"
ffmpeg -loglevel error -y -i "$RAW" -vf \
  "$F,trim=start=1.5,setpts=PTS-STARTPTS,fps=15,scale=720:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=128:stats_mode=diff[p];[b][p]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle" \
  "$OUT"
rm -f "$RAW"
echo "Saved demo/$OUT ($(du -h "$OUT" | cut -f1))"
