import Flutter
import UIKit

/// Fills the window with the app. That is see-through, so that the picture of a video can lie below it.
final class AppController: UIViewController {
  private let program: Program
  private let flutter: FlutterViewController
  private let picture = PictureView()
  private let videos: Videos
  /// They only listen to the app.
  private var helpers: [AnyObject] = []

  init(isComingBack: Bool) {
    program = Program(isComingBack: isComingBack)
    let messenger = program.messenger
    flutter = FlutterViewController(engine: program.engine, nibName: nil, bundle: nil)
    let controls = MediaControls(messenger)
    videos = Videos(messenger, picture: picture)
    videos.onPress = { controls.press($0) }
    let smallWindow = SmallWindow(messenger, picture: picture)
    videos.needsPicture = { [unowned smallWindow] in smallWindow.needsPicture }
    smallWindow.onEnd = { [unowned videos] in videos.letGo() }
    super.init(nibName: nil, bundle: nil)
    program.screenCare.page = self
    helpers = [
      controls, Sound(messenger), CastSearch(messenger), VoiceInput(messenger), smallWindow,
      CodeReader(messenger, textures: program.engine.textureRegistry) { [weak self] in self?.view.window?.windowScene },
      PictureChooser(messenger) { [weak self] in self },
    ]
    #if DEVELOPMENT
      helpers.append(Development(messenger))
    #endif
  }

  required init?(coder: NSCoder) { nil }

  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = UIColor(named: "Background")
    flutter.isViewOpaque = false
    flutter.view.backgroundColor = .clear
    addChild(flutter)
    for layer in [picture, flutter.view!] {
      layer.frame = view.bounds
      layer.autoresizingMask = [.flexibleWidth, .flexibleHeight]
      view.addSubview(layer)
    }
    flutter.didMove(toParent: self)
  }

  override func viewDidLayoutSubviews() {
    super.viewDidLayoutSubviews()
    program.surroundings.windowRegions = findWindowRegions()
  }

  private func findWindowRegions() -> Surroundings.WindowRegions {
    let buttons = findWindowButtons()
    #if compiler(>=6.4) && !IOS_27_0_SDK
      // UIKit tracks the read during layout, even when bending the phone leaves the view the same size.
      if #available(iOS 27.1, *), let fold = view.reservedRegions(kind: .division, options: .includeInactive).first {
        return .init(buttons: buttons, fold: fold.frame, isBent: fold.isActive)
      }
    #endif
    return .init(buttons: buttons)
  }

  /// The corner at the top that belongs to the buttons of the window, as on an iPad. The system only says how far things
  /// have to go aside for them, or down.
  private func findWindowButtons() -> CGRect? {
    guard #available(iOS 26, *) else { return nil }

    let edges = view.edgeInsets(for: .safeArea())
    let beside = view.edgeInsets(for: .safeArea(cornerAdaptation: .horizontal))
    let below = view.edgeInsets(for: .safeArea(cornerAdaptation: .vertical))
    if beside.left > edges.left {
      return CGRect(x: 0, y: 0, width: beside.left, height: below.top)
    }

    return beside.right > edges.right
      ? CGRect(x: view.bounds.width - beside.right, y: 0, width: beside.right, height: below.top) : nil
  }

  // What the app wants of the screen.
  override var prefersStatusBarHidden: Bool { !program.screenCare.hasBars }
  override var prefersHomeIndicatorAutoHidden: Bool { !program.screenCare.hasBars }
  override var supportedInterfaceOrientations: UIInterfaceOrientationMask { program.screenCare.sides ?? .all }
}
