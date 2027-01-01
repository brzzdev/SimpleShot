import AppKit
import Carbon.HIToolbox

/// Global shortcuts that need no permission. A held one is taken from every other app.
final class HotKeys {
  enum Key: UInt32 { case escape = 1, record }

  private static var pressed: (Key) -> Void = { _ in }
  private var references: [Key: EventHotKeyRef] = [:]

  init(_ pressed: @escaping (Key) -> Void) {
    Self.pressed = pressed
    var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    InstallEventHandler(
      GetApplicationEventTarget(),
      { _, event, _ in
        var id = EventHotKeyID()
        GetEventParameter(
          event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
          MemoryLayout<EventHotKeyID>.size, nil, &id)
        let key = Key(rawValue: id.id)!
        MainActor.assumeIsolated { HotKeys.pressed(key) }
        return noErr
      }, 1, &spec, nil, nil)
  }

  func hold(_ key: Key) {
    guard references[key] == nil else { return }
    // The real shortcut belongs to macOS or CleanShot until they are told to let go of it.
    let isReal = UserDefaults.standard.bool(forKey: "RealShortcut")
    let (code, modifiers) =
      key == .escape ? (kVK_Escape, 0) : (kVK_ANSI_5, isReal ? cmdKey | shiftKey : cmdKey | controlKey | optionKey)
    var reference: EventHotKeyRef?
    let status = RegisterEventHotKey(
      UInt32(code), UInt32(modifiers), EventHotKeyID(signature: 0, id: key.rawValue),
      GetApplicationEventTarget(), 0, &reference)
    note("hold \(key) status \(status)")
    references[key] = reference
  }

  func release(_ key: Key) {
    if let reference = references.removeValue(forKey: key) { UnregisterEventHotKey(reference) }
  }
}
