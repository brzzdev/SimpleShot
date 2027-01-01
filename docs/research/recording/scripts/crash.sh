#!/bin/zsh
# Usage: [EXT=mov] [WRITER=<fragment seconds>] crash.sh <tag> <codec> <seconds>...   Kills the recorder with SIGKILL after each length, then decodes what is left.
tag=$1; codec=$2; shift 2
for seconds in "$@"; do
  out=out/crash-$tag-$codec-$seconds.${EXT:-mp4}
  rm -f $out
  ./rec $out "window:Sample A" $codec 60 sleep:600 > $out.log 2>&1 &
  pid=$!
  until /usr/bin/grep -q "recording didStart\|writer started" $out.log; do sleep 0.05; done
  sleep $seconds
  kill -9 $pid
  mark=$(perl -MTime::HiRes=time -e 'printf "%d", int(time * 1000) % 4294967296')
  wait $pid 2>/dev/null
  sleep 1
  echo "killed after $seconds s"
  ./inspect $out 2 --end $mark
done
