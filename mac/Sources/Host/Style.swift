import Foundation

/// The values that the person's style.css sets for the page: the colors, the sizes and the fonts, such as `--paper: #0a0a0a`. The app takes no other
/// rule of CSS.
public struct Style: Equatable {
  public private(set) var values: [String: String] = [:]
  /// `dark`, `light`, or `light dark` for the choice of the system.
  public private(set) var scheme = "light dark"
  public init(_ texts: String...) {
    for text in texts {
      let bare = text.replacing(/\/\*[\s\S]*?\*\//, with: "")
      for found in bare.matches(of: /(--[\w-]+)\s*:\s*([^;}]+)/) { values[String(found.1)] = found.2.trimmingCharacters(in: .whitespacesAndNewlines) }
      if let found = bare.firstMatch(of: /color-scheme\s*:\s*([^;}]+)/) { scheme = found.1.trimmingCharacters(in: .whitespacesAndNewlines) }
    }
  }
  /// Returns a size in points. An `em` is the size of the text.
  public func number(_ name: String, _ other: Double) -> Double {
    guard let text = values["--\(name)"], let found = text.firstMatch(of: /^(-?[\d.]+)(px|em|rem)?$/), let n = Double(found.1) else { return other }
    return found.2 == "em" || found.2 == "rem" ? n * (name == "size" ? 16 : number("size", 16)) : n
  }
  /// Returns a color as red, green, blue and opacity, from 0 to 1.
  public func color(_ name: String, dark: Bool) -> [Double]? { values["--\(name)"].flatMap { Self.color($0, dark: dark) } }
  static func color(_ text: String, dark: Bool) -> [Double]? {
    if let both = text.firstMatch(of: /^light-dark\(\s*([^,]+?)\s*,\s*(.+?)\s*\)$/) { return color(String(dark ? both.2 : both.1), dark: dark) }
    guard text.hasPrefix("#") else { return ["white": [1, 1, 1, 1], "black": [0, 0, 0, 1], "transparent": [0, 0, 0, 0]][text] }
    var digits = text.dropFirst().compactMap(\.hexDigitValue)
    guard digits.count == text.count - 1 else { return nil }
    if digits.count < 6 { digits = digits.flatMap { [$0, $0] } }
    guard digits.count == 6 || digits.count == 8 else { return nil }
    let all = stride(from: 0, to: digits.count, by: 2).map { Double(digits[$0] * 16 + digits[$0 + 1]) / 255 }
    return all.count == 3 ? all + [1] : all
  }
}
