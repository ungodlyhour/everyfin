import Flutter
import GameController

/// Tells `lib/platform/shared/surroundings.dart` what is around the app right now, and again whenever that changes.
final class Surroundings {
  private let channel: FlutterMethodChannel
  private var observers: [NSObjectProtocol] = []
  private var isAsked = false

  /// Measured from the side they are at, and from the top.
  struct UprightBars: Equatable {
    /// Where the system's own bars have their buttons, which no interface tells.
    static let middle = 48.0
    static let margin = 24.0

    var isLeft: Bool
    var middle: Double
    var top: Double
    var bottom: Double
  }

  struct WindowRegions: Equatable {
    var buttons: CGRect?
    var fold: CGRect?
    var isBent = false
    var bars: UprightBars?
  }

  var windowRegions = WindowRegions() {
    didSet { if windowRegions != oldValue { tell() } }
  }

  init(_ messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "client/surroundings", binaryMessenger: messenger)
    channel.setMethodCallHandler { [unowned self] _, result in
      isAsked = true
      result(describe())
    }
    for name in [
      NSNotification.Name.GCKeyboardDidConnect, .GCKeyboardDidDisconnect, .GCMouseDidConnect, .GCMouseDidDisconnect,
    ] {
      observers.append(
        NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [unowned self] _ in tell() })
    }
  }

  deinit {
    for observer in observers {
      NotificationCenter.default.removeObserver(observer)
    }
  }

  private func tell() {
    if isAsked {
      channel.invokeMethod("changed", arguments: describe())
    }
  }

  private func describe() -> [String: Any] {
    var description: [String: Any] = [
      "hasPointer": !GCMouse.mice().isEmpty, "hasKeyboard": GCKeyboard.coalesced != nil,
      "windowButtons": windowRegions.buttons.map { [$0.minX, $0.minY, $0.width, $0.height] } ?? NSNull(),
    ]
    if let fold = windowRegions.fold {
      description["fold"] = [fold.minX, fold.minY, fold.width, fold.height, windowRegions.isBent] as [Any]
    }
    if let bars = windowRegions.bars {
      description["bars"] = [bars.isLeft, bars.middle, bars.top, bars.bottom] as [Any]
    }
    return description
  }
}
