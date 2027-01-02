import CoreText
import Host
import UIKit

/// The colors, fonts and sizes of the windows, from the person's theme.tl.
struct Look {
  let style: Style, dark: Bool
  let top, tag, column, paper, line, ink, text, soft, link, field, pick, marked, new, gone, pen: UIColor
  let mono, sans: UIFont
  /// The size of a rendered text, the height of a line of a source and of a tag, the space beside a text, and the radius of the corners.
  let size, high, tall, pad, round: CGFloat
  private let syntax: [String: UIColor]

  init(_ style: Style, dark: Bool) {
    self.style = style; self.dark = dark
    func color(_ name: String, _ other: UIColor) -> UIColor { style.color(name, dark: dark).map { UIColor(red: $0[0], green: $0[1], blue: $0[2], alpha: $0[3]) } ?? other }
    (top, tag, column, paper, line, ink, text) = (color("top", .systemBackground), color("tag", .secondarySystemBackground), color("column", .secondarySystemBackground), color("paper", .systemBackground), color("line", .separator), color("ink", .label), color("text", .label))
    (soft, link, field, pick) = (color("soft", .secondaryLabel), color("link", .link), color("field", .secondarySystemBackground), color("pick", .systemBlue.withAlphaComponent(0.3)))
    (marked, new, gone, pen) = (color("marked", .systemYellow.withAlphaComponent(0.3)), color("new", .systemBlue.withAlphaComponent(0.25)), color("gone", .systemOrange), color("pen", .systemOrange))
    syntax = Dictionary(uniqueKeysWithValues: ["comment", "constant", "function", "keyword", "number", "operator", "property", "string", "type", "emphasis", "heading", "link", "mark", "quote", "strong", "added", "removed"].map { ($0, color("c_\($0)", .label)) })
    size = style.number("size", 16); let small = style.number("mono_size", 14)
    sans = Self.font(style.sans, size, bold: false, sans: true); mono = Self.font(style.mono, small, bold: false, sans: false)
    high = (small * style.number("spacing", 1.4)).rounded(); tall = (small * 1.7).rounded(); pad = style.number("pad", 16); round = style.number("round", 3)
  }
  /// Whether the page is bright, so that iOS writes the time above it in black.
  var bright: Bool { var white: CGFloat = 0; top.getWhite(&white, alpha: nil); return white > 0.5 }
  /// The background of a sign for the state of a program, as in static/style.css: gray while it works, the color of links if it is done, and orange if it needs the person.
  func sign(_ state: String?) -> UIColor? { ["works": soft.withAlphaComponent(0.5), "done": link, "waits": gone, "failed": gone][state ?? ""] }
  func color(of kind: String) -> UIColor { syntax[kind] ?? text }
  /// The color with a name of `Paper.Face`.
  func named(_ name: String) -> UIColor { name.hasPrefix("c-") ? color(of: String(name.dropFirst(2))) : ["ink": ink, "soft": soft, "link": link, "gone": gone][name] ?? text }
  /// Returns a font of a rendered text.
  func face(_ size: CGFloat, bold: Bool, mono: Bool) -> UIFont { Self.font(mono ? style.mono : style.sans, size, bold: bold, sans: !mono) }
  /// The attributes of a drawing for a class of its elements, as in static/style.css.
  func drawn(_ kind: String) -> [String: String] {
    func hex(_ color: UIColor) -> String { var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0; color.getRed(&r, green: &g, blue: &b, alpha: nil); return String(format: "#%02x%02x%02x", Int(r * 255), Int(g * 255), Int(b * 255)) }
    switch kind {
    case "bar": return ["fill": hex(link)]
    case "line": return ["stroke": hex(link)]
    case "at": return ["fill": hex(soft), "font-family": "system-ui", "font-size": "11"]
    case "axis": return ["stroke": hex(line)]
    default: return [:]
    }
  }

  /// Returns the first of the fonts `names` that this device has.
  private static func font(_ names: [String], _ size: CGFloat, bold: Bool, sans: Bool) -> UIFont {
    let weight = bold ? UIFont.Weight.semibold : .regular
    for name in names {
      switch name {
      case "monospace", "ui-monospace": return .monospacedSystemFont(ofSize: size, weight: weight)
      case "system-ui", "sans-serif", "ui-sans-serif": return .systemFont(ofSize: size, weight: weight)
      case "serif", "ui-serif": let plain = UIFont.systemFont(ofSize: size, weight: weight); return plain.fontDescriptor.withDesign(.serif).map { UIFont(descriptor: $0, size: size) } ?? plain
      default: break
      }
      // The page has the font Plex under a shorter name.
      let family = ["Plex": "IBM Plex Sans", "Plex Mono": "IBM Plex Mono"][name] ?? name
      let faces = UIFont.fontNames(forFamilyName: family)
      if let face = faces.first(where: { $0.lowercased().contains("semibold") == bold }) ?? faces.first, let font = UIFont(name: face, size: size) { return font }
    }
    return sans ? .systemFont(ofSize: size, weight: weight) : .monospacedSystemFont(ofSize: size, weight: weight)
  }
  /// Makes the fonts in `folder` known to this app.
  static func fonts(in folder: URL) {
    for file in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] where file.pathExtension == "woff2" { CTFontManagerRegisterFontsForURL(file as CFURL, .process, nil) }
  }
}
