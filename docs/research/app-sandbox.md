# What the App Sandbox blocks on macOS 27

Research for [Find out what the App Sandbox blocks](https://github.com/brzzdev/SimpleShot/issues/2), December 2026.

## Answer

**The App Sandbox blocks no v1 feature outright.** Everything in the ticket worked in a sandboxed test app on macOS 27.3, some of it with a workaround. The sandbox itself costs three things:

1. **Clipboard files can't live in the app's container.** macOS 27 silently refuses other apps that read them, even when the file URL came from the clipboard. Finder still pastes them, so a quick check in Finder hides the problem. Files in the save folder, or in the app's per-user cache folder outside the container, worked.
2. **The user has to choose the save folder once in an open panel**, unless it is Pictures, Movies, Music, or Downloads, which have their own entitlements. Access then survives relaunches through a bookmark.
3. **Sparkle needs one Info.plist key and one temporary exception entitlement.** Without the exception, updates fail.

Two problems look like sandbox problems and aren't:

- **⌘⇧3, ⌘⇧4, and ⌘⇧5 register without error while macOS's own shortcuts are on, and then both fire.** This is the same with and without the sandbox.
- **The microphone entitlement** is needed by any app with the Hardened Runtime.

## Each feature

| Feature | Sandboxed? | Needs | What the user sees |
| --- | --- | --- | --- |
| ScreenCaptureKit | Works, no difference found | Nothing extra | The usual Screen Recording permission |
| Global shortcuts | Works | Nothing extra | No prompt |
| Taking over ⌘⇧3/4/5 | Registers, but macOS still acts too | macOS's shortcuts turned off (options below) | Both apps respond until then |
| Custom save folder | Works | `files.user-selected.read-write`, a security-scoped bookmark | One open panel |
| Save folder in a cloud folder | Bookmark works at the iCloud Drive path; real syncing untested | Same | Same |
| Clipboard file in the container | **Fails for other apps** | Put the file elsewhere | No prompt: the other app can't open the file |
| Clipboard file in the save folder | Works | Nothing extra | On the Desktop, the *receiving* app may ask for Desktop access |
| Wallpaper through ScreenCaptureKit | Works | Screen Recording permission | Nothing extra |
| Wallpaper as a file | Built-in ones work, the user's own fail | Read access to wherever it lives | Nothing: the read fails |
| Microphone | Permission works; no audio recorded in the test | `device.audio-input`, a usage description | Microphone prompt |
| System audio | Works | Nothing extra | Covered by Screen Recording |
| Opening at login | Works | Nothing extra | A "Login Item Added" notification |
| Sparkle 2 | Works | See [Sparkle](#sparkle) | Sparkle's normal windows |
| Bundled helper | Works | Two entitlements on the helper | Nothing |
| Text Recognition | Works | Nothing extra | Nothing |
| macOS's screenshot sound | Readable | Nothing extra | Nothing |

Entitlement names are shortened: each starts with `com.apple.security.`.

## How this was tested

Small AppKit apps, sandboxed and not, ran in a disposable macOS 27.3 (26C62) virtual machine with made-up content. "Measured" below means one of those runs. "Profile" means Apple's own sandbox rules, readable on any Mac at `/System/Library/Sandbox/Profiles/application.sb`. Apple marks that file as private and subject to change.

Two limits matter:

- The apps were signed ad hoc or with a throwaway certificate, **not with Developer ID**.
- System Integrity Protection (SIP) was on for the clipboard, login, and Sparkle tests. It was off for the rest, so that permissions could be granted without clicking.

## Evidence

### Files on the clipboard

The macOS 27 release notes say, under System Integrity Protection:

> Accessing files in other developer teams' app data containers and app group containers no longer prompts the user for authorization; such accesses are denied by default and can be managed by the user in Privacy & Security settings.

([macOS 27 release notes](https://developer.apple.com/documentation/macos-release-notes/macos-27-release-notes)). Apple's older page still [describes a prompt](https://developer.apple.com/documentation/security/accessing-files-from-the-macos-app-sandbox).

The notes don't say whether a file URL from the clipboard is exempt. Measured, it is not. A sandboxed app wrote a PNG and put its URL on the clipboard with `NSPasteboard.writeObjects`, then other apps read the URL and opened the file:

| Where the file was | Unsandboxed reader | Sandboxed reader |
| --- | --- | --- |
| The container's temporary folder, writer quit | Denied, no prompt | Denied, no prompt |
| The same, writer still running | Denied, no prompt | Denied, no prompt |
| The per-user cache folder, outside the container | Read | Read |
| A chosen folder in Pictures or the home folder | Read | Read |
| A chosen folder on the Desktop | Asked for Desktop access; denied when refused | Asked for Desktop access |
| An unsandboxed writer's temporary folder | Read | Read |

- The system log for a denied read says `Service kTCCServiceSystemPolicyAppDataDetailed does not allow prompting; recording denied.` The error is `NSCocoaErrorDomain` 257.
- **`NSTemporaryDirectory()` is inside the container** in a sandboxed app, so the obvious place for a temporary clipboard file is the one that fails. `FileManager`'s standard folders [resolve inside it too](https://developer.apple.com/documentation/security/protecting-user-data-with-app-sandbox).
- **App group containers are covered by the same rule**, so they aren't a way round it.
- The cache folder that worked is `confstr(_CS_DARWIN_USER_CACHE_DIR)`, which resolves to `/var/folders/…/C/<bundle id>/`. A sandboxed reader could open the file there only through the clipboard, not by path. It is a system cache, so files may be removed. The same release notes say XProtect may also restrict app data that malware often targets, so this location carries some risk of changing.
- The Desktop prompt comes from the folder and names the receiving app. Leaving the sandbox wouldn't remove it.
- A file deleted after copying couldn't be read.
- **Two misleading tests.** Pasting into Finder worked from the container. Reads also succeeded with SIP off, and when the writer was signed ad hoc. Test with a signed build and a third-party app.

The core of the test, for repeating it with a real build:

```swift
// Sandboxed writer
let file = URL(filePath: NSTemporaryDirectory()).appending(path: "sample.png")
try pngData.write(to: file)
NSPasteboard.general.clearContents()
NSPasteboard.general.writeObjects([file as NSURL])

// Another app
let urls = NSPasteboard.general.readObjects(
  forClasses: [NSURL.self],
  options: [.urlReadingFileURLsOnly: true]
) as? [URL]
try Data(contentsOf: urls![0]) // NSCocoaErrorDomain 257
```

Image data on the clipboard, with no file URL, has no file to guard. Which apps accept that is [a separate ticket](https://github.com/brzzdev/SimpleShot/issues/3).

### Global shortcuts

`RegisterEventHotKey` returned success for ⌘⇧2, ⌘⇧3, ⌘⇧4, and ⌘⇧5, sandboxed and not, with no prompt. With macOS's shortcuts still on (measured):

- ⌘⇧3 fired the app's handler **and** macOS saved its own screenshot.
- ⌘⇧5 fired the app's handler **and** macOS opened its own toolbar.
- Registering with `kEventHotKeyExclusive` changed nothing: success, and both still acted.

So success from the registration call doesn't mean the app owns the shortcut. `CopySymbolicHotKeys` works in the sandbox and reports whether macOS's version is on, which is enough to warn the user.

Ways to make the shortcut exclusive. The last three were measured and worked in the sandbox; the first follows from how the private function behaved, since it switches the same setting off:

| Option | Permission | Trade-off |
| --- | --- | --- |
| The user turns them off in System Settings → Keyboard → Keyboard Shortcuts → Screenshots | None | A manual first-run step. The only fully supported route without a permission |
| `CGSSetSymbolicHotKeyEnabled`, a private function | None | Stopped macOS's shortcuts at once. Stayed off after the app quit and came back after a restart, so a crash leaves the user without either. Private, so it can break in any update |
| An active `CGEventTap` that swallows the keys | Accessibility | Public API, but a broad permission for a screenshot app |
| `PushSymbolicHotKeyMode` | Accessibility | Turns off *all* system shortcuts, and per its header only while the app is in front |

Apple lists ["use of accessibility APIs in assistive apps"](https://developer.apple.com/documentation/security/protecting-user-data-with-app-sandbox) as incompatible with the sandbox. On 27.3 the Accessibility prompt did appear for the sandboxed app, and the event tap worked once permission was granted.

### Save folder

Measured, in order:

1. Without a grant, writing to Desktop, Documents, Downloads, Pictures, or Movies failed. With `assets.pictures.read-write`, writing to Pictures worked with no prompt or panel. Movies, Music, and Downloads have [matching entitlements](https://developer.apple.com/library/archive/documentation/Miscellaneous/Reference/EntitlementKeyReference/Chapters/EnablingAppSandbox.html). Desktop and Documents have none.
2. After choosing a folder on the Desktop in `NSOpenPanel`, the app saved into it and stored a bookmark made with `.withSecurityScope`.
3. After a relaunch, writing failed until `startAccessingSecurityScopedResource()`, then worked with no prompt. This is [Apple's documented route](https://developer.apple.com/documentation/security/accessing-files-from-the-macos-app-sandbox).

What the bookmark did when the folder changed:

| Change | Result |
| --- | --- |
| Renamed and moved | Followed it, reported as stale (re-create the bookmark) |
| Moved to the Bin | **Followed it, so new Captures would be saved in the Bin** |
| Deleted | Failed to resolve, error 259 |
| Deleted, then a new folder made at the same path | Worked, reported as stale |

These cases feed [Decide what happens when a Capture can't be saved](https://github.com/brzzdev/SimpleShot/issues/17).

An open panel, bookmark, and relaunch also worked for a folder at the iCloud Drive path, but the VM wasn't signed in to iCloud. That shows only that the path isn't special to the sandbox.

Files saved by the sandboxed app carried the `com.apple.quarantine` attribute; the unsandboxed app's file did not. Apple documents this for [executable files](https://developer.apple.com/library/archive/documentation/Miscellaneous/Reference/EntitlementKeyReference/Chapters/EnablingAppSandbox.html), where it blocks opening. I found no effect described for images or video.

For comparison, an unsandboxed app created files in all five folders with no prompt.

### ScreenCaptureKit, audio, and the wallpaper

The profile lets every sandboxed app reach `replayd`, the service behind screen capture, with no entitlement. Measured with Screen Recording granted, the sandboxed and unsandboxed apps both:

- listed the same system windows, including Finder's desktop icons and the wallpaper as its own window
- took a Screenshot of a Screen, and of the wallpaper window alone
- recorded with `SCRecordingOutput`, and received system audio buffers with no audio entitlement

The sandboxed app also recorded straight into the user's chosen folder. That file was readable only by its owner (mode 0600), unlike the PNGs the app wrote itself.

Hiding desktop icons by changing Finder's settings isn't possible, since the sandbox forbids [modifying other apps' preferences](https://developer.apple.com/documentation/security/protecting-user-data-with-app-sandbox). Leaving Finder's icon window out of the capture avoids that. How well it works belongs to [the ScreenCaptureKit ticket](https://github.com/brzzdev/SimpleShot/issues/6).

**Wallpaper as a file:** `NSWorkspace.desktopImageURL(for:)` returned the right path in the sandbox. Reading it worked for a built-in wallpaper and failed for a picture in the user's Pictures folder, unless the app had the Pictures entitlement. A wallpaper can live anywhere, so capturing the wallpaper window is the route that doesn't depend on the sandbox.

**Microphone:** without `device.audio-input`, access was refused at once with no prompt. That also happened to the *unsandboxed* app, because the [Hardened Runtime](https://developer.apple.com/documentation/security/hardened-runtime) needs the same entitlement, and [notarising requires the Hardened Runtime](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution). With it, the normal prompt appeared and access was granted.

### Opening at login

`SMAppService.mainApp.register()` succeeded in the sandbox with no entitlement. macOS showed: "Login Item Added. '<App>' will open automatically when you log in. You can manage this in Login Items & Extensions." After a restart the app opened by itself.

### Sparkle

[Sparkle's sandboxing guide](https://sparkle-project.org/documentation/sandboxing/) asks for:

- `SUEnableInstallerLauncherService` set to `YES` in Info.plist
- this entitlement, with the app's bundle identifier:

```xml
<key>com.apple.security.temporary-exception.mach-lookup.global-name</key>
<array>
    <string>$(PRODUCT_BUNDLE_IDENTIFIER)-spks</string>
    <string>$(PRODUCT_BUNDLE_IDENTIFIER)-spki</string>
</array>
```

- either `network.client`, or Sparkle's separate downloader service, which the guide says limits release notes

Measured with Sparkle 2.11.1 and a local feed: a sandboxed app with these updated itself from version 1 to 2 and relaunched. Without the exception it stopped at "An error occurred while running the updater."

Despite the name, temporary exceptions are fine here. Apple's Developer Technical Support calls them ["a reasonable option"](https://developer.apple.com/forums/thread/808940) for an app that isn't going to the Mac App Store and has no other route.

If SimpleShot re-signs Sparkle itself, the guide warns against `codesign --deep`, which it calls a common source of sandboxing errors.

### Bundled helper

A command-line tool inside the app bundle ran from `Process` and wrote files. Apple says to sign it with [exactly two entitlements](https://developer.apple.com/documentation/xcode/embedding-a-helper-tool-in-a-sandboxed-app), `app-sandbox` and `inherit`. A tool with `app-sandbox` alone crashed at launch. One with no entitlements ran too, inside the app's sandbox.

Apple's [older guide](https://developer.apple.com/library/archive/documentation/Miscellaneous/Reference/EntitlementKeyReference/Chapters/EnablingAppSandbox.html) says a helper doesn't inherit access the user granted later, such as a chosen folder. Measured, both working helpers could write to the chosen folder. Since that contradicts the documentation, it is safer for a helper to write to the container or to standard output, and for the app to move the result.

A tool the user installed elsewhere, such as with Homebrew, is outside the bundle. The sandbox doesn't allow running it by default.

## Not confirmed

- **Developer ID.** The clipboard result was measured between apps signed with a throwaway certificate. The release note describes the same denial between developer teams, but the exact clipboard case should be repeated with a real build and Slack. [Test pasting into Slack and other apps](https://github.com/brzzdev/SimpleShot/issues/16) can cover it.
- **Real cloud folders.** Saving into a syncing iCloud Drive, Dropbox, or similar folder, and copying a file from one that has been offloaded. A [developer report](https://developer.apple.com/forums/thread/853193) says a sandboxed app couldn't put File Provider placeholder files on the clipboard. I saw only a summary of that thread, and a file SimpleShot has just written shouldn't be a placeholder.
- **Recorded microphone sound.** The VM had no input device, so only the permission was tested.
- **Granting Accessibility through System Settings** to a sandboxed app. The prompt was seen, but the grant was made directly in the VM's permission database.
- **How long files last** in the per-user cache folder.
- **External and network drives** as the save folder.

## What the owner needs to decide

**Sandbox or not** ([ticket](https://github.com/brzzdev/SimpleShot/issues/9)):

| | Sandboxed | Not sandboxed |
| --- | --- | --- |
| Security | A bug in SimpleShot or an image encoder reaches little | It reaches whatever the user can |
| Save folder | Chosen once in a panel, or a default in Pictures | Any default, including the Desktop |
| Clipboard-only copies as files | Need a location outside the container | The ordinary temporary folder works |
| Sparkle | One key and one exception | Neither |
| Shortcuts, capture, audio, login | Same | Same |

**Recommendation:** keep the sandbox. Every cost has a tested workaround, and adding the sandbox later is harder because settings and files would have to [move into a container](https://developer.apple.com/documentation/security/migrating-your-app-s-files-to-its-app-sandbox-container).

If it stays, these follow:

1. **Default save folder.** Pictures works with an entitlement and no panel. The Desktop needs a panel at first run, and apps pasting from it may ask for Desktop access.
2. **Area to clipboard.** Put image data on the clipboard, a file URL, or both? A file URL must point outside the container, and something must decide when that file is deleted.
3. **⌘⇧3, ⌘⇧4, and ⌘⇧5, sandboxed or not.** Either first run asks the user to turn off macOS's shortcuts, or SimpleShot uses the private function, or it asks for Accessibility. This belongs with [Decide first run and permissions](https://github.com/brzzdev/SimpleShot/issues/14).
