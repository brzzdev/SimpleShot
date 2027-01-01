#!/bin/zsh
# Usage: frozen.sh <x> <y> <width> <height> <movie>...   Reports spans over 0.4 s in which that part of the picture doesn't change.
area="$3:$4:$1:$2"; shift 4
for f in $@; do
  spans=$(ffmpeg -hide_banner -nostats -i $f -vf "crop=$area,freezedetect=n=0.002:d=0.4" -an -f null - 2>&1 | /usr/bin/grep -o "freeze_start: [0-9.]*\|freeze_duration: [0-9.]*" | tr '\n' ' ')
  echo "$f: ${spans:-never frozen}"
done
