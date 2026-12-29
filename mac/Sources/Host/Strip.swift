import Foundation

private func mod(_ n: Int, _ of: Int) -> Int { of == 0 ? 0 : (n % of + of) % of }

/// The columns, their windows and the share of each. The columns stand in a ring, of which the page shows as many as fit. Each column keeps its
/// number, its place in `columns`. The widths belong to the places on the page, and not to the columns. static/app.js has the same rules (`view`, `Parts`).
///
/// This is a value, so a drag can start again from the layout before it.
public struct Strip {
  public typealias Column = Message.Column
  public typealias Row = Message.Row

  public var columns: [Column] = []
  /// The number of columns that the person wants to see, and the id of the first one in view.
  public var count = 2, first: String?
  /// The shares of the places, for each number of places that the page has shown.
  public var known: [Int: [Double]] = [:]
  /// The width of the page, and the minimum width of a column and height of a window.
  public var width = 0.0, narrowest = 320.0
  /// Whether the page shows one column, however wide it is.
  public var single = false
  public static let lowest = 34.0
  public init() {}

  public var at: Int { columns.firstIndex { $0.id == first } ?? 0 }
  /// How many columns the page shows.
  public var fits: Int { min(columns.count, single ? 1 : max(1, min(count, Int((width + 1) / least)))) }
  /// How many columns are out of view.
  public var more: Int { columns.count - fits }
  private var least: Double { max(1, min(narrowest, width)) }
  /// The numbers of the columns in view, from 0.
  public var seen: [Int] { (0..<fits).map { mod(at + $0, columns.count) } }
  public var shares: [Double] {
    get { known[fits] ?? (fits == 2 ? [0.6, 0.4] : Array(repeating: 1 / Double(max(fits, 1)), count: fits)) }
    set { let all = newValue.reduce(0, +); known[newValue.count] = newValue.map { ($0 / all * 1e4).rounded() / 1e4 } }
  }
  /// The width of each place, in points.
  public var widths: [Double] {
    let wide = shares.map { $0 * width }, short = wide.reduce(0) { $0 + max(least - $1, 0) }, spare = wide.reduce(0) { $0 + max($1 - least, 0) }
    return short > 0 && spare > 0 ? wide.map { $0 < least ? least : $0 - ($0 - least) * min(1, short / spare) } : wide
  }

  /// The number of the column that holds the window or is the column `id`.
  public func column(of id: String) -> Int? { columns.firstIndex { $0.id == id || $0.windows.contains { $0.id == id } } }

  /// Puts the first column in view right after a change: if all columns fit, they are in the order of their numbers.
  public mutating func settle() { if !columns.isEmpty { first = columns[more > 0 ? at : 0].id } }

  /// Moves the view by `by` columns, around the ring. The widths go along.
  public mutating func turn(by: Int) {
    guard more > 0, by != 0 else { return }
    let was = shares
    first = columns[mod(at + by, columns.count)].id
    shares = was.indices.map { was[mod($0 + by, was.count)] }
  }

  /// Brings the column with the number `n` into view, as near as possible, to columns that follow each other by number. A page with one column goes
  /// the shorter way around the ring.
  public mutating func show(_ n: Int) {
    let far = mod(n - at, columns.count)
    guard far >= fits else { return }
    if fits > 1 { turn(by: (n < at ? min(n, more) : n - fits + 1) - at) } else { let left = columns.count - far; turn(by: far <= left ? far : -left) }
  }

  /// Takes the columns of the program. If the first column in view is gone, the next one that is left takes its place.
  public mutating func lay(_ rows: [Column]) {
    let start = at, left = Set(rows.map(\.id)), old = columns
    if !old.isEmpty { first = old.indices.map { old[mod(start + $0, old.count)].id }.first { left.contains($0) } }
    columns = rows
    settle()
  }

  /// Moves the column `id` to the place at `x`. The other columns in view make room, and every place keeps its width.
  public mutating func put(column id: String, x: Double) {
    guard let from = columns.firstIndex(where: { $0.id == id }) else { return }
    let start = at, wide = widths, part = columns[from]
    var ring = columns.indices.map { columns[mod(start + $0, columns.count)] }.filter { $0.id != id }, n = 0, side = 0.0
    while n < wide.count - 1 && x >= side + wide[n] { side += wide[n]; n += 1 }
    ring.insert(part, at: n)
    columns = ring.indices.map { ring[mod($0 - start, ring.count)] }; first = ring[0].id
  }

  /// Moves the window `id` into the column with the number `to`, at the height `y` of `room` points. It takes the rest of the window at that place.
  /// The sizes of both columns must be in points.
  public mutating func put(window id: String, into to: Int, y: Double, room: Double) {
    guard let from = column(of: id), let was = columns[from].windows.firstIndex(where: { $0.id == id }), from != to || columns[from].windows.count > 1 else { return }
    var part = columns[from].windows.remove(at: was)
    if !columns[from].windows.isEmpty { columns[from].windows[max(was - 1, 0)].size += part.size }
    var all = columns[to].windows
    let least = Self.lowest
    if all.isEmpty { part.size = room; all = [part] }
    else if y < least / 2 {
      part.size = max(min(part.size, all[0].size - least), least); all[0].size = max(all[0].size - part.size, least)
      all.insert(part, at: 0)
    } else {
      var start = 0.0, n = 0
      while n < all.count - 1 && y >= start + all[n].size { start += all[n].size; n += 1 }
      let whole = all[n].size
      all[n].size = max(min(y - start, whole - least), least); part.size = max(whole - all[n].size, least)
      all.insert(part, at: n + 1)
    }
    columns[to].windows = all
  }

  /// The width of the column with the number `n`: that of its place, or for a column out of view, of the place where it would be.
  public func width(of n: Int) -> Double { widths[mod(mod(n - at, columns.count), fits)] }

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
    let part = columns.remove(at: from); columns.insert(part, at: min(to, columns.count)); settle()
  }

  /// Gives the window or the column in view `id` all the space that the others can spare. If it already has that space, makes all equal. The sizes must be in points.
  public mutating func most(_ id: String) {
    func grown(_ sizes: [Double], _ n: Int, _ least: Double, _ room: Double) -> [Double] {
      let spare = sizes.indices.allSatisfy { $0 == n || sizes[$0] <= least + 1 }
      return sizes.indices.map { spare ? 1 : $0 == n ? max(room - least * Double(sizes.count - 1), least) : least }
    }
    guard let n = column(of: id) else { return }
    if columns[n].id == id { if let place = seen.firstIndex(of: n) { shares = grown(widths, place, least, width) }; return }
    let sizes = columns[n].windows.map(\.size), its = columns[n].windows.firstIndex { $0.id == id }!
    for (k, size) in grown(sizes, its, Self.lowest, sizes.reduce(0, +)).enumerated() { columns[n].windows[k].size = size }
  }

  /// Divides the space of two places beside each other: the first of them gets `size` points.
  public mutating func divide(place n: Int, size: Double) {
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
