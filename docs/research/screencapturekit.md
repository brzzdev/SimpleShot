# What ScreenCaptureKit can do on macOS 27

Research for [issue 6](https://github.com/brzzdev/SimpleShot/issues/6), December 2026.

## The answer

ScreenCaptureKit covers every v1 Screenshot and nearly all of Recording. The catches:

1. **A Window can be captured close to the moment of freezing, including the parts other windows covered, but only if its picture is taken then.** Nothing can recover it later: a frozen display holds only what was visible, and a filter for a window always returns the window as it is now. Capturing every on-screen window took 64 ms for 5 windows and 130 ms for 10 in a VM. They are separate pictures, so they are not all from the same instant.
2. **Recording a Window puts a system control in the picture.** While a window is being streamed, macOS replaces its close, minimise, and zoom buttons with a sharing pill, and the pill is in the video. Screenshots don't have this.
3. **A Recording's pixel size is fixed when it starts.** A Window that grows is scaled down, one that shrinks leaves empty space, and changing the size ends the file.
4. **Permission comes back.** Besides the first grant, macOS shows a second "bypass the system private window picker" alert soon after the first capture. It returned after a month without use. It did not return for an app used daily.
5. **The system picker avoids the permission for streams, but not for the screenshot API**, and its interface replaces ours.

## How this was checked

- **[SDK]**: the ScreenCaptureKit headers in the macOS 27.3 SDK (Xcode 27.3), named by file.
- **[Measured]**: small Swift programs run in a disposable macOS 27.3 (26C62) VM with 4 CPUs, 4 GB of memory, and System Integrity Protection off. It had a 1× display of 1024×768 points and a virtual 2× wide-colour display of 1728×1117 points. All windows and files were made up.
- Links go to Apple's documentation.

The VM's graphics are virtual, so treat timings as a guide to how cost grows, not as what a real Mac will do.

## Freezing the screen

**Every display can be frozen.** Make one `SCContentFilter(display:excludingWindows:)` per `SCDisplay` and capture each with `SCScreenshotManager.captureScreenshot`. Each comes back at its own scale: 1024×768 and 3456×2234 pixels here. [Measured]

`captureImage(in:)` takes a rectangle across several displays [SDK, `SCScreenshotManager.h`], but one spanning the 1× and 2× displays came back at 1×, losing detail. It also has no filter or configuration, so it can't leave anything out. Separate pictures per display are the better base. [Measured]

### A Window picked on the frozen screen

| Approach | Covered parts | Which moment | Catch |
| --- | --- | --- | --- |
| Crop the frozen display | Missing | The freeze | Includes whatever overlaps the Window |
| Capture the Window once chosen | Included | When chosen | Doesn't match the frozen screen if it changed |
| Capture every on-screen window while freezing | Included | Shortly after the freeze | Time and memory grow with the number of windows |

What backs this up [Measured]:

- `SCContentFilter(desktopIndependentWindow:)` returned complete windows that were entirely covered by others.
- A filter made earlier is live. After the window's content changed, it returned the new content; after a resize, the new size. The `SCWindow.frame` it was made from kept the old value.
- A window that was hidden, minimised, or closed but still held by its app could still be captured. Once its app had quit, capture failed with error -3811.

**Cost.** Best of 8 runs, still windows, all requests started together:

| Windows | Size at 2× | List windows | Both displays | All windows |
| --- | --- | --- | --- | --- |
| 1 | 1000×700 points | 10 ms | 34 ms | 21 ms |
| 5 | 1000×700 points | 10 ms | 42 ms | 64 ms |
| 10 | 1000×700 points | 10 ms | 45 ms | 130 ms |
| 20 | 1000×700 points | 12 ms | 51 ms | 272 ms |
| 10 | 1700×1000 points | 13 ms | 57 ms | 224 ms |

Capturing windows one after another took about 1.5 times as long. The core of the test:

```swift
let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
let configuration = SCScreenshotConfiguration()
configuration.ignoreShadows = false
configuration.showsCursor = false
try await withThrowingTaskGroup(of: SCScreenshotOutput.self) { group in
  for window in content.windows where fixtureIDs.contains(window.windowID) {
    let filter = SCContentFilter(desktopIndependentWindow: window)
    group.addTask {
      try await SCScreenshotManager.captureScreenshot(contentFilter: filter, configuration: configuration)
    }
  }
  for try await output in group { pictures.append(output.sdrImage) }
}
```

**How far apart the pictures are.** With windows showing a running millisecond clock, 5 windows captured together differed by 64–125 ms, and 10 by 137–334 ms. Some of that is the test windows struggling to redraw. I found no call that returns several windows as separate pictures from one instant.

**Memory.** An uncompressed picture is 4 bytes per pixel, so a window filling the 2× test display is about 31 MB. Twenty 1200×800-point windows plus both displays came to 353 MB. A 40-window run didn't finish within its 40-second limit, and the 4 GB VM reported it was out of application memory.

**The overlay affects live windows.** An opaque full-screen window made a window behind it report itself as no longer visible (`NSWindow.occlusionState`). At 99% opacity it did not. Apps may stop drawing when told they are hidden, so with an opaque frozen overlay, "capture as it is now" might return stale content.

## One Window, its shadow, and its corners

- Leaving out what overlaps it works, as above.
- `SCScreenshotConfiguration.ignoreShadows` is **on** by default. Turning it off adds the shadow and enlarges the picture to fit: 1200×864 pixels became 1292×956. Corners and shadow are properly transparent. [Measured]
- The older `SCStreamConfiguration` route also works, but at the window's exact size it shrinks the window to make room for the shadow. The newer configuration is simpler. [Measured]
- Child windows are included by default (`includeChildWindows`). [SDK]

## Desktop icons and wallpaper

**Icons can be left out while keeping the wallpaper.** They are a separate Finder window per display at `CGWindowLevelForKey(.desktopIconWindow)`. Passing those windows to `excludingWindows` removed the two test files from the picture and kept the wallpaper, menu bar, and Dock. Desktop widgets are different windows again, owned by Notification Center, and need their own decision. [Measured]

**The wallpaper can be captured on its own**, without the menu bar, icons, or Dock. It is a window titled "Wallpaper", owned by `com.apple.WindowManager`, one level below `.desktopWindow`. [Measured]

| Case | Result |
| --- | --- |
| Different wallpaper per display | One window each, at that display's scale |
| Different wallpaper per Space | One window each. Only the current Space's is marked on screen |
| Dynamic wallpaper | Matches what is on the display |
| Default video wallpaper, at rest | Matches what is on the display |

This beats `NSWorkspace.desktopImageURL(for:)`, which returned a generic `DefaultDesktop.heic` for the video wallpaper. The catch is that the window's owner, title, and level are not documented, so a macOS update could change them. The file from `NSWorkspace` is a reasonable fallback.

## Pointer and SimpleShot's own windows

- `showsCursor` controls the pointer and is on by default in both configurations. [SDK, Measured]
- `excludingApplications` or `excludingWindows` leaves our own windows out. An app with no windows yet wasn't in the app list, so a filter built before our overlay appeared didn't exclude it. Either freeze before showing the overlay, or fetch the list again. [Measured]
- `NSWindow.sharingType = .none` also kept a window out of a display capture. [Measured]
- **The menu bar includes macOS's own purple recording dot.** It appeared in nearly every capture here, even after 45 seconds idle. I found no window for it in the on-screen list. `includeMenuBar = false` removes the whole menu bar. [Measured]

## Colour

- `SCScreenshotConfiguration` returns standard-range pictures in the **display's** colour space and high-range ones in extended sRGB. [SDK] It has no colour space setting, so we would convert to sRGB ourselves.
- `SCStreamConfiguration.colorSpaceName = CGColorSpace.sRGB` returns sRGB directly, for Screenshots and Recordings. Pure Display P3 red became `255, 0, 0`: out-of-range colours are clipped. [Measured]
- ScreenCaptureKit saves only HEIC, PNG, and JPEG itself (`supportedContentTypes`), so JXL and WebP need our own encoder. [Measured]

## Recording

`SCRecordingOutput` writes a file without us handling frames. It offers H.264 and HEVC, in MP4 or QuickTime. [Measured] There is no GIF, so that needs our own frames or a conversion afterwards.

| Target | Works? | Notes |
| --- | --- | --- |
| Screen | Yes | 3456×2234 HEVC |
| Area | Yes | `sourceRect`, in points. A filter holds one display, so an Area across two displays needs two streams |
| Window | Yes, with the problems below | Leaves out overlapping windows |

What happened to a Window during a Recording [Measured]:

| Event | Result |
| --- | --- |
| Moves | The Window stays put in the video |
| Grows | Scaled down to fit, with an empty band |
| Shrinks | Stays in the top-left, or is scaled up with `scalesToFit` |
| Is hidden, minimised, or closed while its app keeps running | `streamDidBecomeInactive` fires. Recording continues until we stop it |
| Its app quits | The file is finished and playable, and the stream stops with error -3815 |
| We change the configuration | The file is finished there. The header says so too |
| SimpleShot is killed | The file was still playable (tried once) |

**The sharing pill.** It appeared with every filter that names the Window: on its own, included on a display, and by its app. It did not appear when recording an Area of a display. It was gone from a Screenshot taken after the Recording stopped. [Measured]

**Corners.** The HEVC files came out with black corners, not transparent ones. `backgroundColor` changes the colour, and the shadow can be included. [Measured]

**Audio.** `capturesAudio` records system audio, and `excludesCurrentProcessAudio` leaves our own sounds out. `captureMicrophone` adds the microphone. Both are off by default. On macOS 27, `mixesAudioWithMicrophone = false` keeps them as two tracks. [SDK] Turning system audio on added a 48 kHz stereo AAC track. [Measured]

**New in macOS 27.** `SCClipBufferingOutput` keeps up to the last 15 seconds, and `SCRecordingEditor` shows a system preview. Neither is needed for v1. `SCVideoEffectOutput` is iOS only. [SDK]

## Screen Recording permission

What happened with a new, ad hoc signed app [Measured]:

1. The first request for content failed with error -3801 and macOS showed "would like to record this computer's screen and audio", offering **Open System Settings** and **Deny**. Requests kept failing until it was allowed. After a denial macOS doesn't ask again, and the user has to go to System Settings. [SDK, `CGWindow.h`]
2. Turning the app on in System Settings needed an administrator password. Settings then offered **Quit & Reopen** or **Later**.
3. After **Later**, **capture worked at once, with no restart.** But `CGPreflightScreenCaptureAccess()` kept returning false until the app was relaunched. To notice a new grant, try a capture; don't rely on that call.
4. Within about ten seconds of the first captures, a second alert said the app "is requesting to bypass the system private window picker and directly access your screen and audio". Captures kept working while it was up.

**Whether it asks again.** I moved the VM's clock forward:

- About 32 days with no use: the bypass alert came back at the next capture.
- A capture every day for 34 days: no alert. At 30 days the system's own record moved the next check to 90 days later. Its text resources include a notification saying the app "has accessed your screen and system audio" so many times, but I didn't see it appear.

Apple grants an entitlement for [persistent capture](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.persistent-content-capture), but only for remote-desktop (VNC) apps. The macOS 15.1 notes add a [setting to turn the alerts off](https://developer.apple.com/documentation/macos-release-notes/macos-15_1-release-notes) on managed Macs. Neither suits SimpleShot.

Apple's overview says to add [`NSScreenCaptureUsageDescription`](https://developer.apple.com/documentation/screencapturekit). My test app had one, and neither alert showed its text.

**The system picker.** Apple [recommends `SCContentSharingPicker`](https://developer.apple.com/documentation/screencapturekit) over building your own selection. With no permission granted, a display chosen in the picker could be streamed straight away. The same choice failed with -3801 in `SCScreenshotManager`. A still could come from a stream's first frame instead. The picker offers whole windows, apps, and displays, not an Area, and brings its own interface, so it can't provide the frozen screen, crosshair, or Space switch. [Measured, SDK]

## Unverified

- Real hardware: timings, a true HDR display, and unplugging a display while recording.
- A video wallpaper while it is moving.
- Whether system audio and the microphone record real sound. The VM had no audio, so only the track was checked. The microphone's own permission prompt wasn't seen.
- Anything inside the App Sandbox.
- The shadow of a focused window. Test windows were unfocused.
- Whether an Area-style filter that excludes all other windows would avoid the pill for a Window Recording. It would show the wallpaper behind it.
- How long the purple dot stays, and whether the first capture after a long gap avoids it.

## What the owner needs to decide

1. **Which moment a Window Screenshot shows.** *Recommendation:* capture displays first, then on-screen windows front to back while the overlay is up, and use the stored picture once chosen. If it isn't ready, wait for it. This costs memory, and the picture can be a fraction of a second later than the frozen screen. Capturing on choice is simpler, but can disagree with what was on screen.
2. **Whether the pill is acceptable in a Window Recording.** The alternatives are covering it ourselves or recording the Window as a fixed Area, which would include anything that overlaps it.
3. **What a Window Recording does when the Window resizes or closes**: keep the starting size, or stop.
4. **Whether an Area may cross displays**, for Screenshots and for Recordings separately.
5. **Whether desktop widgets go with the icons.**
6. **Whether the purple dot in Screen captures matters.**
7. **How first run explains two alerts**, and that the second may return after a month without use.
