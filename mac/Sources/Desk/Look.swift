import AppKit
import Host

/// The colors, fonts and sizes of the windows, from the person's style.css.
struct Look {
  let style: Style, dark: Bool
  let top, column, tag, paper, line, ink, text, soft, link, field, pick, marked, new, gone: NSColor
  let mono, bold: NSFont
  /// The height of a line of a body and of a tag, and the space beside a text.
  let high, tall, pad: CGFloat
  private let syntax: [String: NSColor]

  init(_ style: Style, dark: Bool) {
    self.style = style; self.dark = dark
    func color(_ name: String, _ other: NSColor) -> NSColor {
      style.color(name, dark: dark).map { NSColor(srgbRed: $0[0], green: $0[1], blue: $0[2], alpha: $0[3]) } ?? other
    }
    (top, column, tag, paper, line) = (color("top", .windowBackgroundColor), color("column", .windowBackgroundColor), color("tag", .controlBackgroundColor), color("paper", .textBackgroundColor), color("line", .separatorColor))
    (ink, text, soft, link, field) = (color("ink", .labelColor), color("text", .textColor), color("soft", .secondaryLabelColor), color("link", .linkColor), color("field", .controlBackgroundColor))
    (pick, marked, new, gone) = (color("pick", .selectedTextBackgroundColor), color("marked", .findHighlightColor), color("new", .findHighlightColor), color("gone", .systemOrange))
    syntax = Dictionary(uniqueKeysWithValues: ["comment", "constant", "function", "keyword", "number", "operator", "property", "string", "type", "emphasis", "heading", "link", "mark", "quote", "strong"].map { ($0, color("c-\($0)", .textColor)) })
    let size = style.number("mono-size", 14)
    mono = Self.font(style.values["--mono"] ?? "", size, .regular); bold = Self.font(style.values["--mono"] ?? "", 10, .semibold)
    high = (size * style.number("spacing", 1.4)).rounded(); tall = (size * 1.5).rounded(); pad = style.number("pad", 16)
  }
  /// The color of a kind of word.
  func color(of kind: String) -> NSColor { syntax[kind] ?? text }

  /// Returns the first font of a CSS list that this computer has.
  private static func font(_ names: String, _ size: Double, _ weight: NSFont.Weight) -> NSFont {
    for name in names.split(separator: ",").map({ $0.trimmingCharacters(in: CharacterSet(charactersIn: " \"'\n")) }) where name != "monospace" && name != "ui-monospace" {
      // The page has the font Plex under a shorter name.
      let family = name == "Plex Mono" ? "IBM Plex Mono" : name
      let face = NSFontDescriptor(fontAttributes: [.family: family, .traits: [NSFontDescriptor.TraitKey.weight: weight]])
      if let font = NSFont(descriptor: face, size: size), font.familyName == family { return font }
    }
    return .monospacedSystemFont(ofSize: size, weight: weight)
  }
  /// Makes the fonts in `folder` known to this app.
  static func fonts(in folder: URL) {
    for file in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] where file.pathExtension == "woff2" {
      CTFontManagerRegisterFontsForURL(file as CFURL, .process, nil)
    }
  }
}

/// A view whose origin is at the top left, with one color.
class Plain: NSView {
  var color: NSColor? { didSet { needsDisplay = true } }
  override var isFlipped: Bool { true }
  override func draw(_ dirty: NSRect) { if let color { color.setFill(); bounds.fill() } }
}
