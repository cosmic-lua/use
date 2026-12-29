import UIKit

/// One finger stays still, and another one beside it scrolls: that goes through the windows of a column, and the text stays where it is. static/app.js
/// has the same (`pair`). Two fingers that arrive together, or that both move, are not for this.
final class Beside: UIGestureRecognizer {
  /// The first finger is down at a place. The person can still mean something else.
  var rests: (CGPoint) -> Void = { _ in }
  /// Another finger comes at a place, moves by some points down, and leaves. It can come again while the first one stays.
  var begins: (CGPoint) -> Void = { _ in }, moves: (CGFloat) -> Void = { _ in }, ends: (CGFloat) -> Void = { _ in }
  /// The first finger has left, after a scroll or without one.
  var rested: () -> Void = {}
  private var first: (touch: UITouch, at: CGPoint)?, second: (touch: UITouch, y: CGFloat)?

  private func place(_ touch: UITouch) -> CGPoint { touch.location(in: view) }
  /// Whether the first finger is still where it came down.
  private var still: Bool { first.map { let at = place($0.touch); return hypot(at.x - $0.at.x, at.y - $0.at.y) <= 12 } == true }
  /// The second finger has left, or the first one no longer rests. Then the scroll goes back.
  private func leaves(_ far: CGFloat? = nil) { if let one = second { second = nil; ends(far ?? place(one.touch).y - one.y) } }
  private var trace = "trace"
  private var passive: Bool { UserDefaults.standard.bool(forKey: "passive") }
  private func note(_ kind: String, _ touches: Set<UITouch>) { trace += " " + kind + String(state.rawValue) + touches.map { "\(ObjectIdentifier($0).hashValue % 997)@\(Int(place($0).x)),\(Int(place($0).y))" }.joined(separator: "+"); view?.isAccessibilityElement = false; (view?.superview as? Page)?.traces(trace) }
  private func over(_ how: State = .ended) { state = state == .possible ? .failed : how }

  override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) { note("B", touches);
    for touch in touches.sorted(by: { $0.timestamp < $1.timestamp }) {
      guard let first = self.first else { self.first = (touch, place(touch)); came = touch.timestamp; rests(place(touch)); continue }
      if second != nil || touch === first.touch { continue }
      guard still, touch.timestamp - came >= 0.12 else { trace += " no\(still),\(touch.timestamp - came)"; return over() }
      second = (touch, place(touch).y); if passive { note("P", []) } else { state = state == .possible ? .began : .changed; note("S", [touch]) }; begins(place(touch)); note("s", [])
    }
  }
  private var came = 0.0
  override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) { note("M", touches);
    if !still { leaves(0); return over() }
    if let one = second, touches.contains(one.touch) { if !passive { state = .changed }; moves(place(one.touch).y - one.y) }
  }
  override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { note("E", touches);
    let gone = first.map { touches.contains($0.touch) } ?? true
    if let one = second, gone || touches.contains(one.touch) { leaves() }
    if gone { over() }
  }
  override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { note("C", touches); leaves(0); over(.cancelled) }
  override func reset() { note("R", []); leaves(0); first = nil; rested() }
  // A finger that stays still also selects a word, and that must not end this.
  override func canBePrevented(by _: UIGestureRecognizer) -> Bool { false }
}
