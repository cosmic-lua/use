/// A drag of a handle or a line, as `Drag` in static/page/drag.js. The page shows what the program answers to each act. The next act waits until the page has drawn
/// the last answer, and only the newest counts.
@MainActor final class Drag {
  let id: String
  /// The act for the present place of the mouse.
  private(set) var act = ""
  private var sent: String?, waits: Int?
  /// Asks the program what an act would do, and returns the number of that call. Draws what has come.
  private let tries: (String) -> Int, draws: () -> Void
  init(_ id: String, tries: @escaping (String) -> Int, draws: @escaping () -> Void) { self.id = id; self.tries = tries; self.draws = draws }
  func shows(_ act: String) { self.act = act; if waits == nil, act != sent { sent = act; waits = tries(act) } }
  /// The program has done the call `n`, and the page has its answer.
  func did(_ n: Int) { if let waits, n >= waits { draws(); self.waits = nil; shows(act) } }
}
