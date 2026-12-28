import Foundation
import Host
import Inside
let begin = Date(), root = FileManager.default.temporaryDirectory.appendingPathComponent("probe-\(getpid())")
let machine = Machine(try Inside(root: root, parts: URL(fileURLWithPath: CommandLine.arguments[1]).absoluteURL), first: "/boot/main.tl")
func say(_ text: String) { print(String(format: "%.2f", Date().timeIntervalSince(begin)), text); fflush(stdout) }
machine.heard = { all in for one in all { say(one.kind) } }
machine.failed = { say("FAILED \($0) \($1)") }
try machine.start(keys: [:]); machine.call("page/room", json(["width": 393, "zone": "UTC", "parts": []]), n: 1)
RunLoop.main.run(until: Date().addingTimeInterval(20)); say("stop"); machine.stop(); say("stopped")
