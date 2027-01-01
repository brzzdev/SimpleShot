import AVKit

final class PreviewWindow: NSWindow {
  init(_ url: URL, title: String) {
    super.init(
      contentRect: CGRect(x: 0, y: 0, width: 900, height: 600),
      styleMask: [.closable, .resizable, .titled], backing: .buffered, defer: false)
    self.title = title
    isReleasedWhenClosed = false
    let player = AVPlayerView()
    player.player = AVPlayer(url: url)
    contentView = player
    center()
  }
  override func cancelOperation(_ sender: Any?) { close() }
}
