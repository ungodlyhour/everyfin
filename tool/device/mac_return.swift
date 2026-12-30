import Cocoa

guard let pid = Int32(CommandLine.arguments[1]),
  NSWorkspace.shared.frontmostApplication?.processIdentifier == pid
else {
  fatalError("Everyfin is not the active app")
}

for down in [true, false] {
  let key = CGEvent(keyboardEventSource: nil, virtualKey: 36, keyDown: down)!
  key.post(tap: .cghidEventTap)
}
