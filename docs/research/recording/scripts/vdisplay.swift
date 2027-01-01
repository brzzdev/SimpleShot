// Usage: vdisplay <width points> <height points> <scale 1|2>. Lasts until the process ends.
import AppKit
let args = CommandLine.arguments
let width = UInt32(args[1])!, height = UInt32(args[2])!, scale = UInt32(args[3])!
let descriptor = CGVirtualDisplayDescriptor()
descriptor.name = "Sample Display"
descriptor.queue = .main
descriptor.maxPixelsWide = width * scale
descriptor.maxPixelsHigh = height * scale
descriptor.sizeInMillimeters = CGSize(width: Double(width) * 0.2, height: Double(height) * 0.2)
descriptor.productID = 0x1234
descriptor.vendorID = 0x3456
descriptor.serialNum = UInt32(args.count > 4 ? args[4] : "1")!
descriptor.redPrimary = CGPoint(x: 0.64, y: 0.33)
descriptor.greenPrimary = CGPoint(x: 0.30, y: 0.60)
descriptor.bluePrimary = CGPoint(x: 0.15, y: 0.06)
descriptor.whitePoint = CGPoint(x: 0.3127, y: 0.3290)
let display = CGVirtualDisplay(descriptor: descriptor)!
let settings = CGVirtualDisplaySettings()
settings.hiDPI = scale == 2 ? 1 : 0
settings.modes = [CGVirtualDisplayMode(width: width, height: height, refreshRate: 60)]
print("applied \(display.apply(settings)) id \(display.displayID)")
fflush(stdout)
DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
  print("bounds \(CGDisplayBounds(display.displayID)) mode \(CGDisplayCopyDisplayMode(display.displayID).map { "\($0.pixelWidth)x\($0.pixelHeight)" } ?? "none")")
  fflush(stdout)
}
NSApplication.shared.setActivationPolicy(.prohibited)
NSApplication.shared.run()
