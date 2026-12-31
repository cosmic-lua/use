import AppKit
import Desk
import Host
import Inside
import Security

/// The address of the `cosmic machine --page` for an app of the trial branch (cmd/mac/main.tl trial), or nil in the app of Apple.
let trial = Bundle.main.object(forInfoDictionaryKey: "Trial") as? String

/// Stands for the passkey in an app of the trial branch, because macOS gives passkeys only to an app that Apple signed. The key is in the keychain of this Mac.
final class Local: Seal {
  private let its: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: "as.cosmic.trial computer"]
  func make() async throws -> (key: Data, record: Data) {
    let key = Data((0..<32).map { _ in UInt8.random(in: 0...255) }); SecItemDelete(its as CFDictionary)
    let status = SecItemAdd(its.merging([kSecValueData: key]) { $1 } as CFDictionary, nil)
    if status != errSecSuccess { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
    return (key, Data("trial".utf8))
  }
  func open(_: Data) async throws -> Data {
    var found: CFTypeRef?
    guard SecItemCopyMatching(its.merging([kSecReturnData: true]) { $1 } as CFDictionary, &found) == errSecSuccess, let key = found as? Data else { throw Fault("the keychain has no key for your computer") }
    return key
  }
}

/// Keeps the keys of an environment in the person's keychain, by the id of the app and the name of the environment, where the programs of the machine cannot
/// read them.
final class Keychain: Keys {
  private let its: [CFString: Any]
  init(_ name: String) { its = [kSecClass: kSecClassGenericPassword, kSecAttrService: (Bundle.main.bundleIdentifier ?? "as.cosmic.app") + (name.isEmpty ? "" : "~\(name)")] }
  func all() -> [String: String] {
    var found: CFTypeRef?
    guard SecItemCopyMatching(its.merging([kSecMatchLimit: kSecMatchLimitAll, kSecReturnAttributes: true]) { $1 } as CFDictionary, &found) == errSecSuccess, let items = found as? [[CFString: Any]] else { return [:] }
    var out: [String: String] = [:]
    for host in items.compactMap({ $0[kSecAttrAccount] as? String }) {
      var data: CFTypeRef?
      if SecItemCopyMatching(its.merging([kSecAttrAccount: host, kSecReturnData: true]) { $1 } as CFDictionary, &data) == errSecSuccess, let data = data as? Data { out[host] = String(decoding: data, as: UTF8.self) }
    }
    return out
  }
  func keep(_ key: String?, for host: String) throws {
    let one = its.merging([kSecAttrAccount: host]) { $1 }
    guard let key else {
      let status = SecItemDelete(one as CFDictionary)
      if status != errSecSuccess, status != errSecItemNotFound { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
      return
    }
    let data = [kSecValueData: Data(key.utf8)]
    var status = SecItemUpdate(one as CFDictionary, data as CFDictionary)
    if status == errSecItemNotFound { status = SecItemAdd(one.merging(data) { $1 } as CFDictionary, nil) }
    if status != errSecSuccess { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
  }
}

/// Keeps the key of the machine of an environment that the app saved when it closed.
final class Closed: Safe {
  private let its: [CFString: Any]
  init(_ name: String) { its = [kSecClass: kSecClassGenericPassword, kSecAttrService: "\(trial == nil ? "as.cosmic.use" : "as.cosmic.trial") saved machine" + (name.isEmpty ? "" : "~\(name)"), kSecAttrAccount: Closed.build] }
  /// The signature of this app, which is another one for each version.
  static let build: String = {
    var code: SecCode?, still: SecStaticCode?, about: CFDictionary?
    guard SecCodeCopySelf([], &code) == errSecSuccess, let code, SecCodeCopyStaticCode(code, [], &still) == errSecSuccess, let still, SecCodeCopySigningInformation(still, [], &about) == errSecSuccess,
      let sum = (about as? [CFString: Any])?[kSecCodeInfoUnique] as? Data else { return UUID().uuidString }
    return sum.map { String(format: "%02x", $0) }.joined()
  }()
  func put(_ key: Data) throws {
    SecItemDelete(its as CFDictionary)
    let status = SecItemAdd(its.merging([kSecValueData: key]) { $1 } as CFDictionary, nil)
    if status != errSecSuccess { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
  }
  func take() -> Data? {
    var found: CFTypeRef?; defer { SecItemDelete(its as CFDictionary) }
    return SecItemCopyMatching(its.merging([kSecReturnData: true]) { $1 } as CFDictionary, &found) == errSecSuccess ? found as? Data : nil
  }
}

final class App: NSObject, NSApplicationDelegate {
  private var desk: Desk?
  /// The programs of the machine work in this app, so macOS must not slow it down while other windows cover it.
  private let works = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "programs and agents work in the machine")
  func applicationDidFinishLaunching(_: Notification) {
    let bundle = Bundle.main.resourceURL!, folders = Folders(first: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("use"))
    let desk = Desk(folders.last, of: folders, seal: Enclave(), pass: trial == nil ? Passkey() : Local(), fonts: bundle.appendingPathComponent("fonts")) { name in
      let places = Places(disk: folders.folder(name), computer: trial ?? "http://localhost:8100"), computer = Computer(places, cookie: folders.folder(""))
      return Environment(name: name, places: places, computer: computer, keys: Keychain(name), carry: Inside.carry(disk: places.disk, parts: bundle, computer: computer), nap: Nap(places, build: Closed.build, safe: Closed(name)))
    }
    self.desk = desk
    if let style = UserDefaults.standard.data(forKey: "theme").flatMap({ try? JSONDecoder().decode(Style.self, from: $0) }) { desk.page.style = style }
    desk.window.setFrameAutosaveName("page"); desk.window.makeKeyAndOrderFront(nil); NSApp.activate(); desk.page.start()
  }
  func applicationShouldTerminateAfterLastWindowClosed(_: NSApplication) -> Bool { true }
  func applicationWillTerminate(_: Notification) {
    if let desk { UserDefaults.standard.set(try? JSONEncoder().encode(desk.page.style), forKey: "theme"); desk.page.close() }
  }
}

/// The menus. The commands of the windows are in their tags, and their keys in the file `shortcuts.tl`, so the menus have only what every app has.
func menus() -> NSMenu {
  let all = NSMenu()
  func menu(_ title: String, _ items: [(String, Selector, String)]) {
    let one = NSMenuItem(), its = NSMenu(title: title); one.submenu = its; all.addItem(one)
    for (name, action, key) in items { its.addItem(withTitle: name, action: action, keyEquivalent: key) }
  }
  menu("cosmic", [("Hide cosmic", #selector(NSApplication.hide(_:)), "h"), ("Quit cosmic", #selector(NSApplication.terminate(_:)), "q")])
  menu("Edit", [("Cut", #selector(NSText.cut(_:)), "x"), ("Copy", #selector(NSText.copy(_:)), "c"), ("Paste", #selector(NSText.paste(_:)), "v"), ("Select All", #selector(NSText.selectAll(_:)), "a")])
  menu("Window", [("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m"), ("Zoom", #selector(NSWindow.performZoom(_:)), "")])
  return all
}

let app = NSApplication.shared, delegate = App()
app.setActivationPolicy(.regular); app.mainMenu = menus(); app.delegate = delegate
app.run()
