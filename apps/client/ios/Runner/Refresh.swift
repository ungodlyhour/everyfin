import BackgroundTasks

/// Has the app do what it can for titles while nobody sees it: tell a server what somebody watched without it, and order more of
/// what is wanted. iOS has to let it, for half a minute each time. For a server that waits it decides by itself when that is:
/// rather when there is power and a network, and about when the app is usually opened. Never for an app that somebody has closed
/// by hand.
///
/// What servers make while nobody watches has a job of the other kind, which iOS does on power and while nobody uses the device, for
/// some minutes. The app only asks and orders then: iOS loads the files by itself.
final class Refresh {
  static let shared = Refresh()

  /// A little less than iOS gives.
  private static let patience = 25.0
  /// How long to leave servers alone at least that make something, as `nightAskPause` in Dart has it.
  private static let nightPause = 30.0 * 60

  /// iOS wants it in `Info.plist` as well. Whoever signs the app gives that another name, but not this.
  private let names = Bundle.main.object(forInfoDictionaryKey: "BGTaskSchedulerPermittedIdentifiers") as! [String]
  private var name: String { names[0] }
  private var nightName: String { names[1] }
  /// What iOS wants to hear in the end: whether all of it was done.
  private var endings: [(Bool) -> Void] = []
  /// Runs for this alone where iOS had ended the app before.
  private var program: Program?
  private var limit: DispatchWorkItem?
  /// Whether a server still waits, and whether something is on its way. Null until the program has said so.
  private var isWaiting: Bool?
  private var isBusy: Bool?

  /// iOS wants to hear of it before the app has started.
  func begin() {
    BGTaskScheduler.shared.register(forTaskWithIdentifier: name, using: .main) { [self] task in
      noteForNight("half a minute to tell servers")
      task.expirationHandler = { [self] in end() }
      // For what is still left after this one.
      ask()
      wake(task.setTaskCompleted)
    }
    BGTaskScheduler.shared.register(forTaskWithIdentifier: nightName, using: .main) { [self] task in
      noteForNight("some minutes to ask what servers have made")
      task.expirationHandler = { [self] in
        noteForNight("the minutes are over")
        end()
      }
      // In case that all of this ends before the program has said when to ask next.
      note(night: 0)
      wake(within: nil, task.setTaskCompleted)
    }
  }

  func wake(_ ending: @escaping (Bool) -> Void) { wake(within: Self.patience, ending) }

  /// Without a time [within] which all has to be done, iOS says when it is over.
  private func wake(within patience: Double?, _ ending: @escaping (Bool) -> Void) {
    endings.append(ending)
    isWaiting = nil
    limit?.cancel()
    if let patience {
      let limit = DispatchWorkItem { [self] in end() }
      self.limit = limit
      DispatchQueue.main.asyncAfter(deadline: .now() + patience, execute: limit)
    }
    if Program.current == nil {
      isBusy = nil
      program = Program(entry: "workUnseen")
    } else {
      Titles.shared.wake()
    }
  }

  /// The program says so after each try.
  func note(isWaiting: Bool) {
    isWaiting ? ask() : BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: name)
    self.isWaiting = isWaiting
    endWhenDone()
  }

  /// When it is worth asking servers [next] what they have made, in milliseconds since 1970. Nil when they make nothing.
  func note(night next: Double?) {
    guard let next else {
      BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: nightName)
      return
    }

    let wish = BGProcessingTaskRequest(identifier: nightName)
    wish.requiresExternalPower = true
    wish.requiresNetworkConnectivity = true
    wish.earliestBeginDate = max(Date(timeIntervalSince1970: next / 1000), Date() + Self.nightPause)
    try? BGTaskScheduler.shared.submit(wish)
  }

  func note(isBusy: Bool) {
    self.isBusy = isBusy
    endWhenDone()
  }

  private func endWhenDone() {
    if isWaiting != nil, isBusy == false {
      // The program is still in the middle of saying it.
      DispatchQueue.main.async { [self] in end() }
    }
  }

  /// Also when somebody opens the app: then all of it begins anew, with a window.
  func end() {
    limit?.cancel()
    program?.end()
    program = nil
    endings.forEach { $0(isWaiting == false) }
    endings = []
  }

  private func ask() { try? BGTaskScheduler.shared.submit(BGAppRefreshTaskRequest(identifier: name)) }
}
