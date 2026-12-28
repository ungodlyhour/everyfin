import UIKit

/// When iOS began the app and why, for a night with a real device. Only a build for development has the file, in which Dart
/// writes down what came of it, see `night_notes.dart`.
func noteForNight(_ what: String) {
  #if DEVELOPMENT
    guard let folder = try? Folders.find().data,
      let file = try? FileHandle(forWritingTo: folder.appendingPathComponent("night.txt"))
    else { return }

    let time = DateFormatter()
    time.dateFormat = "yyyy-MM-dd HH:mm:ss"
    _ = try? file.seekToEnd()
    try? file.write(contentsOf: Data("\(time.string(from: Date())) iOS: \(what), \(Device.hasPower ? "charging" : "on battery")\n".utf8))
    try? file.close()
  #endif
}
