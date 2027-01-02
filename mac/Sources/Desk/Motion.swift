import AppKit

/// A short move, fast at first and then slower, as in static/page/elements.js (`QUICK`). A person who asks macOS for less motion sees only its end, and so does a page
/// that is not on the screen.
final class Glide: NSObject {
  private var link: CADisplayLink?, clock: Timer?, began = 0.0, step: ((Double) -> Void)?
  /// Moves without a screen, for a test.
  static var tried = false
  static let quick = 0.14
  /// Whether nothing moves in `view`.
  static func still(_ view: NSView) -> Bool { !tried && (NSWorkspace.shared.accessibilityDisplayShouldReduceMotion || view.window?.occlusionState.contains(.visible) != true) }
  var goes: Bool { step != nil }
  /// Calls `step` with the part of the way for each frame, the last time with 1.
  func run(in view: NSView, _ step: @escaping (Double) -> Void) {
    stop(); if Self.still(view) { return step(1) }
    self.step = step; began = CACurrentMediaTime()
    if Self.tried { let one = Timer(timeInterval: 1 / 60, repeats: true) { [weak self] _ in self?.frame() }; clock = one; RunLoop.main.add(one, forMode: .common) }
    else { let one = view.displayLink(target: self, selector: #selector(frame)); link = one; one.add(to: .main, forMode: .common) }
  }
  func stop() { link?.invalidate(); link = nil; clock?.invalidate(); clock = nil; step = nil }
  @objc private func frame() {
    let part = min((CACurrentMediaTime() - began) / Self.quick, 1), step = step; if part >= 1 { stop() }
    step?(1 - pow(1 - part, 3))
  }
}

/// The sign of work: the icon in one color. The planet travels around the c, and the sun stands still, as in static/style.css (`.orbit`).
final class Orbit: NSView {
  private let ring = CAShapeLayer(), sun = CAShapeLayer(), planet = CALayer(), gap = CAShapeLayer(), dot = CAShapeLayer()
  var side: CGFloat = 0
  init() {
    super.init(frame: .zero); wantsLayer = true
    for one in [ring, planet, sun] { layer!.addSublayer(one) }; for one in [gap, dot] { planet.addSublayer(one) }
    setAccessibilityElement(true); setAccessibilityLabel("It works")
  }
  required init?(coder: NSCoder) { fatalError() }
  /// `behind` is the color of what is behind the sign. It keeps the planet apart from the c.
  func dress(_ look: Look, behind: NSColor, side: CGFloat) {
    self.side = side; let one = look.link.blended(withFraction: 0.5, of: look.paper) ?? look.link, box = CGRect(x: 0, y: 0, width: side, height: side), middle = CGPoint(x: side / 2, y: side / 2), scale = window?.backingScaleFactor ?? 2
    CATransaction.begin(); CATransaction.setDisableActions(true); defer { CATransaction.commit() }
    for its in [ring, sun, gap, dot] { its.frame = box; its.contentsScale = scale }; planet.frame = box
    let out = side * 0.43, arc = CGMutablePath(); arc.addArc(center: middle, radius: out * 0.8, startAngle: -.pi / 6, endAngle: -.pi * 291 / 180, clockwise: true)
    ring.path = arc; ring.fillColor = nil; ring.strokeColor = one.cgColor; ring.lineWidth = out * 0.4
    let star = CGMutablePath(), size = side * 0.46
    star.addLines(between: [(50, 0), (57, 32), (78, 22), (68, 43), (100, 50), (68, 57), (78, 78), (57, 68), (50, 100), (43, 68), (22, 78), (32, 57), (0, 50), (32, 43), (22, 22), (43, 32)].map { CGPoint(x: side * 0.27 + size * $0.0 / 100, y: side * 0.27 + size * (100 - $0.1) / 100) }); star.closeSubpath()
    sun.path = star; sun.fillColor = one.cgColor
    func circle(_ radius: CGFloat) -> CGPath { CGPath(ellipseIn: CGRect(x: side * 0.79 - radius, y: side * 0.715 - radius, width: 2 * radius, height: 2 * radius), transform: nil) }
    gap.path = circle(side * 0.168); gap.fillColor = behind.cgColor; dot.path = circle(side * 0.1134); dot.fillColor = one.cgColor
  }
  override var isHidden: Bool { didSet { if isHidden != oldValue { turns() } } }
  override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); turns() }
  private func turns() {
    planet.removeAnimation(forKey: "turn"); if isHidden || window == nil || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { return }
    let one = CABasicAnimation(keyPath: "transform.rotation.z"); one.fromValue = 0; one.toValue = -2 * Double.pi; one.duration = 2; one.repeatCount = .infinity; one.isRemovedOnCompletion = false; planet.add(one, forKey: "turn")
  }
}
