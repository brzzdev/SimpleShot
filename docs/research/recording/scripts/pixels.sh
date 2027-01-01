#!/bin/zsh
# Usage: pixels.sh <width> <file>...   RGB of flat areas and of a text area, 3 s in
w=$1; shift
for f in $@; do ffmpeg -v error -ss 3 -i $f -frames:v 1 -f rawvideo -pix_fmt rgb24 - | python3 -I -c '
import sys
w=int(sys.argv[1]); d=sys.stdin.buffer.read(); h=len(d)//3//w; s=w/800
px=lambda x,y: tuple(d[(int(y*s)*w+int(x*s))*3:][:3])
print(sys.argv[2], "backdrop",px(5,5),px(790,490),"sidebar",px(100,400),"selection",px(180,160),"white",px(770-20,80),"red button",px(60,52))' $w $f; done
