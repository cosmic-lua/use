/// How everything looks: the values of the person's theme.tl, as the program of the windows sends them (`Host.Theme` in static/home/lib/host.tl).
public struct Style: Equatable, Codable, Sendable {
  /// `dark`, `light`, or `both` for the choice of the system.
  public private(set) var scheme = "both"
  /// The names of the fonts, the first one that is there: for rendered texts, and for tags, code and plain texts.
  public private(set) var sans: [String] = [], mono: [String] = []
  /// The side of the tag of a window: `top` or `bottom`.
  public private(set) var tags = "top"
  private var colors: [String: String] = [:], night: [String: String]?, sizes: [String: Double] = [:], rendered: [String: Double]?
  /// The style before the program has sent one.
  public init() {}

  /// Returns a size in points, or for `spacing`, in times of the font.
  public func number(_ name: String, _ other: Double) -> Double {
    guard let n = sizes[name] else { return other }
    return name == "width" || name == "column_width" ? n * number("size", 16) : n
  }
  /// Returns a size in a rendered text (`Host.Rendered`), in times of the font. It is 1 for a theme that was stored before the program sent these sizes.
  public func rendered(_ name: String) -> Double { rendered?[name] ?? 1 }
  /// Returns a color as red, green, blue and opacity, from 0 to 1.
  public func color(_ name: String, dark: Bool) -> [Double]? {
    guard let text = (dark ? night?[name] : nil) ?? colors[name], text.hasPrefix("#") else { return nil }
    let digits = text.dropFirst().compactMap(\.hexDigitValue)
    guard digits.count == text.count - 1, digits.count == 6 || digits.count == 8 else { return nil }
    let all = stride(from: 0, to: digits.count, by: 2).map { Double(digits[$0] * 16 + digits[$0 + 1]) / 255 }
    return all.count == 3 ? all + [1] : all
  }
}
