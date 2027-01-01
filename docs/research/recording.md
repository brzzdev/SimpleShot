# How ScreenCaptureKit Recordings behave on macOS 27

Research for [Decide how Recording works](https://github.com/brzzdev/SimpleShot/issues/12), January 2027. It follows [What ScreenCaptureKit can do on macOS 27](https://github.com/brzzdev/SimpleShot/blob/research/screencapturekit/docs/research/screencapturekit.md) and [GIF encoders and their licences](https://github.com/brzzdev/SimpleShot/blob/research/gif-encoders/docs/research/gif-encoders.md). These are measurements, not recommendations.

## The answer

1. **Sharing pill.** A display filter that excludes every other window keeps the pill out. But in most runs the part of the Window under an excluded window froze in the video, and changing `sourceRect` to follow a moved Window ends an `SCRecordingOutput` file.
2. **Crashes.** Killing the recording app is safe: all 7 files played, and lost 0.06–0.30 s. The file is written by a system process, `replayd`. When that was killed, the whole file was unreadable.
3. **Display unplugged.** The file is finished and playable, and the stream stops with error -3815, both within about 0.25 s. A Window Recording carries on instead, as the Window moves to another display.
4. **Window gone.** A Window that is really closed ends the stream. One that is minimised, hidden, closed but kept by its app, or on another Space holds the last frame, then resumes. ScreenCaptureKit and the window list describe those four identically. Hiding can be told apart without extra permission, and minimising with Accessibility.
5. **Format.** HEVC used about 30% fewer bytes per frame than H.264. Small coloured text was legible in both at 2×. `SCRecordingOutput` has no quality or bit rate setting. Hardware H.264 stops at 4096 pixels on either side.
6. **GIF.** A minute at quality 90 ran from 17 MB (800×500, 15 fps) to about 480 MB (3456×2234, 30 fps). Memory stays flat over 60 s. Converting from H.264 or HEVC made GIFs 34–46% larger with visibly duller small coloured text at 1×.
7. **AV1 and animated WebP.** Macs have no AV1 hardware encoder. In software, AV1 kept up with 3456×2234 at 60 fps on an M4 Max, using 5–7 cores and over 3 GB. Animated WebP at quality 90 was about the size of a gifski GIF and much further from the original frames.

## How this was checked

- **[VM]**: a disposable macOS 27.3 (26C62) VM with 4 CPUs, 4 GB of memory, and System Integrity Protection off. It had a 1× display of 1024×768 points and virtual 2× displays. Windows and content were made up.
- **[Mac]**: an Apple M4 Max with 36 GB, macOS 27.3.1. It only encoded frames drawn by a program. No screen was recorded. Other work was running (load average 19–300), so trust processor time over elapsed time.
- **[SDK]**: the ScreenCaptureKit headers in the macOS 27.3 SDK.
- The test Window is 1000×700 points, so 2000×1400 pixels at 2×. It scrolls rows of 9 and 11 point coloured text, and has a strip of cells that encodes the time each frame was drawn. That is how lost seconds and frozen frames were measured.
- Every video was decoded in full with `AVAssetReader`.

**The VM couldn't draw at full speed.** It delivered 13–30 frames per second whatever was asked for, including on the 1× display. Frame rates, sizes per minute, and timings from it don't represent a real Mac.

## 1. A display filter without the sharing pill [VM]

The filter was `SCContentFilter(display:excludingWindows:)`, listing every window but the target, with `sourceRect` set to the target's frame.

| Question | Result |
| --- | --- |
| Does the pill appear? | No. The normal close, minimise, and zoom buttons are in the video |
| What shows where the Window isn't? | Black, including at the rounded corners |
| Does a window opened mid-recording show? | Yes, until it is excluded |
| Does `updateContentFilter` to exclude it end the file? | No. The window disappears and the same file continues |
| Does changing `sourceRect` end the file? | **Yes**, with the pixel size unchanged. `recordingOutputDidFinishRecording` arrived 3 ms after the update. The stream keeps running, without a file |

With our own `AVAssetWriter` fed from the same stream, two `sourceRect` changes stayed in one file, and the longest gap between frames was 0.15 s. Between the Window moving and the change, the video shows the Window off-centre.

I couldn't tell whether the wallpaper appears when it is left in the filter, because the VM's wallpaper was black.

**The covered part can freeze.** With another window in front of the target and excluded, the covered part stopped updating while the rest carried on:

| Case | Did the covered part freeze? |
| --- | --- |
| Display filter, window in front excluded | Yes in 8 of 9 runs, for up to the whole Recording |
| Same, with the same filter applied again mid-recording | It updated once, then froze again (2 of 2) |
| Display filter, other window behind the target | No (2 of 2) |
| Window filter, same window in front | No (2 of 2) |

The ninth run is the first one I made, and I didn't record which window was in front, so it may not be an exception. The freeze was in the stream, as it also happened with our own writer. Whether a real Mac does the same is untested. See [the picture](recording/images/frozen-part-under-excluded-window.png).

## 2. Crash safety [VM]

`SCRecordingOutput`, MP4, Window filter at 2×. The app was killed with SIGKILL.

| Codec | Killed after | Playable | Lost from the end |
| --- | --- | --- | --- |
| H.264 | 3 s | Yes | 0.16 s |
| H.264 | 5 s | Yes | 0.10 s |
| H.264 | 10 s | Yes | 0.11 s |
| H.264 | 20 s | Yes | 0.12 s |
| H.264 | 60 s | Yes | 0.30 s |
| HEVC | 4 s | Yes | 0.10 s |
| HEVC | 15 s | Yes | 0.06 s |

"Lost" is the time between the last frame drawn and the kill.

`replayd`, not our app, holds the file open, and it finishes the file when our app dies. The file can't be played until then:

- **Killing `replayd`** after 8 s left the file unreadable (`AVFoundationErrorDomain` -11829). We get `stream(_:didStopWithError:)` with -3805, then `recordingOutput(_:didFailWithError:)` with -5814 from ReplayKit.
- **A copy taken mid-recording** was unreadable too, as MP4 and as MOV. A power cut would probably leave the same thing, but I didn't test one.

**`AVAssetWriter` in our own process**, killed the same way:

| Container | `movieFragmentInterval` | Killed after | Result |
| --- | --- | --- | --- |
| MOV, H.264 | 1 s | 3 s | 0.1 s lost |
| MOV, H.264 | 1 s | 10 s | 1.1 s lost |
| MOV, HEVC | 1 s | 20 s | 1.2 s lost |
| MP4, H.264 | 1 s | 3, 10, 10 s | Only the first 1–2 s survive |
| MP4, H.264 | 2 s | 10 s | Only the first 2 s survive |
| MP4, H.264 | None | 5 s | Unreadable |

So with these settings fragments work in MOV, and not in MP4.

## 3. Display unplugged [VM]

A second virtual 2× display was removed about 3 s into a Recording. Times are from asking for its removal.

| Filter | What happens | File |
| --- | --- | --- |
| Display | `recordingOutputDidFinishRecording` at 0.10 s, `didStopWithError` -3815 at 0.24 s | Finished and playable, 3.0 s |
| Display, excluding other windows | The same two, both at 0.09 s | Finished and playable, 3.0 s |
| Window | No callback. macOS moves the Window to the remaining display and recording continues | Playable. Here the Window then filled only a quarter of the frame, on black, as the other display was 1× |

-3815 reads "Failed to find any displays or windows to capture". `recordingOutput(_:didFailWithError:)` was not called. Calling `stopCapture` afterwards fails with -3808.

## 4. A Window that goes away [VM]

Window filter, `SCRecordingOutput`:

| Event | Callback | Video | On return |
| --- | --- | --- | --- |
| Minimised | `streamDidBecomeInactive`, about 0.6 s later | Last frame held | Resumes, same file |
| App hidden | The same, within 0.06 s | Last frame held | Resumes, same file |
| Closed, but the app keeps it | The same, about 0.3 s later | Last frame held | Resumes, same file |
| Moved to another Space | The same | Last frame held | Resumes, same file |
| User goes to another Space | The same | Last frame held | Resumes, same file |
| **Closed and released** | The same, then **the file finishes and the stream stops with -3815**, about 0.3 s after closing | Ends there, playable | Can't |

"Last frame held" means no frames are written, so the previous one lasts until the next. `streamDidBecomeActive` fires on return. A stop while the Window is away still makes a playable file, with the absence included in its length.

**Telling them apart**

| State | Window ID in the all-windows list | `onScreen` | Other sign |
| --- | --- | --- | --- |
| Closed and released | **Absent** | | The stream stops |
| Hidden | Present | No | `NSRunningApplication.isHidden`, and `NSWorkspace.didHideApplicationNotification` |
| Minimised | Present | No | Accessibility only: `AXMinimized` is true |
| Closed but kept | Present | No | Accessibility only: missing from the app's window list |
| On another Space | Present | No | `NSWorkspace.activeSpaceDidChangeNotification` if the user changed Space. Nothing if the Window was moved |

Every field of `CGWindowListCopyWindowInfo` was the same for the last four. Accessibility needs its own permission. I didn't check what it reports for a Window on another Space.

**With the display filter from question 1**, the picture goes black when the Window is minimised or its Space is left. When the app was hidden, the last frame was held. Changing Space didn't fire `streamDidBecomeInactive`.

## 5. Video format

### Size [VM]

About 30 s each, scrolling throughout, 2000×1400 pixels, default settings:

| Codec | Asked for | Achieved | Size per minute | Per frame |
| --- | --- | --- | --- | --- |
| H.264 | 30 fps | 15.5 fps | 20.0 MB | 21.6 KB |
| H.264 | 60 fps | 16.4 fps | 21.7 MB | 22.0 KB |
| HEVC | 30 fps | 18.2 fps | 17.2 MB | 15.8 KB |
| HEVC | 60 fps | 26.1 fps | 22.2 MB | 14.2 KB |

A 60 s H.264 file made at 26.1 fps was 30.5 MB. If bytes per frame held at a true 60 fps, a minute would be roughly 70–80 MB in H.264 and 50–57 MB in HEVC. That is arithmetic, not a measurement.

Files were H.264 Main profile, 8-bit 4:2:0, tagged BT.709, with a key frame about every 3.5 s. Frame times vary, as frames are only written when something changes. An odd-sized Window was rounded up to even: 901×601 became 902×602.

### Legibility [VM]

In enlarged crops, 9 and 11 point text in black, grey, red, blue, and green on white, and in colour on near-black, was sharp and readable in both codecs at 2×. I saw no useful difference between them ([picture](recording/images/video-2x-h264-above-hevc-below.png)). The VM's encoder reported itself as hardware. But with fewer frames than a real Mac, each frame may have had more bits to spend.

At 1× the 4:2:0 colour format shows: thin red letters turn brownish (see question 6).

### Settings [SDK]

`SCRecordingOutputConfiguration` has the file, codec, container, and, new in macOS 27, whether the microphone is mixed in. **It has no quality, bit rate, or key frame setting.** Codecs are H.264 and HEVC. The stream's own size and `minimumFrameInterval` are the only other ways to affect size.

### Largest H.264 frame

| Frame | Hardware H.264 [Mac, and VM to 6016×3384] | Hardware HEVC [Mac] |
| --- | --- | --- |
| 4096×2304 | Works | Works |
| 4096×4096 | Works [Mac only] | Not tried |
| 4098×2304, or 2304×4098 | Refused, -12903 | Works, first size |
| 5120×2880 | Refused | Works |
| 8192×4320 | Refused | Works |

The limit is 4096 pixels on either side, not 4096×2304. Above it, macOS falls back to software without an error:

- **`AVAssetWriter` [Mac]**: 60 frames at 5120×2880 took 5.9 s in H.264 and 1.1 s in HEVC, so H.264 managed about 10 fps. It also chose 156 Mbit/s, against 18 for HEVC.
- **`SCRecordingOutput` [VM]**: H.264 at 5120×2880 and 6016×3384 produced full-size, playable files with no error. Finishing took 0.4 s and 1.3 s after stopping, against 0.1 s in HEVC. At the VM's 13–14 fps this doesn't show whether it keeps up on a real Mac.

## 6. GIF from a Recording [Mac]

gifski 1.35.0 as a static library, quality 90, size always set. The sample is a window over a gradient whose list scrolls for 3.6 s of every 6 s while a pointer moves. Drawing is included, at about 4 ms a frame or less.

### A minute of Recording

| Pixels | fps | Size | Elapsed | Processor time | Peak memory |
| --- | --- | --- | --- | --- | --- |
| 800×500 (1×) | 15 | 16.8 MB | 10 s | 29 s | 231 MB |
| | 20 | 22.1 MB | 14 s | 39 s | 265 MB |
| | 30 | 32.6 MB | 16 s | 57 s | 279 MB |
| 1600×1000 (2×) | 15 | 42.3 MB | 14 s | 94 s | 1,042 MB |
| | 20 | 55.7 MB | 20 s | 126 s | 1,054 MB |
| | 30 | 81.9 MB | 43 s | 187 s | 1,027 MB |
| 1728×1117 (1×) | 15 | 101.9 MB | 16 s | 115 s | 1,208 MB |
| | 20 | 134.1 MB | 29 s | 158 s | 1,151 MB |
| | 30 | 197.6 MB | 52 s | 234 s | 1,274 MB |
| 3456×2234 (2×) | 15 | 248.6 MB | 86 s | 300 s | 3,069 MB |
| | 20 | about 327 MB | not measured | about 400 s | 3,037 MB |
| | 30 | about 480 MB | not measured | about 580 s | 2,974 MB |

"About" rows are 12 s runs multiplied by 5. The same sum for 15 fps gave 249.6 MB, within 1% of the full run.

**Memory is flat.** It reaches its level within the first 10 s and stays there, for example 956, 955, 966, 983, 971 MB at 1600×1000. It depends on frame size, not length.

### Stopping part-way

| How it stops | Result |
| --- | --- |
| Stop adding frames, then `gifski_finish` | Complete GIF of everything added |
| Progress callback returns 0, using `gifski_set_file_output` | **gifski deletes the file** |
| Progress callback returns 0, using `gifski_set_write_callback` with our own file | Playable: 100 of 100 frames up to that point, with an end marker. `gifski_finish` reports `GIFSKI_ABORTED` |
| SIGKILL, either way of writing | Playable up to the last frame written: 65 and 249 frames decoded in ImageIO and ffmpeg, without an end marker |

### From frames, or from a video of them

6 s at 20 fps. Videos used `AVAssetWriter` defaults, except the last rows, where they were held to about `SCRecordingOutput`'s bytes per pixel. Scores compare each GIF with the original frames.

| Pixels | GIF made from | Size | PSNR | SSIM |
| --- | --- | --- | --- | --- |
| 800×500 | Frames | 2.28 MB | 45.4 dB | 0.986 |
| | H.264 (1.3 Mbit/s) | 3.07 MB | 32.5 dB | 0.961 |
| | HEVC (0.7 Mbit/s) | 3.34 MB | 32.4 dB | 0.957 |
| 1600×1000 | Frames | 5.75 MB | 46.1 dB | 0.983 |
| | H.264 (3.8 Mbit/s) | 7.81 MB | 36.5 dB | 0.969 |
| | HEVC (2.3 Mbit/s) | 7.72 MB | 36.6 dB | 0.967 |
| 1728×1116 | Frames | 13.49 MB | 46.4 dB | 0.989 |
| | H.264 (7.7 Mbit/s) | 18.08 MB | 31.1 dB | 0.966 |
| | HEVC (4.4 Mbit/s) | 19.19 MB | 31.1 dB | 0.961 |
| 1600×1000, lower rate | H.264 (1.9 Mbit/s) | 10.37 MB | 34.8 dB | 0.960 |
| | HEVC (1.5 Mbit/s) | 8.80 MB | 36.0 dB | 0.965 |

By eye:

- **At 1×**, small red and green text from a video is duller, with brown or grey strokes. Black text is the same ([picture](recording/images/gif-1x-frames-above-h264-below.png)).
- **At 2×**, the difference is slight: red text is a little darker ([picture](recording/images/gif-2x-frames-h264-hevc.png)).
- Large flat areas kept their colour to within about 7 levels of 255.

Much of the loss is probably the video's 4:2:0 colour, as HEVC and H.264 score alike. The GIFs are larger because video noise makes still areas change slightly.

## 7. AV1 and animated WebP [Mac]

The same drawn interface as question 6, 6 s at 20 fps, with libwebp 1.6.0, SVT-AV1 through ffmpeg 9.1, and Apple's HEVC encoder at its default rate. PSNR compares every frame with the original.

| Format | 800×500 | 1600×1000 |
| --- | --- | --- |
| GIF, gifski quality 90 | 2.28 MB, 45.4 dB | 5.75 MB, 46.1 dB |
| WebP, lossy quality 90, method 4 | 2.22 MB, 33.7 dB | 5.44 MB, 37.3 dB |
| WebP, mixed quality 80, method 4 | 1.73 MB, 33.3 dB | 4.22 MB, 36.7 dB |
| WebP, lossless, method 0 | 4.64 MB, exact | 12.56 MB, exact |
| HEVC, hardware | 0.55 MB, 31.7 dB | 1.76 MB, 34.6 dB |
| AV1, preset 6, CRF 25 | 0.25 MB, 34.1 dB | 0.42 MB, 39.1 dB |
| AV1, preset 10, CRF 25 | 0.82 MB, 33.9 dB | 1.29 MB, 38.1 dB |

Mixed mode at quality 90 gave the same size as lossy. Lossy WebP dulls small red and blue text, as its colour is 4:2:0. GIF is above and WebP below:

![GIF above, WebP below](recording/images/gif-above-webp-below.png)

**AV1 while recording.** ScreenCaptureKit can't write AV1, and Macs have no hardware encoder for it. Two seconds at 3456×2234 and 60 fps, read from uncompressed frames by ffmpeg:

| Encoder | Elapsed | Processor time | Peak memory | Size |
| --- | --- | --- | --- | --- |
| AV1, preset 8, CRF 25 | 1.5 s | 14.8 s | 3.5 GB | 1.45 MB |
| AV1, preset 10, CRF 25 | 1.0 s | 9.9 s | 3.2 GB | 2.46 MB |
| HEVC, hardware, quality 55 | 1.2 s | 0.4 s | not noted | 3.76 MB |

These weren't matched for quality, so the sizes only give a rough idea.

**Slack.** Its help pages don't say which video formats play. [One vendor's test](https://slack.green/en/blog/slack-video-formats) in Chrome found that HEVC in MOV and AV1 in MP4 both play, and that Slack converts video to H.264 for playback. I didn't test Slack.

## Untested

- **`SCRecordingOutput` on a real Mac**: true 30 and 60 fps, size per minute at those rates, how it handles H.264 above 4096 pixels, and the freezing in question 1.
- A real display being unplugged. Only virtual displays were.
- A power cut or system crash while recording.
- Why `AVAssetWriter` loses later fragments in MP4, and whether another setting, such as segmented output, avoids it.
- Whether the wallpaper shows with the display filter.
- Audio, the App Sandbox, and HDR in any of these cases.
- Another app's Window in question 4. All windows belonged to one test app.
- Full 60 s GIFs at 3456×2234 and 20 or 30 fps.
- GIFs made from a real `SCRecordingOutput` file. The videos came from `AVAssetWriter` on the same drawn frames.
- GIF and AV1 encoding on a slower Mac.
- HEVC, AV1, and animated WebP in Slack and GitHub.

## Scripts

In [recording/scripts](recording/scripts). Swift files build with `swiftc -O -swift-version 5 <file>`. `vdisplay.swift` also needs `-import-objc-header VirtualDisplay.h`, and `gif.swift` needs `-import-objc-header gifski.h libgifski.a` from gifski [`61ac230`](https://github.com/ImageOptim/gifski/tree/61ac230f65374c70f238cb35f9247cd22b4672f1).

| File | Does |
| --- | --- |
| `fixture.swift` | The made-up windows, driven through a pipe |
| `rec.swift` | Records with a chosen filter and runs a list of steps, logging callbacks |
| `inspect.swift` | Decodes a video in full and reads the time strip |
| `vdisplay.swift`, `VirtualDisplay.h` | A virtual display, through a private interface |
| `crash.sh`, `quality.sh` | Questions 2 and 5 |
| `frozen.sh` | Finds parts of a video that stop changing |
| `drag.swift` | Drags the Window to another Space in Mission Control |
| `maxsize.swift` | Tries frame sizes in VideoToolbox |
| `gif.swift`, `gifcheck.swift`, `compare.sh`, `pixels.sh` | Question 6 |
| `anim.sh`, `score.swift` | Question 7 |
