# GIF encoders and their licences

Research for [Compare GIF encoders and their licences](https://github.com/brzzdev/SimpleShot/issues/5), December 2026. This isn't legal advice.

## Answer

- **Quality:** on a made-up interface Recording, both encoders keep text sharp. ImageIO shows visible bands in gradients and shadows; gifski at quality 90 doesn't, but adds faint specks. ImageIO uses one 256-colour palette for the whole GIF, so it gets worse as a Recording shows more colours.
- **Size:** on that Recording, ImageIO's file is 13–19% smaller than gifski's at quality 90, and about 10% smaller than at 80. ImageIO has no quality setting that affects GIFs; gifski does.
- **Speed:** both encode faster than the Recording plays. gifski uses about 7 times the processor time, spread over many cores.
- **Memory:** this is ImageIO's weak point. It holds every frame until the end: 2.1 GB for 6 seconds at 1600 × 1000, and 4.2 GB for 12 seconds. gifski stayed at about 0.9 GB for both.
- **Licence, without gifski:** AGPL code that SimpleShot's owner wrote doesn't stop the owner shipping a build that includes a dependency whose source isn't public. But recipients couldn't redistribute that build under the plain AGPL, so the FSF suggests adding an explicit permission. The dependency's own terms must also allow it to be shipped.
- **Licence, with gifski linked in:** the AGPL then binds the owner too. A public build would have to come with source for the closed dependency, and only gifski's author can waive that.
- **gifski as a separate program:** the FSF says programs that talk through pipes and command-line arguments are "normally" separate, which would leave the rest of the app outside gifski's licence. It also says a court would decide. gifski's author has said nothing public that I found about this arrangement.
- **Nothing here blocks private builds.** All of it starts with the first copy given to someone else.

## Encoders

### How they were measured

- Apple M4 Max, 36 GB, macOS 27.3.1. gifski 1.35.0, built from [`61ac230`](https://github.com/ImageOptim/gifski/tree/61ac230f65374c70f238cb35f9247cd22b4672f1) with its default features, and linked as a static library.
- The **interface** sample is a drawn window over a gradient, with a list that scrolls, rests, and scrolls back while a pointer moves. It has 120 frames at 20 frames per second, so 6 seconds. It was drawn at 800 × 500 and again at 1600 × 1000, which is the same window at Retina scale.
- The **changing** sample is one second of that interface, then five one-second gradients with different colours. It tests the single palette.
- Both encoders got the same uncompressed frames from the same Swift program ([script](#scripts)).
- Times are the best of at least three runs. Other work was running on the Mac (load average 18–45), so trust processor time over elapsed time.
- PSNR and SSIM compare every decoded frame with its source. Higher is better.

### Results

| Sample | Encoder | Size | PSNR | SSIM | Elapsed | Processor time | Peak memory |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Interface, 800 × 500 | ImageIO | 1.61 MB | 44.6 dB | 0.989 | 0.45 s | 0.4 s | 536 MB |
| | gifski, quality 100 | 2.34 MB | 48.8 dB | 0.994 | 0.66 s | 3.5 s | about 175 MB |
| | gifski, quality 90 | 1.98 MB | 45.6 dB | 0.987 | 0.48 s | 2.9 s | about 170 MB |
| | gifski, quality 80 | 1.82 MB | 44.6 dB | 0.985 | 0.35 s | 2.3 s | about 170 MB |
| | gifski, quality 60 | 1.32 MB | 40.6 dB | 0.981 | 0.31 s | 2.1 s | about 175 MB |
| Interface, 1600 × 1000 | ImageIO | 4.33 MB | 45.0 dB | 0.990 | 1.8 s | 1.6 s | 2,122 MB |
| | gifski, quality 100 | 5.98 MB | 49.2 dB | 0.992 | 2.0 s | 12.9 s | about 875 MB |
| | gifski, quality 90 | 5.04 MB | 46.3 dB | 0.984 | 1.4 s | 10.6 s | about 910 MB |
| | gifski, quality 80 | 4.75 MB | 45.7 dB | 0.984 | 1.2 s | 8.1 s | about 840 MB |
| | gifski, quality 60 | 3.59 MB | 41.8 dB | 0.983 | 1.2 s | 7.4 s | about 820 MB |
| Same, 12 seconds | ImageIO | 8.10 MB | 45.0 dB | 0.990 | 6.0 s | 3.5 s | 4,239 MB |
| | gifski, quality 90 | 9.34 MB | 46.4 dB | 0.985 | 5.4 s | 23.0 s | about 930 MB |
| Changing, 800 × 500 | ImageIO | 3.59 MB | 38.4 dB | 0.956 | not timed | not timed | not measured |
| | gifski, quality 90 | 4.58 MB | 44.6 dB | 0.985 | not timed | not timed | not measured |

A sample made only of moving gradients in one fixed set of colours went the other way: ImageIO scored 48.0 dB at 7.87 MB, and gifski at quality 90 scored 43.1 dB at 5.76 MB. ImageIO's palette isn't always the worse one. It suffers when one GIF has to cover many colours.

### What the numbers don't show

I compared enlarged crops by eye:

- **Text** looks the same in both.
- **ImageIO** turns the title bar's soft gradient into three flat bands, and leaves stepped edges in the background and window shadow.
- **gifski at 90** keeps those gradients smooth, with faint specks on flat white and grey.
- **gifski at 60** shows obvious dots inside some coloured shapes.

### How each one behaves

**ImageIO**

- It wrote one shared 256-colour palette and no per-frame palettes. It already stores only the changed rectangle of each frame.
- Memory grows with length, at about 17.7 MB per 1600 × 1000 frame. Extending that line, a minute at 20 frames per second would need about 21 GB, or 5 GB at 800 × 500. Backing the frames with a mapped file cut the 6-second case from 2.1 GB to 1.35 GB, but it would still grow.
- [`kCGImageDestinationLossyCompressionQuality`](https://developer.apple.com/documentation/imageio/kcgimagedestinationlossycompressionquality) had no effect: 0.1 and 0.9 gave byte-identical files.
- Apple's [documentation](https://developer.apple.com/documentation/imageio/kcgimagepropertygifdelaytime) says delays under 0.1 s are raised to 0.1 s. In these files, 0.02 s to 0.05 s were written as asked.
- GIF delays are whole hundredths of a second. Asked for 30 frames per second, ImageIO wrote 0.03 s for every frame, so 4 seconds plays in 3.6. SimpleShot would have to vary the delays itself.

**gifski**

- It writes a palette per frame and spreads its dithering over time, which is what its [README](https://github.com/ImageOptim/gifski/blob/61ac230f65374c70f238cb35f9247cd22b4672f1/README.md) describes.
- It takes a timestamp for each frame, and at 30 frames per second mixed 0.03 s and 0.04 s delays to keep the right length.
- **It shrinks large frames unless told not to.** With no size set, the 1600 × 1000 sample came out at 800 × 500. The rule is in [`dimensions_for_image`](https://github.com/ImageOptim/gifski/blob/61ac230f65374c70f238cb35f9247cd22b4672f1/src/lib.rs#L370).

At 60 frames per second both wrote 0.02 s delays, which is 50 frames per second.

### Packaging

| | ImageIO | gifski, linked in | gifski, separate program |
| --- | --- | --- | --- |
| Adds to the app | Nothing | About 1.8 MB (arm64) | 1.2 MB (arm64) |
| Build needs | Nothing | Rust, or a prebuilt library | Rust, or a prebuilt program |
| Signing | Nothing | Part of the app's own binary | Its own signature |
| Input | Images | Raw pixels through a [C interface](https://github.com/ImageOptim/gifski/blob/61ac230f65374c70f238cb35f9247cd22b4672f1/gifski.h) | PNG files or a Y4M video stream |

For the separate program:

- Apple's [guide to embedding a helper tool](https://developer.apple.com/documentation/xcode/embedding-a-helper-tool-in-a-sandboxed-app) covers tools from "an external build system", and says the same process works for Developer ID. A sandboxed tool gets exactly two entitlements, `com.apple.security.app-sandbox` and `com.apple.security.inherit`.
- [Notarising](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution) needs valid signatures and the hardened runtime on every executable. gifski ran normally with an ad hoc signature and the hardened runtime on.
- Piping full-colour (4:4:4) Y4M to it lost little: 44.9 dB, against 45.6 dB through the library. The more common 4:2:0 lost more, at 41.8 dB.

The existing [Gifski Mac app](https://github.com/sindresorhus/Gifski) needs Rust installed to build. Its own code is MIT, and it lists its licence as "MIT (the Mac app) + gifski library license".

## Licences

### What the texts say

From the [AGPL-3.0](https://www.gnu.org/licenses/agpl-3.0.html):

> **Section 1.** The "Corresponding Source" for a work in object code form means all the source code needed to generate, install, and (for an executable work) run the object code and to modify the work […] For example, Corresponding Source includes […] the source code for shared libraries and dynamically linked subprograms that the work is specifically designed to require, such as by intimate data communication or control flow between those subprograms and other parts of the work.

> **Section 2.** You may make, run and propagate covered works that you do not convey, without conditions so long as your license otherwise remains in force.

> **Section 5(c).** You must license the entire work, as a whole, under this License to anyone who comes into possession of a copy. This License will therefore apply […] to the whole of the work, and all its parts, regardless of how they are packaged.

> **Section 5, aggregates.** A compilation of a covered work with other separate and independent works, which are not by their nature extensions of the covered work, and which are not combined with it such as to form a larger program, in or on a volume of a storage or distribution medium, is called an "aggregate" […] Inclusion of a covered work in an aggregate does not cause this License to apply to the other parts of the aggregate.

> **Section 6.** You may convey a covered work in object code form under the terms of sections 4 and 5, provided that you also convey the machine-readable Corresponding Source under the terms of this License, in one of these ways: […] (d) Convey the object code by offering access from a designated place (gratis or for a charge), and offer equivalent access to the Corresponding Source in the same way through the same place at no further charge.

> **Section 7.** You may place additional permissions on material, added by you to a covered work, for which you have or can give appropriate copyright permission.

> **Section 12.** If you cannot convey a covered work so as to satisfy simultaneously your obligations under this License and any other pertinent obligations, then as a consequence you may not convey it at all.

Section 1 also exempts "System Libraries", the parts that come with the operating system.

From the [GNU project's FAQ](https://www.gnu.org/licenses/gpl-faq.html), which is written about the GPL:

> **[DeveloperViolate](https://www.gnu.org/licenses/gpl-faq.html#DeveloperViolate).** The developer itself is not bound by it, so no matter what the developer does, this is not a "violation" of the GPL.

> **[GPLIncompatibleLibs](https://www.gnu.org/licenses/gpl-faq.html#GPLIncompatibleLibs).** If you want your program to link against a library not covered by the system library exception, you need to provide permission to do that. […] if you want to use parts of other GPL-covered programs by other authors in your code, you cannot authorize the exception for them. You have to get the approval of the copyright holders of those programs.

> **[MereAggregation](https://www.gnu.org/licenses/gpl-faq.html#MereAggregation).** Where's the line between two separate programs, and one program with two parts? This is a legal question, which ultimately judges will decide. […] pipes, sockets and command-line arguments are communication mechanisms normally used between two separate programs. […] But if the semantics of the communication are intimate enough, exchanging complex internal data structures, that too could be a basis to consider the two parts as combined into a larger program.

> **[GPLPlugins](https://www.gnu.org/licenses/gpl-faq.html#GPLPlugins).** A main program that uses simple fork and exec to invoke plug-ins and does not establish intimate communication between them results in the plug-ins being a separate program.

> **[GPLInProprietarySystem](https://www.gnu.org/licenses/gpl-faq.html#GPLInProprietarySystem).** […] you must make sure that the free and nonfree programs communicate at arms length, that they are not combined in a way that would make them effectively a single program.

### What gifski's author says

- [README](https://github.com/ImageOptim/gifski/blob/61ac230f65374c70f238cb35f9247cd22b4672f1/README.md#license): "AGPL 3 or later. I can offer alternative licensing options, including commercial licenses. Let me know if you'd like to use it in a product incompatible with this license."
- [LICENSE](https://github.com/ImageOptim/gifski/blob/61ac230f65374c70f238cb35f9247cd22b4672f1/LICENSE) is the unmodified AGPL text, with no exception or offer of its own.
- [Issue 1](https://github.com/ImageOptim/gifski/issues/1), 2017: "It's AGPL 3 or later, but I'm happy to give exceptions if that license doesn't suit you."
- [gif.ski](https://gif.ski): "You can use it in Free Software or license for use in a closed-source application or a service."
- The [commercial licence page](https://supso.org/projects/pngquant) lists $950 a year for "Just me", and says it includes gifski.

gifski also contains [libimagequant](https://github.com/ImageOptim/libimagequant#license) by the same author, under GPL-3.0-or-later or a commercial licence. An exception for gifski would need to cover both. Its [older code](https://gif.ski/license.html) carries notices that must appear in a release's documentation. gifski's other Rust dependencies declare permissive licences.

### What Point-Free says

TCA 2 is the dependency whose source isn't public. It is in private beta.

- The [beta previews page](https://www.pointfree.co/beta-previews) offers "early access to the next generation of Point-Free libraries before they go public". It lists three earlier betas as now "publicly available".
- The [announcement](https://www.pointfree.co/blog/posts/204-introducing-point-free-beta-previews) tells members that "you can pull the library into your projects immediately".
- A [November 2026 post](https://www.pointfree.co/blog/posts/235-black-friday-save-30-on-point-free) lists it under "Coming in 2027", among planned content. It says "we can't wait to get it into the hands of everyone", and gives no release date.

None of those pages says whether an app containing the beta may be released to the public, or what licence version 2 will have.

### What that seems to mean

This part is my reading of the texts above.

| Public release contains | Does the AGPL allow it? | Who can clear the way |
| --- | --- | --- |
| ImageIO + private TCA 2 | The owner can ship it. Recipients can't pass it on unless the licence has an added permission. | The owner adds the permission. Point-Free's terms must allow shipping. |
| gifski linked in + private TCA 2 | No. TCA 2 looks like a linked part the app is "specifically designed to require", and its source can't be offered. | gifski's author, through an exception or a commercial licence. Point-Free's terms must allow shipping. |
| gifski as a separate program + private TCA 2 | Probably, if the two stay at arm's length. This is the FSF's view, not a ruling. | As in the first row. Asking gifski's author would remove the doubt. |
| Either encoder + public TCA 2 | Yes, if its licence is AGPL-compatible and the exact version used is available. | Nobody, once that is true. |

More detail on each point:

- **The licence can't fix the dependency's terms.** AGPL permissions cover only what SimpleShot's owner and contributors wrote. The right to ship the closed library has to come from Point-Free.
- **The added permission** is a section 7 note naming the library. The FAQ has a template for the GPL, and says which sentence to drop when not everyone can distribute the library's source. It would need adapting for the AGPL.
- **Publishing source alone** is different. Section 6 is about builds, so a public repository doesn't trigger it, but any downloadable build does, including one from CI.
- **Outside contributions** make the owner a licensee of someone else's AGPL code. The permission should be in place before accepting any, so they arrive under the same terms.
- **Beta access isn't an offer of source.** Section 6(d) wants equivalent access "at no further charge", and only paying members can open the beta repository.
- **At arm's length** here means starting the program with ordinary arguments, sending it a standard video stream, and reading back a GIF. Shared memory or a custom protocol would weaken the case.
- **A separate gifski still has its own duties:** include its licence and notices, and offer the source for the exact version shipped.
- **Source must match every release.** The FAQ says sources "must correspond exactly to the binaries", so each Sparkle update needs its own tag.
- **The GIFs are unaffected.** Section 2 covers output only if the output itself is a covered work.

## Not verified

- The live gnu.org pages. The site didn't answer from this Mac, so the AGPL and FAQ quotes come from the Internet Archive's copies.
- What Point-Free's beta terms say about shipping, and what licence TCA 2 will have. I found no public statement of either.
- Whether gifski's author accepts the separate program arrangement, or would give a free exception.
- What the commercial licence says. I read its sales page, not the contract.
- A real Recording, a slower Mac, or anything longer than 12 seconds. The 21 GB figure is an estimate.
- gifski running inside a sandboxed, notarised app. I tested only a signed command-line copy.
- How the GIFs look in Slack or browsers.
- Other encoders. An own GIF writer in Swift would avoid both limits, but would be real work.

## For the owner to decide

1. **Will there be a public release before TCA 2 is public?** If not, linking gifski is simple. If so, Point-Free's permission is needed whichever encoder is used.
2. **How long can a GIF be?** ImageIO needs a limit on length or size, or it can run out of memory.
3. **Is banding in gradients acceptable** in exchange for no Rust, no extra licence, and smaller files?
4. **Is AGPL still the right licence** if it needs an added permission until TCA 2 is public?

**Recommendation:** if public releases will wait for TCA 2, link gifski at quality 90, with the size always set. If they won't, ask Point-Free about shipping and gifski's author for a written exception, and keep the separate program as the fallback. ImageIO suits only short GIFs.

## Scripts

The samples are uncompressed 8-bit BGRA frames in one file. `encode` was built twice: `swiftc -O encode.swift`, and again with `-D GIFSKI -import-objc-header gifski.h libgifski.a`. Memory and processor time come from `/usr/bin/time -l`.

<details>
<summary><code>encode.swift</code></summary>

```swift
// Usage: encode <imageio|gifski> <frames.bgra> <width> <height> <fps> <out.gif> [quality]
import Foundation
import ImageIO
import UniformTypeIdentifiers

let args = CommandLine.arguments
let mode = args[1], width = Int(args[3])!, height = Int(args[4])!, fps = Double(args[5])!, out = args[6]
let frameBytes = width * height * 4
let fd = open(args[2], O_RDONLY)
var info = stat()
fstat(fd, &info)
let count = Int(info.st_size) / frameBytes
let frames = mmap(nil, Int(info.st_size), PROT_READ, MAP_PRIVATE, fd, 0)!
let start = ContinuousClock.now

if mode == "gifski" {
  #if GIFSKI
    var settings = GifskiSettings()
    settings.quality = UInt8(args[7])!
    settings.width = UInt32(width)
    settings.height = UInt32(height)
    let encoder = gifski_new(&settings)!
    precondition(gifski_set_file_output(encoder, out) == GIFSKI_OK)
    let rgb = UnsafeMutablePointer<UInt8>.allocate(capacity: width * height * 3)
    for i in 0..<count {
      let bgra = (frames + i * frameBytes).assumingMemoryBound(to: UInt8.self)
      for j in 0..<(width * height) {
        rgb[j * 3] = bgra[j * 4 + 2]
        rgb[j * 3 + 1] = bgra[j * 4 + 1]
        rgb[j * 3 + 2] = bgra[j * 4]
      }
      precondition(gifski_add_frame_rgb(encoder, UInt32(i), UInt32(width), UInt32(width * 3), UInt32(height), rgb, Double(i) / fps) == GIFSKI_OK)
    }
    precondition(gifski_finish(encoder) == GIFSKI_OK)
  #endif
} else {
  let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
  let destination = CGImageDestinationCreateWithURL(URL(fileURLWithPath: out) as CFURL, UTType.gif.identifier as CFString, count, nil)!
  CGImageDestinationSetProperties(destination, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
  let properties = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 1 / fps]] as CFDictionary
  for i in 0..<count {
    autoreleasepool {
      let data = Data(bytes: frames + i * frameBytes, count: frameBytes)
      let image = CGImage(
        width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: bitmapInfo, provider: CGDataProvider(data: data as CFData)!,
        decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
      CGImageDestinationAddImage(destination, image, properties)
    }
  }
  precondition(CGImageDestinationFinalize(destination))
}
print("\(mode) \(count) frames, wall \(ContinuousClock.now - start)")
```

</details>

<details>
<summary><code>render.swift</code>, the interface sample</summary>

```swift
// Usage: render <outdir> <width> <height> <frames>
import AppKit

let args = CommandLine.arguments
let width = Int(args[2])!, height = Int(args[3])!, count = Int(args[4])!
let scale = CGFloat(width) / 800
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let info = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
let words = ["layout", "window", "button", "scroll", "render", "pointer", "frame", "colour", "palette", "toolbar", "sidebar", "gradient", "sample", "invoice", "draft", "harbour", "lantern", "orchard", "violet", "copper"]

var seed: UInt64 = 42
func random(_ n: Int) -> Int {
  seed = seed &* 6364136223846793005 &+ 1442695040888963407
  return Int((seed >> 33) % UInt64(n))
}
func ease(_ t: CGFloat) -> CGFloat { let x = min(max(t, 0), 1); return x * x * (3 - 2 * x) }
func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> NSColor { NSColor(srgbRed: r, green: g, blue: b, alpha: 1) }
func text(_ string: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ color: NSColor, _ weight: NSFont.Weight = .regular) {
  (string as NSString).draw(at: NSPoint(x: x, y: y), withAttributes: [.font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color])
}

let rows = (0..<60).map { i in
  (title: "Item \(i + 1)", detail: (0..<9).map { _ in words[random(words.count)] }.joined(separator: " "), color: NSColor(hue: CGFloat(random(360)) / 360, saturation: 0.65, brightness: 0.85, alpha: 1))
}

let path = args[1] + "/frames.bgra"
FileManager.default.createFile(atPath: path, contents: nil)
let file = FileHandle(forWritingAtPath: path)!

for f in 0..<count {
  autoreleasepool {
    let t = CGFloat(f) / CGFloat(count)
    let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: space, bitmapInfo: info)!
    ctx.translateBy(x: 0, y: CGFloat(height))
    ctx.scaleBy(x: scale, y: -scale)
    NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)

    // A colourful gradient behind a window with a shadow.
    NSGradient(colors: [rgb(0.16, 0.22, 0.55), rgb(0.85, 0.45, 0.55), rgb(0.98, 0.8, 0.5)])!.draw(in: NSRect(x: 0, y: 0, width: 800, height: 500), angle: 32)
    let window = NSBezierPath(roundedRect: NSRect(x: 40, y: 30, width: 720, height: 440), xRadius: 12, yRadius: 12)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -8 * scale), blur: 24 * scale, color: NSColor.black.withAlphaComponent(0.4).cgColor)
    NSColor.white.setFill()
    window.fill()
    ctx.restoreGState()

    ctx.saveGState()
    window.addClip()
    rgb(0.93, 0.94, 0.96).setFill()
    NSRect(x: 40, y: 30, width: 170, height: 440).fill()
    for i in 0..<9 {
      let y = 88 + CGFloat(i) * 30
      if i == 2 {
        rgb(0.2, 0.45, 0.95).setFill()
        NSBezierPath(roundedRect: NSRect(x: 50, y: y, width: 150, height: 26), xRadius: 6, yRadius: 6).fill()
      }
      text("Folder \(i + 1)", 62, y + 4, 13, i == 2 ? .white : .darkGray)
    }

    // The list scrolls down, rests, then scrolls part of the way back.
    let offset = (900 * ease(t / 0.35) - 400 * ease((t - 0.55) / 0.25)).rounded()
    ctx.saveGState()
    NSBezierPath(rect: NSRect(x: 210, y: 76, width: 550, height: 394)).addClip()
    for (i, row) in rows.enumerated() {
      let y = 80 + CGFloat(i) * 48 - offset
      if y < 20 || y > 480 { continue }
      row.color.setFill()
      NSBezierPath(ovalIn: NSRect(x: 224, y: y + 8, width: 28, height: 28)).fill()
      text(row.title, 264, y + 4, 13, .black, .semibold)
      text(row.detail, 264, y + 22, 11.5, .gray)
      NSColor(white: 0.88, alpha: 1).setFill()
      NSRect(x: 264, y: y + 46, width: 496, height: 1).fill()
    }
    ctx.restoreGState()

    NSGradient(starting: NSColor(white: 0.99, alpha: 1), ending: NSColor(white: 0.91, alpha: 1))!.draw(in: NSRect(x: 40, y: 30, width: 720, height: 46), angle: 90)
    for (i, color) in [NSColor.systemRed, .systemYellow, .systemGreen].enumerated() {
      color.setFill()
      NSBezierPath(ovalIn: NSRect(x: 54 + CGFloat(i) * 20, y: 46, width: 12, height: 12)).fill()
    }
    text("Sample Library", 340, 44, 14, .black, .semibold)
    ctx.restoreGState()

    let tip = CGPoint(x: 420 + 260 * sin(t * 6.28), y: 260 + 150 * sin(t * 12.56 + 0.6))
    let points: [(CGFloat, CGFloat)] = [(0, 0), (0, 17), (4, 13.5), (6.7, 19.5), (9.3, 18.3), (6.6, 12.5), (12, 12)]
    let arrow = NSBezierPath()
    arrow.move(to: tip)
    for (x, y) in points.dropFirst() { arrow.line(to: NSPoint(x: tip.x + x, y: tip.y + y)) }
    arrow.close()
    arrow.lineWidth = 2
    NSColor.white.setStroke()
    arrow.stroke()
    NSColor.black.setFill()
    arrow.fill()

    file.write(Data(bytes: ctx.data!, count: width * height * 4))
  }
}
```

</details>

The gradients in the changing sample came from ffmpeg, with seeds 11, 22, 33, 44, and 55:

```sh
ffmpeg -f lavfi -i "gradients=s=800x500:r=20:d=1:n=8:speed=0.05:seed=11" \
  -vf format=rgb24,format=bgra -f rawvideo -
```
