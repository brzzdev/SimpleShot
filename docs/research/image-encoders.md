# Encoding JXL, WebP, and HEIC

Research for [Compare ways to encode JXL, WebP, and HEIC](https://github.com/brzzdev/SimpleShot/issues/4). Measured on 29 December 2026 on macOS 27.3.1 with Xcode 27.3, libjxl 0.13.0, and libwebp 1.6.0. Every image is made up.

## Answer

- **HEIC needs no library.** ImageIO writes it in about 50 ms. Below quality 1.0 it halves the colour resolution, which dulls small coloured text. At 1.0 it keeps full colour, but the photographic image grows to 9.5 MB.
- **JXL and WebP need libjxl and libwebp.** Both link statically into a sandboxed Tuist app with the hardened runtime, leaving no extra binary to sign. libwebp has a current SwiftPM source package. For libjxl, the current choices are an xcframework we build ourselves or a small third-party project's prebuilt one.
- **JXL at quality 90, effort 4 takes about 55 ms** and gives 0.9 to 1.2 MB files. WebP at quality 90, method 6, sharp YUV gives 0.7 to 1.2 MB files, but takes 0.7 to 1.2 s.
- **One JXL setting matters more than effort: patches.** Patches store a repeated shape, such as a letter, once. libjxl leaves them off for images this size. Turning them on cut the text image from 903 KB to 310 KB and the mixed one from 1,230 KB to 905 KB, with slightly better scores, for about 0.1 to 0.5 s more.
- **Text is often smaller lossless.** Lossless WebP took 397 KB and lossless JXL with patches 194 KB, both under their quality 90 files without patches. For the photographic image, lossless is eight to ten times larger.
- **sRGB and transparency survive in all three**, read back through ImageIO. HEIC alpha moved by up to 4 levels out of 255. JXL and WebP alpha was exact.
- **JXL opens in Preview, Quick Look, Safari 17, Chrome 155, and Firefox 158.** Edge doesn't support it, and GitHub doesn't list it as an attachment type.

## Getting the encoders into the app

ImageIO's own list of writable types (`CGImageDestinationCopyTypeIdentifiers`) has `public.heic` and `public.avif`, but neither `public.jpeg-xl` nor `org.webmproject.webp`. Its readable list has all four.

[macOS 27 runs on Apple silicon](https://support.apple.com/127255), so only arm64 is needed. Xcode's Release build still tries x86_64 by default, so set `ARCHS=arm64` or build the library for both.

### libjxl

| Route | State | Trade-off |
| --- | --- | --- |
| Build a static xcframework from the upstream tag | Tried, works. 24 s to compile | We own a short CMake script and update it for each release |
| [TimOliver/libjxl-cocoa](https://github.com/TimOliver/libjxl-cocoa), prebuilt | 0.13.0, static or dynamic, macOS 13+, BSD-3-Clause | A personal project with one star. The xcframework is unsigned, so trust rests on the SwiftPM checksum. Inspected, not linked |
| [SDWebImage/libjxl-Xcode](https://github.com/SDWebImage/libjxl-Xcode), source | Builds here in 19 s | Stuck on 0.10.4 from November 2024. Upstream has [fixed CVEs since](https://github.com/libjxl/libjxl/blob/v0.13.0/CHANGELOG.md) |
| [awxkee/jxl-coder-swift](https://github.com/awxkee/jxl-coder-swift) | Active, BSD-3-Clause, Swift API | Version 2 encodes with a different, Rust encoder (jixel). These measurements don't apply to it |
| Bundle `cjxl` as a helper | Not tried | Needs its own signature and [sandbox-inherit entitlements](https://developer.apple.com/documentation/xcode/embedding-a-helper-tool-in-a-sandboxed-app), plus a temporary PNG that takes 130 to 280 ms to write |
| Embed Homebrew's libraries | Inspected, a poor fit | The installed libjxl requires macOS 27.2, and brings separate Highway and Brotli libraries |

Most of the listed security fixes concern decoding. SimpleShot would only encode, which lowers its exposure, but 0.13.0 also hardens the encoder and updates Brotli for a CVE.

### libwebp

[SDWebImage/libwebp-Xcode](https://github.com/SDWebImage/libwebp-Xcode) 1.6.0 compiles the upstream source, including sharp YUV and the ICC muxer. The benchmark and the Tuist app both used it. [Swift-WebP](https://github.com/ainame/Swift-WebP) (MIT) is a Swift wrapper over the same package. The calls needed are few enough to make directly.

### Tuist, signing, and size

A throwaway Tuist 4 app took the self-built libjxl as `.xcframework(path:)` and libwebp as `.external(name:)`. With the App Sandbox and hardened runtime on and an ad hoc signature:

- it built, passed `codesign --verify --strict --deep`, ran, and created a JXL encoder;
- it linked only system libraries, so the app's own signature covers both encoders.

Notarising needs a Developer ID certificate, so that was not tested. Apple's [notarisation guidance](https://developer.apple.com/documentation/security/resolving-common-notarization-issues) uses the same strict `codesign` check.

The stripped benchmark program, with both encoders and their dependencies, is 5.6 MB.

### Licences

| Code | Licence |
| --- | --- |
| [libjxl](https://github.com/libjxl/libjxl/blob/v0.13.0/LICENSE) | BSD-3-Clause, plus a [patent grant](https://github.com/libjxl/libjxl/blob/v0.13.0/PATENTS) |
| [libwebp](https://github.com/webmproject/libwebp/blob/v1.6.0/COPYING) | BSD-3-Clause, plus a [patent grant](https://github.com/webmproject/libwebp/blob/v1.6.0/PATENTS) |
| [Highway](https://github.com/google/highway/blob/master/LICENSE) (in libjxl) | Apache-2.0 or BSD-3-Clause |
| [Brotli](https://github.com/google/brotli/blob/master/LICENSE) (in libjxl) | MIT |
| [skcms](https://github.com/google/skcms/blob/main/LICENSE) (in libjxl) | BSD-3-Clause |
| ImageIO | Part of macOS |

All are permissive. Each library's notice has to ship with the app, so it needs an acknowledgements file. The Apache foundation says [Apache-2.0 code can go into GPLv3 projects](https://www.apache.org/licenses/GPL-compatibility.html). Compatibility with AGPL-3.0 wasn't checked against the GNU project's own list, which wouldn't load.

## Speed, size, and quality

Three images at 3456 × 2234 pixels, the full size of a 16-inch MacBook Pro display:

- **Text:** a code editor, a document, and a table, using a 4,000-word invented vocabulary
- **Photographic:** a generated landscape with clouds, foliage, reflections, and sensor noise
- **Mixed:** two windows with shadows over that landscape

Times run from pixels in memory to encoded bytes in memory, inside one Swift process. Each is the best of at least five runs, except slow settings, which stopped after 12 s. The machine was an M4 Max with 14 cores, busy with other work (load 8 to 28), so differences under about 20% mean little.

Quality is [SSIMULACRA 2](https://github.com/libjxl/libjxl/blob/v0.13.0/tools/ssimulacra2_main.cc) from libjxl's own tool, where higher is better. Its authors describe 80 as indistinguishable side by side, 85 as indistinguishable in a flip test, and 90 as visually lossless. Every file was decoded by ImageIO first. Decoding a JXL with `djxl` and a WebP with `dwebp` for the text image scored within 0.1.

Each cell is **size, time, score**. Starting points are in bold.

| Setting | Text | Photographic | Mixed |
| --- | --- | --- | --- |
| JXL q80 e4 | 644 KB, 71 ms, 79 | 622 KB, 65 ms, 74 | 799 KB, 57 ms, 75 |
| **JXL q90 e4** | 903 KB, 53 ms, 85 | 1,079 KB, 53 ms, 82 | 1,230 KB, 56 ms, 83 |
| JXL q90 e4 + patches | 310 KB, 513 ms, 88 | 1,061 KB, 148 ms, 82 | 905 KB, 366 ms, 84 |
| JXL q90 e7 | 870 KB, 273 ms, 87 | 1,106 KB, 262 ms, 84 | 1,199 KB, 277 ms, 85 |
| JXL q90 e7 + patches | 326 KB, 783 ms, 90 | 1,093 KB, 366 ms, 84 | 913 KB, 637 ms, 86 |
| JXL q95 e4 | 1,155 KB, 51 ms, 89 | 1,894 KB, 66 ms, 87 | 1,826 KB, 64 ms, 88 |
| JXL q95 e4 + patches | 416 KB, 512 ms, 90 | 1,866 KB, 182 ms, 87 | 1,420 KB, 390 ms, 88 |
| JXL lossless e7 | 793 KB, 230 ms | 10,521 KB, 659 ms | 5,775 KB, 485 ms |
| JXL lossless e5 + patches | 194 KB, 1,075 ms | 10,835 KB, 1,716 ms | 5,668 KB, 1,526 ms |
| WebP q80 m6 sharp | 505 KB, 721 ms, 83 | 610 KB, 887 ms, 68 | 711 KB, 1,161 ms, 74 |
| WebP q90 m6, not sharp | 628 KB, 465 ms, 80 | 978 KB, 823 ms, 72 | 997 KB, 837 ms, 73 |
| WebP q90 m4 sharp | 661 KB, 535 ms, 86 | 1,374 KB, 739 ms, 80 | 1,205 KB, 647 ms, 81 |
| **WebP q90 m6 sharp** | 652 KB, 723 ms, 86 | 1,244 KB, 1,237 ms, 80 | 1,139 KB, 1,032 ms, 80 |
| WebP q95 m6 sharp | 815 KB, 759 ms, 87 | 2,339 KB, 1,718 ms, 86 | 1,737 KB, 1,260 ms, 86 |
| WebP lossless, level 3 | 397 KB, 233 ms | 10,328 KB, 1,261 ms | 5,651 KB, 1,449 ms |
| HEIC 0.8 | 668 KB, 58 ms, 79 | 1,268 KB, 51 ms, 77 | 1,134 KB, 50 ms, 75 |
| HEIC 0.9 | 852 KB, 51 ms, 80 | 2,698 KB, 52 ms, 81 | 1,955 KB, 51 ms, 78 |
| HEIC 0.95 | 1,054 KB, 52 ms, 80 | 4,190 KB, 57 ms, 82 | 2,803 KB, 53 ms, 79 |
| HEIC 1.0 | 1,213 KB, 49 ms, 91 | 9,504 KB, 72 ms, 93 | 5,606 KB, 59 ms, 92 |
| PNG, for scale | 1,131 KB, 127 ms | 12,913 KB, 278 ms | 7,427 KB, 220 ms |

"Quality 90" isn't the same thing in each format. libjxl's header [says so directly](https://github.com/libjxl/libjxl/blob/v0.13.0/lib/include/jxl/encode.h#L1535-L1542).

### What stands out

**Patches.** For lossy images, libjxl [looks for patches only from effort 7](https://github.com/libjxl/libjxl/blob/v0.13.0/lib/jxl/enc_heuristics.cc#L1058-L1063). It also skips them when it encodes a large image in chunks, which it did here even at effort 7. [Setting patches to on](https://github.com/libjxl/libjxl/blob/v0.13.0/lib/jxl/enc_frame.cc#L1849) turns chunking off. With `cjxl`, peak memory on the text image rose from 270 MB to 691 MB. Effort 7 adds one to two points over effort 4, but patches save far more space on text.

**HEIC colour.** ImageIO wrote 4:2:0 chroma at every quality tried from 0.7 to 0.995, and 4:4:4 only at exactly 1.0. In an enlarged crop of small red text, HEIC 0.9 was plainly duller and greyer than the original, WebP with sharp YUV was slightly soft, and JXL and HEIC 1.0 kept the colour. That is why HEIC's text score barely moves between 0.8 and 0.95.

**Sharp YUV.** Lossy WebP is always 4:2:0. Sharp YUV adds roughly 0.2 to 0.4 s and gains 7 to 8 points. Method 6 over method 4 saves only 1 to 9% for about 35 to 65% more time.

**Threads.** JXL quality 90, effort 4 took about 120 ms on one thread, 60 to 65 ms on four, and 55 ms on fourteen. The files were identical.

## Colour and transparency

A 2400 × 1800 window with rounded corners and a soft shadow, encoded and read back with ImageIO:

| File | Reads back as | Largest alpha error |
| --- | --- | --- |
| JXL q90, JXL lossless | sRGB, with alpha | 0 |
| WebP q90, WebP lossless | sRGB, with alpha | 0 |
| HEIC 0.9, HEIC 1.0 | sRGB, with alpha | 4 of 255 |

In large flat patches of 16 colours, HEIC was within 2 levels per channel and WebP within 1. JXL quality 90 was within 6, except pure yellow at 11. Lossless files were exact.

How each file records sRGB:

- **JXL** stores it as a few header values, which `jxlinfo` reads back as sRGB.
- **WebP** stores nothing by default. The specification says readers [should assume sRGB](https://www.rfc-editor.org/rfc/rfc9649.html#section-2.7.1.4). Embedding the profile with libwebp's muxer worked and added about 3 KB.
- **HEIC** from ImageIO marks its primaries and transfer curve as unspecified and embeds no profile. ImageIO reads that as sRGB. Other decoders weren't tested.

Two things for the code: libjxl takes RGB or RGBA, so BGRA pixels need reordering, and alpha handling must match (these tests passed unpremultiplied pixels). WebP is limited to [16,383 pixels a side](https://github.com/webmproject/libwebp/blob/v1.6.0/src/webp/encode.h#L298).

## Where the files open

| Where | JXL | WebP | HEIC | Source |
| --- | --- | --- | --- | --- |
| Preview on macOS 27.3 | Yes | Yes | Yes | Declared in its `Info.plist` |
| Quick Look thumbnails on macOS 27.3 | Yes | Yes | Yes | `qlmanage -t`, including a JXL with alpha |
| Safari and web views | 17 | – | 17 | [WebKit](https://webkit.org/blog/14445/webkit-features-in-safari-17-0/), covering iOS 17 and macOS 12 to 14 |
| Chrome | 155, October 2026 | – | – | [Chrome](https://developer.chrome.com/blog/jpeg-xl-in-chrome) |
| Firefox | 158, October 2026 | – | – | [Release notes](https://www.firefox.com/en-US/firefox/158.0/releasenotes/) |
| Edge | No | – | – | [Web features explorer](https://web-platform-dx.github.io/web-features-explorer/features/jpegxl/) |
| GitHub attachments | Not listed | Not listed | Not listed | [GitHub](https://docs.github.com/en/get-started/writing-on-github/working-with-advanced-formatting/attaching-files) |
| Google Images | Not listed | Yes | Not listed | [Google](https://developers.google.com/search/docs/appearance/google-images) |
| OneDrive, SharePoint, and Teams previews | Not listed | Not listed | Yes | [Microsoft](https://support.microsoft.com/en-us/office/e054cd0f-8ef2-4ccb-937e-26e37419c5e4) |
| Slack previews | Not stated | Not stated | Not stated | [Slack](https://slack.com/help/articles/201330736-Add-files-to-Slack) gives size limits only |

A dash means not checked. The system's named type for JXL, `UTType.jpegxl`, exists from macOS 15.2 and iOS 18.2.

## Unverified

- **Real Screenshots.** Patches and lossless WebP gain from repeated letters on flat backgrounds. Real text over translucent or textured backgrounds should gain less.
- **Slower Macs.** An M1 will take longer, and the patch search is mostly single-threaded. HEIC times may depend on the hardware encoder.
- **Larger displays.** A 5K Screen has about twice the pixels, so expect roughly twice the time.
- **Files with patches outside ImageIO.** ImageIO decoded them exactly. Browsers weren't tested.
- **Slack and other apps** with real uploads. [Test pasting into Slack and other apps](https://github.com/brzzdev/SimpleShot/issues/16) covers some of this.
- **Notarisation**, and older versions of macOS and iOS opening the files.

## For the owner to decide

This feeds [Choose encoders and quality](https://github.com/brzzdev/SimpleShot/issues/10).

1. **Is up to half a second worth a much smaller JXL for text?** The file could save in the background after the shutter sound. *Recommendation:* JXL quality 90, effort 4, patches on. Without patches, the starting point is already fast and good.
2. **Is one fixed WebP setting enough?** Lossless is smaller and faster for text, but about eight times larger for photographs. Choosing per image means encoding twice or guessing. *Recommendation:* keep quality 90 with sharp YUV, and use method 4 unless 1 to 9% matters.
3. **What should HEIC mean?** Below 1.0, coloured text suffers. At 1.0, photographic Screenshots are large. "One fixed high quality" can't avoid both. *Recommendation:* 1.0, if HEIC stays an option.
4. **Who builds libjxl?** *Recommendation:* our own static xcframework from the upstream tag, checked against a recorded checksum, and libwebp from SDWebImage's package.
5. **Is JXL still the right default for sharing?** It opens on current Apple systems, Chrome, and Firefox, but GitHub, Google, and Microsoft don't list it.

## Reproducing the key parts

Building libjxl, with `brotli`, `highway`, and `skcms` checked out as submodules:

```sh
cmake -S libjxl -B build -G Ninja -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_OSX_ARCHITECTURES=arm64 -DCMAKE_OSX_DEPLOYMENT_TARGET=27.0 \
  -DBUILD_SHARED_LIBS=OFF -DBUILD_TESTING=OFF -DJPEGXL_ENABLE_TOOLS=OFF \
  -DJPEGXL_ENABLE_SKCMS=ON -DJPEGXL_ENABLE_OPENEXR=OFF -DJPEGXL_ENABLE_SJPEG=OFF \
  -DJPEGXL_ENABLE_TRANSCODE_JPEG=OFF -DCMAKE_INSTALL_PREFIX="$PWD/out"
ninja -C build install
cd out/lib && libtool -static -o libjxlall.a libjxl.a libjxl_cms.a libjxl_threads.a \
  libhwy.a libbrotlienc.a libbrotlidec.a libbrotlicommon.a
xcodebuild -create-xcframework -library libjxlall.a -headers ../include -output JXL.xcframework
```

The headers folder also needs a `module.modulemap` naming `jxl/encode.h`, `jxl/color_encoding.h`, and `jxl/thread_parallel_runner.h`, with `link "c++"`.

The JXL settings measured, on an encoder with its size, bit depth, alpha, and sRGB already set:

```swift
let settings = JxlEncoderFrameSettingsCreate(encoder, nil)!
JxlEncoderSetFrameDistance(settings, JxlEncoderDistanceFromQuality(90))
JxlEncoderFrameSettingsSetOption(settings, JXL_ENC_FRAME_SETTING_EFFORT, 4)
JxlEncoderFrameSettingsSetOption(settings, JXL_ENC_FRAME_SETTING_PATCHES, 1)
```

Scoring: `ssimulacra2 original.png decoded.png`.
