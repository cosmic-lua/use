import Foundation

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
