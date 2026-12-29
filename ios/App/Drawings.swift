import UIKit
import WebKit

/// Makes pictures of SVG, which iOS itself cannot draw from data. A web view that nobody sees draws one after the other, as a page draws an image: without
/// scripts and without the network.
final class Drawings: NSObject, WKNavigationDelegate {
  /// Is called when a new picture is there.
  var came: () -> Void = {}
  private var made: [String: UIImage] = [:], order: [String] = [], waits: [(place: String, xml: String)] = [], now: (place: String, xml: String)?
  /// The last picture at each place, which stays until the next one is there.
  private var last: [String: (xml: String, picture: UIImage)] = [:]
  private lazy var view: WKWebView = {
    let its = WKWebViewConfiguration(); its.defaultWebpagePreferences.allowsContentJavaScript = false
    let view = WKWebView(frame: .zero, configuration: its); view.navigationDelegate = self; view.isOpaque = false; view.backgroundColor = .clear; view.scrollView.backgroundColor = .clear; view.isUserInteractionEnabled = false; view.isAccessibilityElement = false
    view.accessibilityElementsHidden = true; return view
  }()
  /// The view must be in a window, or it draws nothing. It stands behind all others.
  func stand(in page: UIView) { page.insertSubview(view, at: 0) }

  /// Returns the picture of `xml`, or until it is made, the last one at `place`.
  func picture(_ xml: String, for place: String) -> UIImage? {
    if let one = last[place], one.xml == xml { return one.picture }
    if let one = made[xml] { last[place] = (xml, one); return one }
    if now?.xml != xml { waits.removeAll { $0.place == place }; waits.append((place, xml)); next() }
    return last[place]?.picture
  }
  /// Another environment can have other pictures at the same places.
  func forget() { (last, waits) = ([:], []) }
  private func next() {
    guard now == nil, !waits.isEmpty else { return }
    let one = waits.removeFirst(), xml = one.xml, size = Self.size(xml); now = one
    view.frame = CGRect(origin: .zero, size: size)
    view.loadHTMLString("<meta name=viewport content='width=device-width, initial-scale=1'><style>html, body { margin: 0; background: transparent } img { display: block; width: \(size.width)px; height: \(size.height)px }</style><img src='data:image/svg+xml;base64,\(Data(xml.utf8).base64EncodedString())'>", baseURL: nil)
  }
  func webView(_: WKWebView, didFinish _: WKNavigation!) {
    let its = WKSnapshotConfiguration(); its.afterScreenUpdates = true
    view.takeSnapshot(with: its) { [weak self] image, _ in self?.done(image) }
  }
  func webView(_: WKWebView, didFail _: WKNavigation!, withError _: Error) { done(nil) }
  func webView(_: WKWebView, didFailProvisionalNavigation _: WKNavigation!, withError _: Error) { done(nil) }
  func webViewWebContentProcessDidTerminate(_: WKWebView) { done(nil) }
  private func done(_ image: UIImage?) {
    guard let one = now else { return }
    now = nil
    if let image { made[one.xml] = image; order.append(one.xml); if order.count > 100 { made[order.removeFirst()] = nil }; came() }
    next()
  }

  /// Returns the size that a browser gives an SVG: its width and height, or else its view box.
  static func size(_ xml: String) -> CGSize {
    guard let head = xml.firstMatch(of: /<svg[^>]*>/)?.0 else { return CGSize(width: 300, height: 150) }
    func number(_ name: String) -> Double? { (try? Regex("\\s\(name)\\s*=\\s*[\"']([\\d.]+)(px)?[\"']", as: (Substring, Substring, Substring?).self)).flatMap { head.firstMatch(of: $0) }.flatMap { Double($0.1) } }
    let box = head.firstMatch(of: /viewBox\s*=\s*["']([^"']+)["']/).map { $0.1.split(whereSeparator: { $0 == " " || $0 == "," }).compactMap { Double($0) } } ?? []
    let part = box.count == 4 && box[2] > 0 && box[3] > 0 ? box[3] / box[2] : 0.5
    let wide = number("width") ?? number("height").map { $0 / part } ?? (box.count == 4 ? box[2] : 300), high = number("height") ?? wide * part
    return CGSize(width: min(max(wide, 1), 4000), height: min(max(high, 1), 4000))
  }
}
