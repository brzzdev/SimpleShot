#!/bin/zsh
# 30 s of the scrolling window at 2x, for each codec and frame rate.
for codec in h264 hevc; do for fps in 30 60; do
  ./rec out/q5-$codec-$fps.mp4 "window:Sample A" $codec $fps sleep:30 counts stop | /usr/bin/grep "statuses\|didFinish"
  ./inspect out/q5-$codec-$fps.mp4 2 --png 10 out
done; done
