import Cocoa
import FlutterMacOS
import GameController

/// Only the controllers already paired with the Mac. Dart owns the buttons and their timing.
final class Gamepads: NSObject, FlutterStreamHandler {
  private unowned let window: NSWindow
  private var tell: FlutterEventSink?
  private var nextID = 0
  private var controllers: [GCController: Int] = [:]

  init(_ messenger: FlutterBinaryMessenger, window: NSWindow) {
    self.window = window
    super.init()
    FlutterEventChannel(name: "client/gamepads", binaryMessenger: messenger).setStreamHandler(self)
  }

  func onListen(withArguments _: Any?, eventSink tell: @escaping FlutterEventSink) -> FlutterError? {
    self.tell = tell
    let center = NotificationCenter.default
    center.addObserver(self, selector: #selector(connected), name: .GCControllerDidConnect, object: nil)
    center.addObserver(self, selector: #selector(disconnected), name: .GCControllerDidDisconnect, object: nil)
    center.addObserver(self, selector: #selector(left), name: NSWindow.didResignKeyNotification, object: window)
    center.addObserver(self, selector: #selector(returned), name: NSWindow.didBecomeKeyNotification, object: window)
    for controller in GCController.controllers() { follow(controller) }
    return nil
  }

  func onCancel(withArguments _: Any?) -> FlutterError? {
    NotificationCenter.default.removeObserver(self)
    for controller in controllers.keys { controller.extendedGamepad?.valueChangedHandler = nil }
    controllers.removeAll()
    tell = nil
    return nil
  }

  @objc private func left(_ note: Notification) {
    for id in controllers.values { tell?(id) }
  }

  @objc private func returned(_ note: Notification) {
    for (controller, id) in controllers {
      if let pad = controller.extendedGamepad { report(pad, id: id, initial: true) }
    }
  }

  @objc private func connected(_ note: Notification) {
    if let controller = note.object as? GCController { follow(controller) }
  }

  @objc private func disconnected(_ note: Notification) {
    guard let controller = note.object as? GCController, let id = controllers.removeValue(forKey: controller) else {
      return
    }
    controller.extendedGamepad?.valueChangedHandler = nil
    tell?(id)
  }

  private func follow(_ controller: GCController) {
    guard let pad = controller.extendedGamepad, controllers[controller] == nil else { return }

    let id = nextID
    nextID += 1
    controllers[controller] = id
    pad.valueChangedHandler = { [weak self] pad, _ in
      self?.report(pad, id: id, initial: false)
    }
    report(pad, id: id, initial: true)
  }

  private func report(_ pad: GCExtendedGamepad, id: Int, initial: Bool) {
    guard window.isKeyWindow else { return }

    let buttons: [String: Bool] = [
      "up": pad.dpad.up.isPressed, "down": pad.dpad.down.isPressed,
      "left": pad.dpad.left.isPressed, "right": pad.dpad.right.isPressed,
      "south": pad.buttonA.isPressed, "east": pad.buttonB.isPressed,
      "west": pad.buttonX.isPressed, "north": pad.buttonY.isPressed,
      "l1": pad.leftShoulder.isPressed, "r1": pad.rightShoulder.isPressed,
      "start": pad.buttonMenu.isPressed, "view": pad.buttonOptions?.isPressed == true,
    ]
    let pressed = buttons.compactMap { $0.value ? $0.key : nil }
    let stick = pad.leftThumbstick
    tell?([
      id, pressed, Double(stick.xAxis.value), -Double(stick.yAxis.value),
      Double(pad.leftTrigger.value), Double(pad.rightTrigger.value), initial,
    ] as [Any])
  }
}
