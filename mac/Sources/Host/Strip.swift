import Foundation

/// The columns and their windows, as the program sent them, and the places on the page. The program says which columns and windows are in view, and how wide
/// each place is (static/home/lib/view.tl). The app only draws this.
public struct Strip {
  public typealias Column = Message.Column
  public typealias Row = Message.Row

  public var columns: [Column] = []
  /// The id of the first column in view, and the share of each place on the page.
  public var first: String?, shares: [Double] = [1]
  /// The width of the page.
  public var width = 0.0
  /// Whether the page shows one column, however wide it is.
  public var single = false
  public static let lowest = 34.0
  public init() {}

  /// Takes the columns of the program. `first` stays the first one in view if it is there.
  public mutating func lay(_ rows: [Column], first: String? = nil) {
    let shown = rows.filter { $0.seen }; columns = rows
    self.first = rows.first { $0.id == first }?.id ?? shown.first?.id ?? rows.first?.id
    if !shown.isEmpty { shares = shown.map { max($0.size, 0.0001) } }
  }

  /// The place of the first column in view. The columns in view always fill the page.
  public var at: Int { max(0, min(columns.firstIndex { $0.id == first } ?? 0, more)) }
  /// How many columns the page shows.
  public var fits: Int { min(columns.count, single ? 1 : shares.count) }
  /// How many columns are out of view.
  public var more: Int { columns.count - fits }
  /// The numbers of the columns in view, from 0.
  public var seen: [Int] { Array(at..<at + fits) }
  /// The width of each place, in points.
  public var widths: [Double] { let all = Array(shares.prefix(fits)), sum = all.reduce(0, +); return all.map { $0 / sum * width } }

  /// The number of the column that holds the window or is the column `id`.
  public func column(of id: String) -> Int? { columns.firstIndex { $0.id == id || $0.windows.contains { $0.id == id } } }

  /// The width of the column with the number `n`: that of its place, or for a column out of view, of the place where it would be.
  public func width(of n: Int) -> Double { let wide = widths; return wide[((n - at) % wide.count + wide.count) % wide.count] }

}

/// Divides `room` among parts by their shares. No part gets less than `least`, or more than its `most`. This is the rule of a flex box in a page.
public func divided(_ room: Double, shares: [Double], least: Double, most: [Double]) -> [Double] {
  var sizes = shares.map { _ in 0.0 }, open = Set(shares.indices)
  while !open.isEmpty {
    let free = room - shares.indices.filter { !open.contains($0) }.reduce(0) { $0 + sizes[$1] }, all = open.reduce(0) { $0 + max(shares[$1], 0.001) }
    var over = 0.0, low: [Int] = [], high: [Int] = []
    for n in open {
      let size = max(free, 0) * max(shares[n], 0.001) / all, its = max(least, min(size, most[n]))
      sizes[n] = its; over += its - size
      if its > size { low.append(n) } else if its < size { high.append(n) }
    }
    if abs(over) < 1e-6 { break }
    open.subtract(over > 0 ? low : high)
  }
  return sizes
}
