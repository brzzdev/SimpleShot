// PROTOTYPE: thrown away once "Prototype the Recording controls" is answered.
// Three bars, three outlines, and three stop buttons, switched from the strip at the top of the
// display while the bar is up, or from the menu.
import AppKit

enum BarStyle: String, CaseIterable {
  case row = "A  Icon row"
  case card = "B  Labelled card"
  case split = "C  Two Record buttons"
}

enum OutlineStyle: String, CaseIterable {
  case white = "1  White line"
  case red = "2  White, red while recording"
  case corners = "3  Corners only"
}

enum StopStyle: String, CaseIterable {
  case pill = "1  Red pill"
  case symbol = "2  Red symbol"
  case plain = "3  Plain"
}

enum Format { case gif, video }

final class Design {
  // `-Bar B -Outline 2 -Stop 3` opens with other designs.
  var bar = opening("Bar", BarStyle.row)
  var outline = opening("Outline", OutlineStyle.white)
  var stop = opening("Stop", StopStyle.pill)

  /// What the bar remembers between Recordings.
  var format = Format.video
  var hasMicrophone = false
  var hasSystemAudio = false
}

private func opening<Value: CaseIterable & RawRepresentable>(_ key: String, _ usual: Value) -> Value
where Value.RawValue == String {
  guard let letter = UserDefaults.standard.string(forKey: key) else { return usual }
  return Value.allCases.first { $0.rawValue.hasPrefix(letter) } ?? usual
}

enum Target {
  case area(CGRect, FrozenDisplay)
  case screen(FrozenDisplay)
  case window(FrozenWindow, FrozenDisplay)

  var display: FrozenDisplay {
    switch self {
    case .area(_, let display), .screen(let display), .window(_, let display): display
    }
  }
  var frame: CGRect {
    switch self {
    case .area(let rect, _): rect
    case .screen(let display): display.frame
    case .window(let window, _): window.frame
    }
  }
  var name: String {
    switch self {
    case .area: "Area"
    case .screen: "Screen"
    case .window(let window, _): window.owner
    }
  }
  var pixels: String {
    "\(Int((frame.width * display.scale).rounded())) × \(Int((frame.height * display.scale).rounded()))"
  }
}

/// Global rectangles here have their origin at the top left of the main display. AppKit's don't.
func appKit(_ rect: CGRect) -> CGRect {
  let mainHeight = NSScreen.screens.first?.frame.height ?? 0
  return CGRect(x: rect.minX, y: mainHeight - rect.maxY, width: rect.width, height: rect.height)
}

func note(_ text: String) {
  let time = Date.now.formatted(.dateTime.hour().minute().second().secondFraction(.fractional(3)))
  let line = "\(time) \(text)\n"
  let url = URL.temporaryDirectory.appending(path: "prototype.log")
  if let handle = try? FileHandle(forWritingTo: url) {
    handle.seekToEndOfFile()
    handle.write(Data(line.utf8))
    try? handle.close()
  } else {
    try? Data(line.utf8).write(to: url)
  }
}
