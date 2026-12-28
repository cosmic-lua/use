import Host
import UIKit

/// The app for the iPhone and the iPad: `cosmic machine` in this process, and its windows (static/home/apps/windows/main.tl) as native views.
@main
final class App: UIResponder, UIApplicationDelegate {
  func application(_: UIApplication, configurationForConnecting session: UISceneSession, options _: UIScene.ConnectionOptions) -> UISceneConfiguration {
    let one = UISceneConfiguration(name: nil, sessionRole: session.role); one.delegateClass = Scene.self; return one
  }
}

final class Scene: UIResponder, UIWindowSceneDelegate {
  var window: UIWindow?
  func scene(_ scene: UIScene, willConnectTo _: UISceneSession, options _: UIScene.ConnectionOptions) {
    guard let scene = scene as? UIWindowScene else { return }
    let window = UIWindow(windowScene: scene); self.window = window
    window.rootViewController = Desk(); window.makeKeyAndVisible()
  }
}

/// The screen with the page.
final class Desk: UIViewController {
  private(set) lazy var page: Page = {
    let parts = Bundle.main.resourceURL!.appendingPathComponent("parts")
    // Files, and not caches, which iOS can delete. It also copies them to a new iPhone.
    let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("machine")
    return Page(root: root, parts: parts, keys: Keychain())
  }()
  override func loadView() { view = page }
  override func viewDidLoad() {
    super.viewDidLoad(); Look.fonts(in: page.parts.appendingPathComponent("fonts")); page.dress(); page.start()
    let notes = NotificationCenter.default
    notes.addObserver(self, selector: #selector(keyboard), name: UIResponder.keyboardWillChangeFrameNotification, object: nil)
    registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (self: Desk, _: UITraitCollection) in self.page.dress() }
  }
  override var preferredStatusBarStyle: UIStatusBarStyle { page.look.bright ? .darkContent : .lightContent }

  /// The keyboard covers the page, so the page ends above it.
  @objc private func keyboard(_ note: Notification) {
    guard let end = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
    let covered = max(page.bounds.maxY - page.convert(end, from: nil).minY, 0)
    let time = note.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? Double ?? 0
    page.covered = covered < 1 ? 0 : covered
    UIView.animate(withDuration: time) { self.page.setNeedsLayout(); self.page.layoutIfNeeded() }
  }
}
