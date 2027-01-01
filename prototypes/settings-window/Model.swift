// PROTOTYPE: thrown away once "Prototype the settings window" is answered.
// Three settings windows, switched from the strip at the bottom of the display. Nothing is saved.
import AppKit
import Carbon.HIToolbox

enum Command: UInt32, CaseIterable {
  case screen = 1, area, window, areaToClipboard, recording, textRecognition

  var title: String {
    switch self {
    case .area: "Area"
    case .areaToClipboard: "Area to clipboard"
    case .recording: "Recording"
    case .screen: "Screen"
    case .textRecognition: "Text Recognition"
    case .window: "Window"
    }
  }
  var usual: Shortcut? {
    switch self {
    case .area: Shortcut(kVK_ANSI_4, [.command, .shift])
    case .areaToClipboard:
      KBGetLayoutType(Int16(LMGetKbdType())) == kKeyboardISO
        ? Shortcut(kVK_ISO_Section, [.command, .control, .option, .shift])
        : Shortcut(kVK_ANSI_4, [.command, .control, .option, .shift])
    case .recording: Shortcut(kVK_ANSI_5, [.command, .shift])
    case .screen: Shortcut(kVK_ANSI_3, [.command, .shift])
    case .textRecognition: Shortcut(kVK_ANSI_2, [.command, .shift])
    case .window: nil
    }
  }
}

struct Shortcut: Equatable {
  static let allowed: NSEvent.ModifierFlags = [.command, .control, .option, .shift]
  let key: Int
  let modifiers: NSEvent.ModifierFlags

  init(_ key: Int, _ modifiers: NSEvent.ModifierFlags) {
    self.key = key
    self.modifiers = modifiers.intersection(Self.allowed)
  }

  var text: String { Self.symbols(modifiers) + Self.name(key) }
  var carbonModifiers: Int {
    (modifiers.contains(.command) ? cmdKey : 0) | (modifiers.contains(.control) ? controlKey : 0)
      | (modifiers.contains(.option) ? optionKey : 0) | (modifiers.contains(.shift) ? shiftKey : 0)
  }

  static func symbols(_ flags: NSEvent.ModifierFlags) -> String {
    (flags.contains(.control) ? "⌃" : "") + (flags.contains(.option) ? "⌥" : "")
      + (flags.contains(.shift) ? "⇧" : "") + (flags.contains(.command) ? "⌘" : "")
  }

  static let functionKeys = [
    kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10, kVK_F11, kVK_F12,
    kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20,
  ]
  private static let named = [
    kVK_DownArrow: "↓", kVK_Escape: "⎋", kVK_LeftArrow: "←", kVK_Return: "↩", kVK_RightArrow: "→",
    kVK_Space: "Space", kVK_Tab: "⇥", kVK_UpArrow: "↑",
  ]

  /// The key as it is printed on the keyboard in use.
  private static func name(_ key: Int) -> String {
    if let index = functionKeys.firstIndex(of: key) { return "F\(index + 1)" }
    if let name = named[key] { return name }
    let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource().takeRetainedValue()
    guard let pointer = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return "?" }
    let data = Unmanaged<CFData>.fromOpaque(pointer).takeUnretainedValue() as Data
    var dead: UInt32 = 0
    var count = 0
    var characters = [UniChar](repeating: 0, count: 4)
    data.withUnsafeBytes {
      _ = UCKeyTranslate(
        $0.bindMemory(to: UCKeyboardLayout.self).baseAddress!, UInt16(key), UInt16(kUCKeyActionDisplay), 0,
        UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysMask), &dead, 4, &count, &characters)
    }
    return String(utf16CodeUnits: characters, count: count).uppercased()
  }
}

enum Situation: String, CaseIterable {
  case ready = "All set up"
  case clash = "macOS's shortcuts still on"
  case permission = "Screen Recording missing"
}

final class Model {
  var copiesSaved = false { didSet { changed() } }
  var folder = URL.picturesDirectory.appending(path: "SimpleShot") { didSet { changed() } }
  var hidesIcon = false { didSet { changed() } }
  var isFolderMissing = false { didSet { changed() } }
  var isWebP = false { didSet { changed() } }
  var keepsLineBreaks = false { didSet { changed() } }
  var opensAtLogin = true { didSet { changed() } }
  var shortcuts = Dictionary(uniqueKeysWithValues: Command.allCases.map { ($0, $0.usual) }) { didSet { changed() } }
  var showsBackground = true { didSet { changed() } }
  var situation = Situation.ready { didSet { changed() } }
  var trims = false { didSet { changed() } }
  var updates = true { didSet { changed() } }

  /// macOS's own ⌘⇧3, ⌘⇧4, and ⌘⇧5, which beat SimpleShot's until they are turned off.
  func clashes(_ command: Command) -> Bool {
    guard situation == .clash, let shortcut = shortcuts[command] ?? nil else { return false }
    return [kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5].contains { shortcut == Shortcut($0, [.command, .shift]) }
  }
  var notice: String? {
    switch situation {
    case .clash:
      let used = [Command.screen, .area, .window, .recording, .textRecognition, .areaToClipboard]
        .filter(clashes).compactMap { (shortcuts[$0] ?? nil)?.text }
      return used.isEmpty ? nil : "macOS is still using \(used.formatted(.list(type: .and))), so SimpleShot isn’t."
    case .permission: return "SimpleShot can’t see the screen, so its shortcuts won’t work."
    case .ready: return nil
    }
  }
  var folderName: String {
    let container = NSHomeDirectory()
    let home = container.components(separatedBy: "/Library/Containers").first ?? container
    return folder.path.replacingOccurrences(of: container + "/", with: "")
      .replacingOccurrences(of: home + "/", with: "").replacingOccurrences(of: "/", with: " ▸ ")
  }

  private var observers: [() -> Bool] = []
  func observe<Owner: AnyObject>(_ owner: Owner, _ update: @escaping (Owner) -> Void) {
    update(owner)
    observers.append { [weak owner] in
      guard let owner else { return false }
      update(owner)
      return true
    }
  }
  private func changed() { observers = observers.filter { $0() } }
}

func note(_ text: String) {
  let line = "\(text)\n"
  let url = URL.temporaryDirectory.appending(path: "prototype.log")
  guard let handle = try? FileHandle(forWritingTo: url) else { return try! Data(line.utf8).write(to: url) }
  handle.seekToEndOfFile()
  handle.write(Data(line.utf8))
  try? handle.close()
}
