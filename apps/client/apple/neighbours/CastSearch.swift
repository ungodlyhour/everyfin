#if os(macOS)
  import Cocoa
  import FlutterMacOS
#else
  import Flutter
  import UIKit
#endif

/// Looks for FCast receivers and Chromecasts exactly while Dart listens. The names are those of
/// `lib/platform/shared/system_cast_search.dart`.
final class CastSearch: NSObject, FlutterStreamHandler {
  private var searches: [ServiceSearch] = []

  init(_ messenger: FlutterBinaryMessenger) {
    super.init()
    FlutterEventChannel(name: "client/cast_search", binaryMessenger: messenger).setStreamHandler(self)
  }

  func onListen(withArguments arguments: Any?, eventSink tell: @escaping FlutterEventSink) -> FlutterError? {
    let options = arguments as! [String: Bool]
    let network = options["here"] == true ? onlyHere : 0
    var found: [String: [Offer]] = [:]
    let kinds = options["onlyFCast"] == true ? ["_fcast._tcp"] : ["_fcast._tcp", "_googlecast._tcp"]
    searches = kinds.map { kind in
      ServiceSearch(for: kind, in: network, isAppInUse: isAppInUse) {
        switch $0 {
        case .there(let offers):
          found[kind] = offers
          tell(kinds.flatMap { found[$0] ?? [] }.map {
            ["addresses": $0.addresses, "port": $0.port, "texts": $0.texts, "fcastName": $0.fcastName as Any]
          })
        case .refused:
          found.removeValue(forKey: kind)
          tell(FlutterError(code: "refused", message: "The owner has said no", details: nil))
        }
      }
    }
    return nil
  }

  func onCancel(withArguments _: Any?) -> FlutterError? {
    searches = []
    return nil
  }
}

private func isAppInUse() -> Bool {
  #if os(macOS)
    NSApp.isActive
  #else
    UIApplication.shared.applicationState == .active
  #endif
}
