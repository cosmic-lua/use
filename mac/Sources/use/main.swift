import AppKit
import Desk
import Host
import Inside
import Security

final class App: NSObject, NSApplicationDelegate {
  /// The signature of this app, which is another one for each version.
  private static let build: String = {
    var code: SecCode?, still: SecStaticCode?, about: CFDictionary?
    guard SecCodeCopySelf([], &code) == errSecSuccess, let code, SecCodeCopyStaticCode(code, [], &still) == errSecSuccess, let still, SecCodeCopySigningInformation(still, [], &about) == errSecSuccess,
      let sum = (about as? [CFString: Any])?[kSecCodeInfoUnique] as? Data else { return UUID().uuidString }
    return sum.map { String(format: "%02x", $0) }.joined()
  }()
  private var desk: Desk?
  /// The programs of the machine work in this app, so macOS must not slow it down while other windows cover it.
  private let works = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "programs and agents work in the machine")
  func applicationDidFinishLaunching(_: Notification) {
    let bundle = Bundle.main.resourceURL!, folders = Folders(first: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("use"))
    let desk = Desk(folders.last, of: folders, seal: Enclave(), pass: Passkey(), fonts: bundle.appendingPathComponent("fonts")) { name in
      let places = Places(disk: folders.folder(name)), computer = Computer(places, parts: bundle, cookie: folders.folder(""))
      return Environment(name: name, places: places, computer: computer, keys: Keychain(name), carry: Inside.carry(places, parts: bundle, computer: computer), nap: Nap(places, build: Self.build, safe: Closed(name, build: Self.build)))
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
