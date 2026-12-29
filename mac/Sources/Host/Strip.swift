import Foundation

/// The columns and their windows, as the program sent them, and the places on the page. The program says which columns and windows are in view, and how wide
/// each place is (static/home/lib/view.tl). The app only draws this, and changes it during a drag.
///
/// This is a value, so a drag can start again from the layout before it.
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
    let shown = rows.filter { $0.seen == true }; columns = rows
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

  /// Moves the column `id` to the place at `x`. The other columns in view make room, and every place keeps its width.
  public mutating func put(column id: String, x: Double) {
    guard let from = columns.firstIndex(where: { $0.id == id }) else { return }
    let start = at, wide = widths, part = columns.remove(at: from); var n = 0, side = 0.0
    while n < wide.count - 1 && x >= side + wide[n] { side += wide[n]; n += 1 }
    columns.insert(part, at: min(start + n, columns.count)); first = columns[start].id
  }

  /// Shows `rows` windows of the column with the number `n`, from the one at the place `first` on, or else the last ones.
  public mutating func show(_ rows: Int, of n: Int, from first: Int) {
    let count = columns[n].windows.count, at = max(0, min(first, count - rows))
    for k in 0..<count { columns[n].windows[k].seen = k >= at && k < at + rows }
  }
  private func shown(_ n: Int) -> [Int] { columns[n].windows.indices.filter { columns[n].windows[$0].seen == true } }
  /// Moves the window `id` into the column with the number `to`, at the height `y` of the windows in view, which have `room` points. It takes the rest of the
  /// window at that place. A column shows `rows` windows. The sizes of both columns must be in points.
  public mutating func put(window id: String, into to: Int, y: Double, room: Double, rows: Int) {
    guard let from = column(of: id), let was = columns[from].windows.firstIndex(where: { $0.id == id }), from != to || columns[from].windows.count > 1 else { return }
    var part = columns[from].windows.remove(at: was)
    let left = shown(from)
    if !left.isEmpty { columns[from].windows[left[max(left.filter { $0 < was }.count - 1, 0)]].size += part.size }
    if from != to { show(rows, of: from, from: left.first ?? 0) }
    let seen = shown(to), least = Self.lowest, first = seen.first ?? 0; var all = columns[to].windows, at = all.count
    if seen.isEmpty { part.size = room }
    else if y < least / 2 {
      part.size = max(min(part.size, all[first].size - least), least); all[first].size = max(all[first].size - part.size, least); at = first
    } else {
      var start = 0.0, n = 0
      while n < seen.count - 1 && y >= start + all[seen[n]].size { start += all[seen[n]].size; n += 1 }
      let whole = all[seen[n]].size
      all[seen[n]].size = max(min(y - start, whole - least), least); part.size = max(whole - all[seen[n]].size, least); at = seen[n] + 1
    }
    all.insert(part, at: at); columns[to].windows = all
    // The view moves as little as possible.
    let top = first + (at <= first ? 1 : 0); show(rows, of: to, from: at < top ? at : max(top, at - rows + 1))
  }

  /// The width of the column with the number `n`: that of its place, or for a column out of view, of the place where it would be.
  public func width(of n: Int) -> Double { let wide = widths; return wide[((n - at) % wide.count + wide.count) % wide.count] }

  /// Moves the window `id` to the place `at` among the other windows of the column with the number `to`. In another column it takes half of the space of the window beside it.
  public mutating func move(window id: String, into to: Int, at: Int) {
    guard columns.indices.contains(to), let from = column(of: id), let was = columns[from].windows.firstIndex(where: { $0.id == id }) else { return }
    var part = columns[from].windows.remove(at: was)
    if from != to {
      if !columns[from].windows.isEmpty { columns[from].windows[max(was - 1, 0)].size += part.size }
      let beside = columns[to].windows.indices.contains(at - 1) ? at - 1 : at
      if columns[to].windows.indices.contains(beside) { columns[to].windows[beside].size /= 2; part.size = columns[to].windows[beside].size } else { part.size = 1 }
    }
    columns[to].windows.insert(part, at: min(at, columns[to].windows.count))
  }
  /// Moves the column `id` to the number `to` among the others.
  public mutating func move(column id: String, to: Int) {
    guard let from = columns.firstIndex(where: { $0.id == id }) else { return }
    let part = columns.remove(at: from); columns.insert(part, at: min(to, columns.count))
  }

  /// Divides the space of two places beside each other: the first of them gets `size` points. No column is narrower than `least`.
  public mutating func divide(place n: Int, size: Double, least: Double) {
    var wide = widths; guard n + 1 < wide.count else { return }
    let both = wide[n] + wide[n + 1]
    wide[n] = max(least, min(both - least, size)); wide[n + 1] = both - wide[n]; shares = wide
  }
}

/// Returns the letter of the window at the place `n` of its column, from 0: a to z, then aa, ab and so on.
public func letter(_ n: Int) -> String { (n < 26 ? "" : letter(n / 26 - 1)) + String(UnicodeScalar(UInt8(97 + n % 26))) }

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
