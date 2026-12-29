import Foundation

/// A line of the program that holds the windows. static/home/lib/host.tl names each `kind` and its fields.
public struct Message: Decodable, Sendable {
  public struct Row: Codable, Equatable, Sendable {
    /// `seen` tells whether it is in view, and `how` whether it has all the space (`all`) or shows only its `tag`.
    public var id: String, size: Double, seen: Bool? = nil, how: String? = nil
    public init(id: String, size: Double) { self.id = id; self.size = size }
  }
  public struct Column: Codable, Equatable, Sendable {
    public var id: String, size: Double, windows: [Row], seen: Bool? = nil
    public init(id: String, size: Double, windows: [Row]) { self.id = id; self.size = size; self.windows = windows }
  }
  public struct State: Decodable, Equatable, Sendable {
    public var rendered = false, running = false, changed = false, input = false, free = false, fits = false, console = false, hidden = ""
    public init() {}
  }

  /// A line of the list below a tag. `note` is at its right end, and `here` is true for a command of a tag.
  public struct Choice: Decodable, Sendable, Equatable { public let text: String, note: String?, here: Bool? }

  public var kind = ""
  public var id: String?, text: String?, html: String?, places: [[Int]]?, name: String?, ranges: [[Int]]?, dim: [[Int]]?, from: Int?, to: Int?, jump: Bool?, mine: Bool?
  public var columns: [Column]?, count: Int?, rows: Int?, first: String?, shares: String?, state: State?, work: String?, says: String?
  public var colors: Named<[Int]>?, units: Int?, times: Named<String>?, shortcuts: Named<String>?, own: [String]?, theme: Style?
  public var marks: [Mark]?, comments: [Remark]?, tool: String?
  public var choices: [Choice]?, at: Int?, sections: [Section]?
  public var how: String?, body: Bool?, anew: Bool?, by: Int?, n: Int?, took: Double?, listens: Bool?, levels: [Double]?, error: String?, data: String?, host: String?, key: String?
}

/// A table by name. An empty one can arrive as an empty list, because Teal has one kind of table.
public struct Named<Value: Decodable & Sendable>: Decodable, Sendable {
  public var all: [String: Value]
  public init(from decoder: Decoder) throws {
    let box = try decoder.singleValueContainer()
    if let none = try? box.decode([Value].self), none.isEmpty { all = [:] } else { all = try box.decode([String: Value].self) }
  }
}

/// Returns `value` as JSON, in one line.
public func json(_ value: Any) -> String {
  String(decoding: try! JSONSerialization.data(withJSONObject: value, options: [.fragmentsAllowed, .sortedKeys, .withoutEscapingSlashes]), as: UTF8.self)
}
