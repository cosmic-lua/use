import Foundation

/// The places of all windows and columns in the map, and what a drag in it means. An app draws them.
public struct Overview {
  /// A window or a column in the map, with the number of its column.
  public struct Part {
    public var id: String, column: Int, box: CGRect, name: String
    public init(id: String, column: Int, box: CGRect, name: String) { self.id = id; self.column = column; self.box = box; self.name = name }
  }
  /// The place for a part: the number of its new column and its place there, or its new number, and a line that marks it.
  public struct Place { public var column: Int, at: Int, mark: CGRect }

  public var windows: [Part] = [], columns: [Part] = []
  /// The height of the bar above a column, with its number.
  private let bar: CGFloat
  public init(bar: CGFloat) { self.bar = bar }

  /// Returns how much all columns, which are `whole` wide and high together, become smaller in `room`.
  public func scale(_ whole: CGSize, in room: CGSize) -> CGFloat { max(min((room.width - 24) / max(whole.width, 1), (room.height - bar - 24) / max(whole.height, 1), 0.85), 0.01) }
  public func has(_ id: String) -> Bool { (windows + columns).contains { $0.id == id } }
  /// Returns the window or the column at a point. The bar of a column belongs to it.
  public func hit(_ point: CGPoint) -> Part? {
    windows.first { $0.box.contains(point) } ?? columns.first { CGRect(x: $0.box.minX, y: $0.box.minY - bar, width: $0.box.width, height: $0.box.height + bar).contains(point) }
  }
  /// Returns the place for the window or column `id` at a point.
  public func place(_ id: String, _ point: CGPoint) -> Place? {
    if columns.contains(where: { $0.id == id }) {
      let all = columns.filter { $0.id != id }, at = all.filter { point.x > $0.box.midX }.count, side = at < all.count ? all[at].box.minX : all.last?.box.maxX ?? 0
      return Place(column: at, at: 0, mark: CGRect(x: side - 2, y: columns[0].box.minY, width: 4, height: columns.map(\.box.height).max()!))
    }
    let far = { (one: Part) in max(one.box.minX - point.x, point.x - one.box.maxX, 0) }
    guard let to = columns.min(by: { far($0) < far($1) }) else { return nil }
    let all = windows.filter { $0.column == to.column && $0.id != id }, at = all.filter { point.y > $0.box.midY }.count
    return Place(column: to.column, at: at, mark: CGRect(x: to.box.minX, y: (at < all.count ? all[at].box.minY : all.last?.box.maxY ?? to.box.minY) - 2, width: to.box.width, height: 4))
  }
  /// Returns the act that moves the window or column `id` to a place. That is among the others there, from 1.
  public func move(_ id: String, _ to: Place) -> String { columns.contains { $0.id == id } ? "move \(to.column + 1)" : "move \(columns[to.column].id) \(to.at + 1)" }
}
