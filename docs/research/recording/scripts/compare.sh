#!/bin/zsh
# Usage: compare.sh <points wide> <points high> <scale> <bits per second>
# GIFs at quality 90, 20 fps, 6 s: from the drawn frames, and from H.264 and HEVC recordings of them.
w=$1; h=$2; scale=$3; rate=$4; pw=$((w * scale)); ph=$((h * scale)); tag=$pw-$rate; B=../build/bin
$B/gif none $w $h $scale 20 6 --raw $tag.bgra > /dev/null
ref=(-f rawvideo -pix_fmt bgra -s ${pw}x${ph} -r 20 -i $tag.bgra)
score() { # label file
  ffmpeg -hide_banner -nostats -r 20 -i $2 $ref -filter_complex "[0]format=gbrp,setpts=N/20/TB[a];[1]format=gbrp,setpts=N/20/TB,split[b][c];[a]split[d][e];[d][b]psnr;[e][c]ssim" -f null - 2>&1 | /usr/bin/grep -o "average:[0-9.]*\|All:[0-9.]*" | tr '\n' ' '
  echo "$1 $(stat -f %z $2) bytes"
}
$B/gif g-$tag.gif $w $h $scale 20 6 > /dev/null; score "GIF from frames" g-$tag.gif
for codec in h264 hevc; do
  $B/gif none $w $h $scale 20 6 --movie v-$tag-$codec.mp4 $codec $rate
  score "$codec movie" v-$tag-$codec.mp4
  $B/gif g-$tag-$codec.gif $w $h $scale 20 6 --from v-$tag-$codec.mp4 > /dev/null; score "GIF from $codec" g-$tag-$codec.gif
done
rm $tag.bgra
