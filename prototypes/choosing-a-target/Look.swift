// PROTOTYPE: thrown away once "Prototype choosing a Target" is answered.
// Ways to choose a Target, switched with Tab while choosing. A to C were the first round;
// D copies CleanShot X: a crosshair, with lines and a magnifier while Command is held, and
// macOS's Window highlight. D is the one that was chosen.
// Every part can also be mixed from the menu.

struct Look {
  enum Variant: String, CaseIterable {
    case cleanShot = "D  Like CleanShot (hold ⌘)"
    case quick = "A  Quick"
    case careful = "B  Careful"
    case precise = "C  Precise"
  }

  enum Aim: String, CaseIterable {
    case lines = "Full-screen lines"
    case held = "Crosshair, lines and magnifier while held"
    case loupe = "Magnifier"
    case plain = "Crosshair only"
  }

  enum Dimming: String, CaseIterable {
    case always = "From the start"
    case never = "Never, with a light fill in the Area"
    case whileDrawing = "Once an Area is drawn"
  }

  enum Release: String, CaseIterable {
    case adjust = "Lets you adjust, then Return"
    case capture = "Captures straight away"
  }

  enum Highlight: String, CaseIterable {
    case lift = "Lifted out whole"
    case spotlight = "Everything else dimmed"
    case tint = "Tinted, like macOS"
  }

  var variant: Variant
  var aim: Aim
  var dimming: Dimming
  var release: Release
  var highlight: Highlight

  init(_ variant: Variant) {
    self.variant = variant
    switch variant {
    case .cleanShot:
      (aim, dimming, release, highlight) = (.held, .never, .capture, .tint)
    case .quick:
      (aim, dimming, release, highlight) = (.lines, .whileDrawing, .capture, .tint)
    case .careful:
      (aim, dimming, release, highlight) = (.plain, .always, .adjust, .spotlight)
    case .precise:
      (aim, dimming, release, highlight) = (.loupe, .whileDrawing, .capture, .lift)
    }
  }
}

struct Options {
  enum Hidden: String, CaseIterable {
    case icons = "Icons"
    case iconsAndWidgets = "Icons and widgets"
    case nothing = "Nothing"
  }

  enum Unit: String, CaseIterable {
    case pixels = "Pixels"
    case points = "Points"
  }

  var hidden = Hidden.iconsAndWidgets
  var showsPointer = false
  var showsPosition = false
  var unit = Unit.pixels
}
