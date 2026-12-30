import Cocoa

/// Flutter keeps what it has drawn into for the next pictures, and looks only at the size of the first. A window that went
/// from one size to another and back got one of the wrong size then, and the app crashed. macOS 27 does that when it fills
/// the screen with a window. Flutter repaired it in flutter/flutter#192522, which is in no stable version yet. With the
/// first one that has it, this can go.
func refuseWrongSizes() {
  let name = NSSelectorFromString("removeSurfaceForSize:")
  guard let method = NSClassFromString("FlutterBackBufferCache").flatMap({ class_getInstanceMethod($0, name) }) else { return }

  typealias Original = @convention(c) (NSObject, Selector, NSSize) -> NSObject?
  let original = unsafeBitCast(method_getImplementation(method), to: Original.self)
  let careful: @convention(block) (NSObject, NSSize) -> NSObject? = { cache, size in
    guard let kept = original(cache, name, size), (kept.value(forKey: "size") as? NSValue)?.sizeValue == size else { return nil }

    return kept
  }
  method_setImplementation(method, imp_implementationWithBlock(careful))
}
