# What other apps accept from the clipboard

Research for [issue 3](https://github.com/brzzdev/SimpleShot/issues/3), feeding the hands-on tests in [issue 16](https://github.com/brzzdev/SimpleShot/issues/16).

## Answer

- **PNG data (`public.png`) is the safe thing to copy.** Chromium apps, Safari, and AppKit text views all take it unchanged. macOS offers a TIFF version of it to apps that ask, so SimpleShot does not need to add one.
- **Raw WebP is not worth offering.** Web pages in Safari get no file from it, Chromium turns it into a PNG, and nothing tested preferred it to a PNG beside it.
- **A file URL beats image data.** Chromium, Safari, and AppKit text views use the file and ignore the PNG, whichever order they are in, on one item or two. The app then gets the saved file in its saved format: JXL by default, on the current map.
- **PNG does not rescue a dead file URL.** If the file has been deleted, web pages in Safari still receive the missing file, not the PNG. Chromium's source says it does the same.
- **A file URL can paste as text.** Safari text fields, plain AppKit text views, and Ghostty insert the path. Chromium text fields insert nothing.
- **A Recording has to go as a file URL.** So does a GIF, if it is to reach Chromium still moving.

Slack for Mac is an Electron app, so Chromium decides what Slack is handed. What Slack does next is in its own closed code, and nothing here tests it.

### Which one each app takes

"Source" was read at the pinned revision. "Measured" was run on macOS 27.3.1. "Unknown" has no primary source and is on the checklist.

| App | Raw WebP | Raw PNG | Raw TIFF | File URL | File URL and PNG | Basis |
| --- | --- | --- | --- | --- | --- | --- |
| Chromium page | `image.png`, converted | `image.png`, original bytes | `image.png`, converted | the file, with its own name and type | the file | Source |
| Slack | as Chromium | as Chromium | as Chromium | as Chromium | as Chromium | Source, up to Slack's own code |
| Safari page | **no file** | `image.png`, original bytes | `image.png`, converted | the file, with its own name and type | the file | Source and measured |
| Rich AppKit text view | WebP attachment | PNG attachment | TIFF attachment | the file, attached | the file | Measured |
| Ghostty | nothing | nothing | nothing | the path, shell-escaped | the path | Source |
| Preview | unknown | unknown | unknown | unknown | unknown | Apple documents only New from Clipboard |
| Messages | unknown | unknown | unknown | unknown | unknown | Apple documents only that pasting photos works |
| Mail, Notes, Finder, Terminal | unknown | unknown | unknown | unknown | unknown | No source found |

The AppKit row is a hint about native apps, not proof. Notes, Messages, and Mail may override the standard behaviour.

## Evidence

### Chromium, and so Electron and Slack

Read at Chrome stable, `159.0.8154.113`. The Slack app inspected bundles Electron 45.6.0, which [pins Chromium 156.0.8078.114](https://github.com/electron/electron/blob/v45.6.0/DEPS). The macOS code that picks and reads clipboard formats is the same in both versions, apart from assertions and change tracking. Electron carries [one clipboard patch](https://github.com/electron/electron/blob/v45.6.0/patches/chromium/feat_separate_content_settings_callback_for_sync_and_async_clipboard.patch), and it concerns permissions, not formats.

1. If there is a file URL, Chromium lists files and [skips the image](https://github.com/chromium/chromium/blob/159.0.8154.113/ui/base/clipboard/clipboard_mac.mm#L284-L294). Its comment gives the reason: Finder's Copy puts both a file and an icon on the clipboard.
2. Files come from [every item with a `public.file-url`](https://github.com/chromium/chromium/blob/159.0.8154.113/ui/base/clipboard/clipboard_util_mac.mm#L387-L405). Nothing there checks that the file exists. Blink builds the page's files [from that list](https://github.com/chromium/chromium/blob/159.0.8154.113/third_party/blink/renderer/core/clipboard/data_object.cc#L70-L98), and works out the type from the file name. `.webp` and `.jxl` [both have types](https://github.com/chromium/chromium/blob/159.0.8154.113/net/base/mime_util.cc#L186-L193).
3. Without a file URL, any image `NSImage` can read becomes one file [named `image.png`](https://github.com/chromium/chromium/blob/159.0.8154.113/third_party/blink/renderer/core/clipboard/data_object_item.cc#L178-L194).
4. PNG data is [passed through untouched](https://github.com/chromium/chromium/blob/159.0.8154.113/ui/base/clipboard/clipboard_mac.mm#L632-L662). Anything else is decoded and re-encoded as PNG. A raw GIF therefore becomes a still PNG.
5. A plain text field [reads only the string](https://github.com/chromium/chromium/blob/159.0.8154.113/third_party/blink/renderer/core/editing/commands/clipboard_commands.cc#L573-L590), and a file URL supplies none.

Slack's [help page](https://slack.com/help/articles/201330736-Add-files-to-Slack) gives a 1 GB upload limit, and shows image previews only under 25,000 pixels on the longest side and 45 million pixels in total. It does not mention pasting, WebP, or JXL.

### Safari

Read in WebKit at [`6fd155a`](https://github.com/WebKit/WebKit/tree/6fd155afa6663b981c18d155e0ade05f51aee931), then checked by running the system's own WebKit. The test pasted into an offscreen web view in a small program whose pasteboard lookups were redirected to a private named pasteboard. The general clipboard was never read or written. This is WebKit, not Safari itself.

| Offered | Files the page received | Inserted in a text field |
| --- | --- | --- |
| Raw WebP | none, though the page is told there are files | nothing |
| Raw PNG | `image.png`, `image/png`, original bytes | nothing |
| Raw TIFF | `image.png`, `image/png`, converted | nothing |
| Raw GIF | `image.gif`, `image/gif`, original bytes | nothing |
| WebP then PNG | `image.png`, `image/png`, original bytes | nothing |
| File URL to WebP | `sample.webp`, `image/webp` | the full path |
| File URL and PNG, either order, or as two items | `sample.webp` only | the full path |
| File URL to `.jxl` | `sample.jxl`, `image/jxl` | the full path |
| File URL to GIF or MOV | the file, `image/gif` or `video/quicktime` | the full path |
| File URL, file deleted | the file name at 0 bytes, and reading it fails with `NotFoundError` | the full path |
| File URL to a deleted file, and PNG | the same failure, with no PNG | the full path |

The source agrees: [file paths are read first and end the search](https://github.com/WebKit/WebKit/blob/6fd155afa6663b981c18d155e0ade05f51aee931/Source/WebCore/platform/cocoa/PasteboardCocoa.mm#L223-L232), and the [raw image types it knows](https://github.com/WebKit/WebKit/blob/6fd155afa6663b981c18d155e0ade05f51aee931/Source/WebCore/platform/cocoa/PasteboardCocoa.mm#L60-L82) are TIFF, PNG, JPEG, GIF, and SVG. Raw HEIC and JXL are missing from that list along with WebP.

A rich text area with no paste handling of its own inserted a pasted image, but inserted nothing for a file URL.

### AppKit

Measured with a private named pasteboard.

- `public.png` alone also advertises `public.tiff`, and returns TIFF data on request. TIFF alone does not provide PNG.
- Writing an `NSImage` puts only TIFF on the pasteboard, so write PNG data directly.
- Neither a `public.file-url` nor an `NSURL` provides a string. A plain `NSTextView` inserts the path anyway.
- `NSImage` can also read a picture through a file URL, so an app that asks only for an image may still accept a file.
- A rich `NSTextView` names raw image data `Pasted Graphic.png`, and keeps a file's own name.
- PNG tagged 144 dpi arrives at half its pixel size in points, and at full size when tagged 72 dpi. TIFF and HEIC did the same. Repeating Chromium's conversion call kept every pixel at both settings.

### Terminals

- Ghostty pastes [the shell-escaped path if there is a file URL, otherwise the string](https://github.com/ghostty-org/ghostty/blob/3aec13b768d95ee3c3079915834fcde5d5fc0d21/macos/Sources/Helpers/Extensions/NSPasteboard%2BExtension.swift#L35-L56). An image alone has no string to paste.
- iTerm2 has a [separate handler](https://github.com/gnachman/iTerm2/blob/d54edaaf6bac8ebc3b37bd390ea598042e68e0bc/sources/Pasting/iTermNonTextPasteHelper.swift#L64-L120) for files and images, with choices such as pasting the path or Base64. File URLs come first there too.
- Apple's Terminal is closed source, and is on the checklist.

### Apple's own apps

- Preview: Apple describes [File > New from Clipboard](https://support.apple.com/guide/preview/annotate-an-image-prvw1501/mac), without listing formats.
- Messages: photos and videos can be [copied and pasted](https://support.apple.com/guide/messages/send-images-ichtb967d30b/mac) into the message field, without listing formats.

### How long the copy lasts

Measured with separate writing and reading programs.

| Written as | Writer ends normally | Writer is killed |
| --- | --- | --- |
| Data, written straight away | still there | still there |
| Data promised through a provider | still there if the app quits through AppKit, gone if the process exits directly | gone |
| File URL, file later deleted | URL still there, file unreadable | not tested |

Writing PNG data straight away removes both risks. A file URL is only as good as the file behind it, and nothing found tells SimpleShot when an app has finished with that file.

Two more things to know:

- **Sandbox:** from macOS 14, an app that reaches into another app's sandbox container [makes the system ask for permission](https://developer.apple.com/documentation/security/accessing-files-from-the-macos-app-sandbox). A temporary file in SimpleShot's container might trigger that when pasted. Whether pasting a file URL avoids it is unverified.
- **Other devices:** the general clipboard [takes part in Universal Clipboard](https://developer.apple.com/documentation/appkit/nspasteboard). [`currentHostOnly`](https://developer.apple.com/documentation/appkit/nspasteboard/contentsoptions/currenthostonly) keeps a copy on this Mac.

### Recordings and GIFs

- **Video:** none of the image paths above accept raw video. A file URL reaches Chromium and Safari as a file with its own name and type.
- **GIF as a file URL:** the original file arrives, so it can still move.
- **GIF as raw data:** Safari pages and AppKit get the original GIF. Chromium gets a still PNG.

## Unverified

- What Slack does with a file it is handed, including whether it previews WebP or JXL.
- Everything marked unknown in the first table.
- Chromium's behaviour was read, not run. That includes deleted files.
- Safari's own app, as opposed to the WebKit it uses.
- Whether a file in a sandbox container causes a permission prompt when pasted.

## What the owner needs to decide

**1. When a saved Screenshot is also copied, should the clipboard hold the picture or the file?**

| | PNG data | File URL | Both |
| --- | --- | --- | --- |
| Web pages and Slack get | a PNG named `image.png` | the saved file and its name | the saved file and its name |
| Upload format | always PNG | whatever was saved: JXL by default | whatever was saved: JXL by default |
| Paste in a text field or Ghostty | nothing | the path, or nothing in Chromium | the path, or nothing in Chromium |
| Moving or deleting the file | no effect | breaks the paste | breaks it in Chromium, Safari, and AppKit text views |

"Both" behaves like the file URL in everything tested. The PNG helps only apps that ask for an image first.

Recommendation: PNG data for every Screenshot, tagged 144 dpi when taken on a Retina display. It is the only choice here that does not depend on the recipient reading JXL or WebP. The cost is losing the file name and the saved format's smaller size.

**2. Does Area to clipboard need a file at all?** With PNG data, no: there is nothing to store, clean up, or leave behind. A file URL would need a file kept for an unknown time.

**3. What does copying a Recording mean?** Only a file URL works, so the saved file has to stay where it is until it has been pasted.

**4. Should copies reach the owner's other devices?** The default is yes.

## Checklist for issue 16

Use the script below. Each picture says what it is, so the pasted result shows which one the app took. Name the saved files after their format, such as `file-webp.webp`, and put matching text in the picture. Make real WebP and JXL files with a separate encoder: ImageIO on macOS 27.3.1 does not list either as a format it can write.

This replaces the owner's clipboard, so ask first. Paste into drafts and send nothing.

**Record for each paste:** what was offered, what appeared, the name and type if shown, the pixel size, and whether it looked sharp and the right size.

### A. Slack, first

1. `png`: does it attach, and under what name?
2. `file` with WebP, JXL, and HEIC in turn: does each attach, and does the draft show a preview?
3. `file+png`, then `png+file`: does the file win both times?
4. `tiff`: does it attach as a PNG?
5. `file` with a GIF, then an MP4 or MOV: does each attach, and does the GIF move?
6. With the owner's agreement only, send 1 and 2 to a private channel. Does the recipient see a preview for each format, on desktop and phone?

### B. The other apps

Run `png`, `file` with WebP, `file` with JXL, `file+png`, `file` with a GIF, and `file` with a video in each:

7. Chrome and Safari: a page that accepts pasted images, such as a GitHub comment draft, and a plain text field.
8. Messages: the draft message field.
9. Mail: a rich text draft and a plain text draft. Is the picture inline or attached?
10. Notes: a new note.
11. Preview: File > New from Clipboard. Is it enabled, and what pixel size opens?
12. Finder: paste into an empty folder. Does `png` create anything? Does `file` copy the file?
13. Terminal, and any other terminal the owner uses: does `file` paste the path, and does `png` do nothing?

### C. Lifetime

Run these in Slack, Chrome, Safari, and Notes:

14. `png`, after the script has ended. It ends straight away, so this is the quit test.
15. `file`, then delete the file before pasting. Is there an error, an empty attachment, or silence?
16. `file+png`, then delete the file before pasting. Does the PNG ever appear?
17. `file`, paste, then delete the file while the draft is open. Does the draft survive?
18. `file`, paste, then move the file. Does the draft survive?

### D. Needs a signed, sandboxed test app

19. Copy a file URL to a temporary file inside the app's container, then paste it in Slack, Chrome, Safari, and Terminal. Does macOS ask about data from other apps?
20. Repeat with a file in a folder the user chose.

### E. Other devices

21. With Universal Clipboard on, copy `png` and paste on another device. Repeat with `file`.

### Script

Tested against a private pasteboard only.

```swift
// swift offer.swift <png|png+webp|tiff|file|file+png|png+file|two-items> [path to a file]
// PASTEBOARD=<name> writes to a private pasteboard instead of the clipboard.
import AppKit
import UniformTypeIdentifiers

func picture(_ label: String, _ type: UTType) -> Data {
  let context = CGContext(
    data: nil, width: 800, height: 400, bitsPerComponent: 8, bytesPerRow: 0,
    space: CGColorSpace(name: CGColorSpace.sRGB)!,
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
  NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
  NSColor.systemTeal.setFill()
  NSRect(x: 40, y: 40, width: 720, height: 320).fill()
  (label as NSString).draw(
    at: NSPoint(x: 80, y: 150),
    withAttributes: [.font: NSFont.boldSystemFont(ofSize: 96), .foregroundColor: NSColor.black])
  let data = NSMutableData()
  let destination = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil)!
  let retina = [kCGImagePropertyDPIWidth: 144, kCGImagePropertyDPIHeight: 144] as CFDictionary
  CGImageDestinationAddImage(destination, context.makeImage()!, retina)
  precondition(CGImageDestinationFinalize(destination))
  return data as Data
}

let mode = CommandLine.arguments[1]
let file = CommandLine.arguments.dropFirst(2).first.map { URL(filePath: $0).absoluteURL }
let fileItem = NSPasteboardItem(), item = NSPasteboardItem()
func addPNG() { item.setData(picture("RAW PNG", .png), forType: .png) }
func addFile(to item: NSPasteboardItem) { item.setString(file!.absoluteString, forType: .fileURL) }

switch mode {
case "png": addPNG()
case "png+webp":
  addPNG()
  item.setData(try! Data(contentsOf: file!), forType: .init(UTType.webP.identifier))
case "tiff": item.setData(picture("RAW TIFF", .tiff), forType: .tiff)
case "file": addFile(to: item)
case "file+png": addFile(to: item); addPNG()
case "png+file": addPNG(); addFile(to: item)
case "two-items": addFile(to: fileItem); addPNG()
default: fatalError("unknown mode")
}

let name = ProcessInfo.processInfo.environment["PASTEBOARD"]
let pasteboard = name.map { NSPasteboard(name: .init($0)) } ?? .general
pasteboard.clearContents()
precondition(pasteboard.writeObjects(mode == "two-items" ? [fileItem, item] : [item]))
print((pasteboard.pasteboardItems ?? []).map { $0.types.map(\.rawValue) })
```
