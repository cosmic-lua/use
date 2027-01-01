import Host
import Inside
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
    #if targetEnvironment(simulator)
    let seal = Stand()
    #else
    let seal = Enclave(after: App.active)
    #endif
    let session = Session(folders.last, of: folders, seal: seal, able: ["Draw", "Keys", "Lock", "Screen", "Tailnet"]) { name in
      let root = folders.folder(name), places = Places(disk: root.appendingPathComponent("disk"), root: root)
      return Environment(name: name, places: places, keys: Keychain(name), carry: Inside.carry(places, parts: parts), nap: Nap(places, build: App.build, safe: Closed(name, build: App.build)))
    }
    let page = Page(session); page.dress(); session.start(); return page
  }()
  /// This version of the app.
  private static let build: String = {
    let info = Bundle.main.infoDictionary ?? [:], made = Bundle.main.executablePath.flatMap { try? FileManager.default.attributesOfItem(atPath: $0)[.modificationDate] as? Date }
    return "\(info["CFBundleVersion"] as? String ?? "") \(info["Commit"] as? String ?? "") \(made?.timeIntervalSince1970 ?? 0)"
  }()
  /// Waits until the person sees the app. Before that, iOS does not ask for Face ID.
  @MainActor private static func active() async {
    while UIApplication.shared.applicationState != .active { try? await Task.sleep(for: .milliseconds(50)) }
  }
  func application(_: UIApplication, configurationForConnecting session: UISceneSession, options _: UIScene.ConnectionOptions) -> UISceneConfiguration {
    let one = UISceneConfiguration(name: nil, sessionRole: session.role); one.delegateClass = Scene.self; return one
  }
  func applicationWillTerminate(_: UIApplication) { Self.page.session.close() }
}

#if targetEnvironment(simulator)
/// A simulator has no Secure Enclave and no person, so there the record of a locked disk is its key.
private final class Stand: Seal {
  func make() async throws -> (key: Data, record: Data) { let key = Data((0..<32).map { _ in UInt8.random(in: 0...255) }); return (key, key) }
  func open(_ record: Data) async throws -> Data { record }
}
#endif

final class Scene: UIResponder, UIWindowSceneDelegate {
  var window: UIWindow?
  func scene(_ scene: UIScene, willConnectTo _: UISceneSession, options _: UIScene.ConnectionOptions) {
    guard let scene = scene as? UIWindowScene else { return }
    let window = UIWindow(windowScene: scene); self.window = window
    window.rootViewController = Desk()
    #if targetEnvironment(simulator)
    if Trial.asked { window.rootViewController = Trial() }
    #endif
    window.makeKeyAndVisible()
  }
  // A trial has no page.
  private var page: Page? { window?.rootViewController is Desk ? App.page : nil }
  func sceneDidEnterBackground(_: UIScene) { page?.goes_away() }
  func sceneDidBecomeActive(_: UIScene) { page?.wakes() }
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
