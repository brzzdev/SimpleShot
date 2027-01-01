// Made-up windows driven by lines written to /tmp/fixture.fifo.
// Usage: fixture <x> <y> [<width> <height>]   (points, from the top left of the main display)
// Window A scrolls small text and carries a strip of black and white cells that encodes the time it
// was drawn: 32 bits of milliseconds since 1970, then an 8-bit checksum.
import AppKit

let args = CommandLine.arguments
let origin = CGPoint(x: Double(args[1])!, y: Double(args[2])!)
let size = args.count > 4 ? CGSize(width: Double(args[3])!, height: Double(args[4])!) : CGSize(width: 1000, height: 700)
let cell: CGFloat = 12
let words = ["layout", "window", "button", "scroll", "render", "pointer", "frame", "colour", "palette", "toolbar", "sidebar", "gradient", "sample", "invoice", "draft", "harbour", "lantern", "orchard", "violet", "copper"]

func topLeft(_ point: CGPoint, height: CGFloat) -> CGPoint {
  CGPoint(x: point.x, y: NSScreen.screens[0].frame.height - point.y - height)
}

final class ListView: NSView {
  override var isFlipped: Bool { true }
  override func draw(_ dirtyRect: NSRect) {
    NSColor.white.setFill()
    bounds.fill()
    let colours: [NSColor] = [.black, NSColor(srgbRed: 0.85, green: 0, blue: 0, alpha: 1), NSColor(srgbRed: 0, green: 0.2, blue: 0.9, alpha: 1), NSColor(srgbRed: 0, green: 0.5, blue: 0.1, alpha: 1), .gray]
    var seed: UInt64 = 42
    func random(_ n: Int) -> Int {
      seed = seed &* 6364136223846793005 &+ 1442695040888963407
      return Int((seed >> 33) % UInt64(n))
    }
    for row in 0..<Int(bounds.height / 24) {
      let y = CGFloat(row) * 24
      if row % 7 == 3 { NSColor(srgbRed: 0.12, green: 0.13, blue: 0.18, alpha: 1).setFill(); NSRect(x: 0, y: y, width: bounds.width, height: 24).fill() }
      let dark = row % 7 == 3
      NSColor(hue: CGFloat(random(360)) / 360, saturation: 0.65, brightness: 0.85, alpha: 1).setFill()
      NSBezierPath(ovalIn: NSRect(x: 8, y: y + 5, width: 14, height: 14)).fill()
      var x: CGFloat = 30
      for column in 0..<14 {
        let colour = dark ? [.white, .systemPink, .systemTeal, .systemYellow, .lightGray][column % 5] : colours[column % 5]
        let text = words[random(words.count)] as NSString
        let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: column < 7 ? 11 : 9), .foregroundColor: colour]
        text.draw(at: NSPoint(x: x, y: y + 5), withAttributes: attributes)
        x += text.size(withAttributes: attributes).width + 10
      }
    }
  }
}

final class TargetView: NSView {
  let list = CALayer()
  let strip = CALayer()
  var cells: [CALayer] = []
  var scrolling = true
  override var isFlipped: Bool { true }
  override init(frame: NSRect) {
    super.init(frame: frame)
    wantsLayer = true
    clipsToBounds = true
    // Pictures of the rows drawn once at 2x, so that scrolling only moves layers.
    let drawing = ListView(frame: NSRect(x: 0, y: 0, width: 1800, height: 7200))
    for i in 0..<15 {
      let part = NSRect(x: 0, y: CGFloat(i) * 480, width: 1800, height: 480)
      let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 3600, pixelsHigh: 960, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
      bitmap.size = part.size
      drawing.cacheDisplay(in: part, to: bitmap)
      let layer = CALayer()
      layer.contents = bitmap.cgImage
      layer.contentsScale = 2
      layer.isOpaque = true
      layer.frame = part
      list.addSublayer(layer)
    }
    layer!.addSublayer(list)
    let holder = NSView(frame: NSRect(x: 0, y: frame.height - 40, width: frame.width, height: 40))
    holder.wantsLayer = true
    holder.layer!.backgroundColor = NSColor(white: 0.5, alpha: 1).cgColor
    holder.autoresizingMask = [.minYMargin, .width]
    addSubview(holder)
    for i in 0..<40 {
      let layer = CALayer()
      layer.frame = CGRect(x: 20 + CGFloat(i) * cell, y: 14, width: cell, height: cell)
      layer.actions = ["backgroundColor": NSNull()]
      holder.layer!.addSublayer(layer)
      cells.append(layer)
    }
  }
  required init?(coder: NSCoder) { fatalError() }
  func tick() {
    let now = Date().timeIntervalSince1970
    let code = UInt32(truncatingIfNeeded: UInt64(now * 1000))
    let sum = UInt8(truncatingIfNeeded: (code & 0xff) &+ (code >> 8 & 0xff) &+ (code >> 16 & 0xff) &+ (code >> 24) &+ 0x5a)
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    for i in 0..<40 {
      let on = i < 32 ? code >> UInt32(31 - i) & 1 == 1 : sum >> UInt8(39 - i) & 1 == 1
      cells[i].backgroundColor = on ? .white : .black
    }
    if scrolling {
      let phase = (now * 90).truncatingRemainder(dividingBy: 12000)
      let offset = phase < 6000 ? phase : 12000 - phase
      list.position = CGPoint(x: 0, y: -offset.rounded())
    }
    CATransaction.commit()
  }
}

final class SolidView: NSView {
  let colour: NSColor
  init(colour: NSColor) { self.colour = colour; super.init(frame: .zero) }
  required init?(coder: NSCoder) { fatalError() }
  override func draw(_ dirtyRect: NSRect) { colour.setFill(); bounds.fill() }
}

var windows: [String: NSWindow] = [:]
var target: TargetView!

func make(_ name: String, _ point: CGPoint, _ size: CGSize, _ view: NSView) {
  let rect = NSRect(origin: topLeft(point, height: size.height), size: size)
  let window = NSWindow(contentRect: NSWindow.contentRect(forFrameRect: rect, styleMask: [.titled, .closable, .miniaturizable, .resizable]), styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
  window.isReleasedWhenClosed = false
  window.title = "Sample \(name)"
  window.contentView = view
  window.setFrame(rect, display: true)
  windows[name] = window
  window.orderFrontRegardless()
  print("\(name) \(window.windowNumber)")
}

func run(_ line: String) {
  let part = line.split(separator: " ").map(String.init)
  guard let verb = part.first else { return }
  let window = part.count > 1 ? windows[part[1]] : nil
  func number(_ i: Int) -> CGFloat { CGFloat(Double(part[i])!) }
  switch verb {
  case "open": make(part[1], CGPoint(x: number(2), y: number(3)), CGSize(width: number(4), height: number(5)), SolidView(colour: .systemGreen))
  case "move": window!.setFrameOrigin(topLeft(CGPoint(x: number(2), y: number(3)), height: window!.frame.height))
  case "resize":
    let old = window!.frame
    window!.setFrame(NSRect(x: old.minX, y: old.maxY - number(3), width: number(2), height: number(3)), display: true)
  case "mini": window!.miniaturize(nil)
  case "demini": window!.deminiaturize(nil)
  case "hide": NSApp.hide(nil)
  case "unhide": NSApp.unhideWithoutActivation()
  case "close": window!.close()
  case "show": window!.orderFrontRegardless()
  case "release": window!.close(); windows[part[1]] = nil
  case "still": target.scrolling = false
  case "fullscreen": window!.toggleFullScreen(nil)
  case "activate": NSApp.activate(ignoringOtherApps: true)
  case "quit": exit(0)
  default: print("unknown \(line)")
  }
  fflush(stdout)
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)
target = TargetView(frame: NSRect(origin: .zero, size: size))
make("B", CGPoint(x: origin.x + 150, y: origin.y + 120), CGSize(width: 300, height: 200), SolidView(colour: .systemOrange))
make("A", origin, size, target)
windows["B"]!.orderFrontRegardless()
fflush(stdout)
let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { _ in target.tick() }
timer.tolerance = 0
RunLoop.main.add(timer, forMode: .common)

unlink("/tmp/fixture.fifo")
mkfifo("/tmp/fixture.fifo", 0o600)
Thread.detachNewThread {
  let file = fdopen(open("/tmp/fixture.fifo", O_RDWR), "r")
  while let line = readLine(from: file) { DispatchQueue.main.async { run(line) } }
}
func readLine(from file: UnsafeMutablePointer<FILE>?) -> String? {
  var buffer = [CChar](repeating: 0, count: 512)
  guard fgets(&buffer, 512, file) != nil else { return nil }
  return String(cString: buffer).trimmingCharacters(in: .newlines)
}
app.run()
