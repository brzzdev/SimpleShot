// PROTOTYPE, throwaway. Rebuilds the wallpapers from this Mac's own copies, as Apple's pictures stay out of the repo.
// usage: swift wallpapers.swift assets
import AppKit

let pictures = [("busy", "Mac Purple", 0), ("dark", "Radial Sky Blue", 0), ("day", "Sonoma", 0), ("night", "Sonoma", 1)]
let width = 3456, height = 2234

for (name, picture, index) in pictures {
	let source = CGImageSourceCreateWithURL(URL(filePath: "/System/Library/Desktop Pictures/\(picture).heic") as CFURL, nil)!
	let image = CGImageSourceCreateImageAtIndex(source, index, nil)!
	let zoom = max(Double(width) / Double(image.width), Double(height) / Double(image.height))
	let size = CGSize(width: Double(image.width) * zoom, height: Double(image.height) * zoom)
	let context = CGContext(
		data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
		space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
	context.interpolationQuality = .high
	context.draw(image, in: CGRect(
		x: (Double(width) - size.width) / 2, y: (Double(height) - size.height) / 2, width: size.width, height: size.height))
	let data = NSBitmapImageRep(cgImage: context.makeImage()!)
		.representation(using: .jpeg, properties: [.compressionFactor: 0.88])!
	try data.write(to: URL(filePath: CommandLine.arguments[1]).appending(path: "wallpaper-\(name).jpg"))
}
