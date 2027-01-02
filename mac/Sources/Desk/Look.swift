import AppKit
import Host

/// The colors, fonts and sizes of the windows, from the person's theme.tl.
struct Look {
  let style: Style, dark: Bool
  let top, column, tag, paper, line, ink, text, soft, link, field, pick, marked, new, gone, pen: NSColor
  /// The quiet color of the frames of numbers and letters.
  let frame: NSColor
  let mono, bold, sans: NSFont
  /// The size of a rendered text.
  let size: CGFloat
  /// The height of a line of a body and of a tag, the space beside a text, and the radius of the corners.
  let high, tall, pad, round: CGFloat
  private let syntax: [String: NSColor]

  init(_ style: Style, dark: Bool) {
    self.style = style; self.dark = dark
    func color(_ name: String, _ other: NSColor) -> NSColor {
      style.color(name, dark: dark).map { NSColor(srgbRed: $0[0], green: $0[1], blue: $0[2], alpha: $0[3]) } ?? other
    }
    (top, column, tag, paper, line) = (color("top", .windowBackgroundColor), color("column", .windowBackgroundColor), color("tag", .controlBackgroundColor), color("paper", .textBackgroundColor), color("line", .separatorColor))
    (ink, text, soft, link, field) = (color("ink", .labelColor), color("text", .textColor), color("soft", .secondaryLabelColor), color("link", .linkColor), color("field", .controlBackgroundColor))
    (pick, marked, new, gone, pen) = (color("pick", .selectedTextBackgroundColor), color("marked", .findHighlightColor), color("new", .findHighlightColor), color("gone", .systemOrange), color("pen", .systemOrange))
    frame = soft.blended(withFraction: 0.5, of: paper) ?? soft
    syntax = Dictionary(uniqueKeysWithValues: ["comment", "constant", "function", "keyword", "number", "operator", "property", "string", "type", "emphasis", "heading", "link", "mark", "quote", "strong", "added", "removed"].map { ($0, color("c_\($0)", .textColor)) })
    self.size = style.number("size", 16); sans = Self.font(style.sans, self.size, .regular, sans: true)
    let size = style.number("mono_size", 14)
    mono = Self.font(style.mono, size, .regular); bold = Self.font(style.mono, 10, .semibold)
    high = size * style.number("spacing", 1.4); tall = (size * 1.5).rounded(); pad = style.number("pad", 16); round = style.number("round", 3)
  }
  /// The background of a sign for the state of a program, as in static/style.css: gray while it works, the color of links if it is done, and orange if it needs the person.
  func sign(_ state: String?) -> NSColor? { ["works": frame, "done": link, "waits": gone, "failed": gone][state ?? ""] }
  /// The color of a kind of word.
  func color(of kind: String) -> NSColor { syntax[kind] ?? text }
  /// The color with a name of `Paper.Face`.
  func named(_ name: String) -> NSColor { name.hasPrefix("c-") ? color(of: String(name.dropFirst(2))) : ["ink": ink, "soft": soft, "link": link, "gone": gone][name] ?? text }
  /// Returns a font of a rendered text.
  func face(_ size: CGFloat, bold: Bool, mono: Bool) -> NSFont {
    let key = "\(size) \(bold) \(mono)"; if let known = faces.all[key] { return known }
    let font = Self.font(mono ? style.mono : style.sans, size, bold ? .semibold : .regular, sans: !mono); faces.all[key] = font; return font
  }
  private final class Faces { var all: [String: NSFont] = [:] }
  private let faces = Faces()
  /// The attributes of a drawing for a class of its elements, as in static/style.css.
  func drawn(_ kind: String) -> [String: String] {
    func hex(_ color: NSColor) -> String { let one = color.usingColorSpace(.sRGB) ?? color; return String(format: "#%02x%02x%02x", Int(one.redComponent * 255), Int(one.greenComponent * 255), Int(one.blueComponent * 255)) }
    switch kind {
    case "bar": return ["fill": hex(link)]
    case "line": return ["stroke": hex(link)]
    case "at": return ["fill": hex(soft), "font-family": sans.familyName ?? "Helvetica", "font-size": "11"]
    case "axis": return ["stroke": hex(line)]
    default: return [:]
    }
  }

  /// Returns the first of the fonts `names` that this computer has.
  private static func font(_ names: [String], _ size: Double, _ weight: NSFont.Weight, sans: Bool = false) -> NSFont {
    for name in names {
      switch name {
      case "monospace", "ui-monospace": return .monospacedSystemFont(ofSize: size, weight: weight)
      case "system-ui", "sans-serif", "ui-sans-serif": return .systemFont(ofSize: size, weight: weight)
      case "serif", "ui-serif": let plain = NSFont.systemFont(ofSize: size, weight: weight); return plain.fontDescriptor.withDesign(.serif).flatMap { NSFont(descriptor: $0, size: size) } ?? plain
      default: break
      }
      // The page has the font Plex under a shorter name.
      let family = ["Plex": "IBM Plex Sans", "Plex Mono": "IBM Plex Mono"][name] ?? name
      let face = NSFontDescriptor(fontAttributes: [.family: family, .traits: [NSFontDescriptor.TraitKey.weight: weight]])
      if let font = NSFont(descriptor: face, size: size), font.familyName == family { return font }
    }
    return sans ? .systemFont(ofSize: size, weight: weight) : .monospacedSystemFont(ofSize: size, weight: weight)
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
  /// Gives a box that lies over the page its shadow, as in static/style.css.
  func floats() { let one = NSShadow(); one.shadowColor = NSColor.black.withAlphaComponent(0.27); one.shadowOffset = NSSize(width: 0, height: -6); one.shadowBlurRadius = 20; wantsLayer = true; shadow = one }
}

extension NSView {
  /// Puts `tops`, which are in this view, over its other parts. They stay in the window meanwhile, so that none loses the cursor.
  func lift(_ tops: [NSView]) {
    if subviews.suffix(tops.count).elementsEqual(tops, by: ===) { return }
    let order = NSMutableDictionary(); for (n, one) in (subviews.filter { part in !tops.contains { $0 === part } } + tops).enumerated() { order[NSValue(nonretainedObject: one)] = n }
    sortSubviews({ a, b, order in
      let order = Unmanaged<NSMutableDictionary>.fromOpaque(order!).takeUnretainedValue(), place = { (one: NSView) in order[NSValue(nonretainedObject: one)] as? Int ?? 0 }
      return place(a) < place(b) ? .orderedAscending : place(a) > place(b) ? .orderedDescending : .orderedSame
    }, context: Unmanaged.passUnretained(order).toOpaque())
  }
}
