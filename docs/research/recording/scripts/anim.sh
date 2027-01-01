#!/bin/zsh
# Usage: anim.sh <points wide> <points high> <scale> <fps> <seconds>
# The same drawn frames as GIF, animated WebP, HEVC, and AV1. Scores compare each with the drawn frames.
w=$1; h=$2; s=$3; fps=$4; sec=$5; pw=$((w*s)); ph=$((h*s)); t=$pw-$fps; n=$((fps*sec)); d=$((1000/fps))
mkdir -p png-$t out
./gif none $w $h $s $fps $sec --raw $t.bgra > /dev/null
ffmpeg -v error -y -f rawvideo -pix_fmt bgra -s ${pw}x${ph} -r $fps -i $t.bgra -pix_fmt rgb24 -compression_level 1 png-$t/%05d.png || exit 1
timed() { # label file command...
  local label=$1 file=$2; shift 2
  /usr/bin/time -l "$@" > log-$t.txt 2>&1 || { echo "$label FAILED"; tail -3 log-$t.txt; return; }
  local real=$(awk '/ real /{print $1}' log-$t.txt) cpu=$(awk '/ real /{print $3+$5}' log-$t.txt) mem=$(awk '/peak memory footprint/{printf "%d", $1/1e6}' log-$t.txt)
  echo "$label | $(awk -v b=$(stat -f %z $file) 'BEGIN{printf "%.2f MB", b/1e6}') | wall $real cpu $cpu | ${mem} MB peak | $(score $file)"
}
score() {
  local src=$1
  if [[ $src == *.webp ]]; then ./score $t.bgra $pw $ph $n $src; return; fi
  local input=(-r $fps -i $src)
  ffmpeg -hide_banner -nostats $input -f rawvideo -pix_fmt bgra -s ${pw}x${ph} -r $fps -i $t.bgra -filter_complex "[0]format=gbrp,setpts=N/$fps/TB[a];[1]format=gbrp,setpts=N/$fps/TB,split[b][c];[a]split[d][e];[d][b]psnr;[e][c]ssim" -f null - 2>&1 | /usr/bin/grep -o "average:[0-9.]*\|All:[0-9.]*" | tr '\n' ' '
}
echo "== ${pw}x${ph} $fps fps $sec s, load $(sysctl -n vm.loadavg)"
timed "GIF gifski 90" out/$t.gif ./gif out/$t.gif $w $h $s $fps $sec
f=(png-$t/*.png)
timed "WebP lossless m0" out/$t-ll.webp img2webp -loop 0 -lossless -q 20 -m 0 -d $d $f -o out/$t-ll.webp
timed "WebP lossy 90 m4" out/$t-lossy.webp img2webp -loop 0 -lossy -q 90 -m 4 -d $d $f -o out/$t-lossy.webp
timed "WebP mixed 90 m4" out/$t-mixed.webp img2webp -loop 0 -mixed -q 90 -m 4 -d $d $f -o out/$t-mixed.webp
timed "WebP mixed 80 m4" out/$t-mixed80.webp img2webp -loop 0 -mixed -q 80 -m 4 -d $d $f -o out/$t-mixed80.webp
timed "HEVC hardware default" out/$t-hevc.mp4 ./gif none $w $h $s $fps $sec --movie out/$t-hevc.mp4 hevc 0
raw=(-f rawvideo -pix_fmt bgra -s ${pw}x${ph} -r $fps -i $t.bgra)
timed "AV1 preset 6 crf 25" out/$t-av1.mp4 ffmpeg -v error -y $raw -pix_fmt yuv420p10le -c:v libsvtav1 -preset 6 -crf 25 out/$t-av1.mp4
timed "AV1 preset 10 crf 25" out/$t-av1p10.mp4 ffmpeg -v error -y $raw -pix_fmt yuv420p10le -c:v libsvtav1 -preset 10 -crf 25 out/$t-av1p10.mp4
rm -rf $t.bgra png-$t log-$t.txt
