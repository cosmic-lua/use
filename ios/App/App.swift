import Host
import UIKit

/// The app for the iPhone and the iPad: `cosmic machine` in this process, and its windows (static/home/apps/windows/main.tl) as native views.
@main
final class App: UIResponder, UIApplicationDelegate {
  /// The page with the machine. There is one for all environments, and it outlives a scene that iOS ends.
  static let page = {
    let parts = Bundle.main.resourceURL!.appendingPathComponent("parts")
    Look.fonts(in: parts.appendingPathComponent("fonts"))
    // Files, and not caches, which iOS can delete. It also copies them to a new iPhone.
    let folders = Folders(first: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("machine"))
    let page = Page(folders.last, of: folders, parts: parts); page.dress(); page.start(); return page
  }()
  func application(_: UIApplication, configurationForConnecting session: UISceneSession, options _: UIScene.ConnectionOptions) -> UISceneConfiguration {
    let one = UISceneConfiguration(name: nil, sessionRole: session.role); one.delegateClass = Scene.self; return one
  }
  /// The person has locked the device. The keychain closes a few seconds later, and then a sign-in that changes could not be stored.
  func applicationProtectedDataWillBecomeUnavailable(_: UIApplication) { Self.page.sleeps() }
  func applicationWillTerminate(_: UIApplication) { Self.page.close() }
}

final class Scene: UIResponder, UIWindowSceneDelegate {
  var window: UIWindow?
  func scene(_ scene: UIScene, willConnectTo _: UISceneSession, options _: UIScene.ConnectionOptions) {
    guard let scene = scene as? UIWindowScene else { return }
    let window = UIWindow(windowScene: scene); self.window = window
    window.rootViewController = Desk(); window.makeKeyAndVisible()
  }
  func sceneDidEnterBackground(_: UIScene) { App.page.goes_away() }
  func sceneDidBecomeActive(_: UIScene) { App.page.wakes() }
}

/// The screen with the page.
final class Desk: UIViewController {
  private var page: Page { App.page }
  override func loadView() {
    view = UIView(frame: page.bounds); page.frame = view.bounds; page.autoresizingMask = [.flexibleWidth, .flexibleHeight]; page.covered = 0; view.addSubview(page)
  }
  override func viewDidAppear(_ animated: Bool) { super.viewDidAppear(animated); page.rests() }
  override func viewDidLoad() {
    super.viewDidLoad(); page.dress()
    let notes = NotificationCenter.default
    notes.addObserver(self, selector: #selector(keyboard), name: UIResponder.keyboardWillChangeFrameNotification, object: nil)
    registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (self: Desk, _: UITraitCollection) in self.page.dress() }
  }
  override var preferredStatusBarStyle: UIStatusBarStyle { page.look.bright ? .darkContent : .lightContent }

  /// The keyboard covers the page, so the page ends above it.
  @objc private func keyboard(_ note: Notification) {
    guard let end = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect, let screen = page.window?.screen else { return }
    // A keyboard that floats over an iPad covers no edge.
    let its = page.convert(end, from: screen.coordinateSpace).intersection(page.bounds), covered = its.isEmpty || its.maxY < page.bounds.maxY - 1 || its.width < page.bounds.width * 0.9 ? 0 : its.height
    let time = note.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? Double ?? 0
    // A window that is new has its place before the keyboard moves the page, or it would grow out of a corner.
    UIView.performWithoutAnimation { page.layoutIfNeeded() }
    page.covered = covered
    UIView.animate(withDuration: time) { self.page.setNeedsLayout(); self.page.layoutIfNeeded(); self.page.shows() }
  }
}
