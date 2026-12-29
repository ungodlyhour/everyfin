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
    var regions = Surroundings.WindowRegions(buttons: findWindowButtons())
    #if compiler(>=6.4) && !IOS_27_0_SDK
      // UIKit tracks what is read during layout, even when bending the phone leaves the view the same size.
      if #available(iOS 27.1, *) {
        let fold = view.reservedRegions(kind: .division, options: .includeInactive).first
        regions.fold = fold?.frame
        regions.isBent = fold?.isActive ?? false
        regions.bars = findUprightBars()
      }
    #endif
    return regions
  }

  #if compiler(>=6.4) && !IOS_27_0_SDK
    /// The strip at the side with the camera, where an iPhone Duo has its bars upright. The time and the signal are in
    /// there too, and how much they take changes with what else is on.
    @available(iOS 27.1, *)
    private func findUprightBars() -> Surroundings.UprightBars? {
      let edge = traitCollection.verticalBarEdge
      guard edge != .unspecified else { return nil }

      let isLeft = (edge == .leading) == (view.effectiveUserInterfaceLayoutDirection == .leftToRight)
      let width = isLeft ? view.safeAreaInsets.left : view.safeAreaInsets.right
      guard width > 0 else { return nil }

      let strip = CGRect(x: isLeft ? 0 : view.bounds.width - width, y: 0, width: width, height: view.bounds.height)
      var top = strip.minY + Surroundings.UprightBars.margin
      var bottom = strip.maxY - Surroundings.UprightBars.margin
      for taken in view.reservedRegions(kind: .occlusion).map(\.frame) where taken.intersects(strip) {
        if taken.midY < strip.midY {
          top = max(top, taken.maxY)
        } else {
          bottom = min(bottom, taken.minY)
        }
      }
      return .init(isLeft: isLeft, middle: Surroundings.UprightBars.middle, top: top, bottom: bottom)
    }
  #endif

  /// The corner at the top that belongs to the buttons of the window, as on an iPad. The system only says how far things
  /// have to go aside for them, or down. It asks for a little even where there is nothing but a round corner.
  private func findWindowButtons() -> CGRect? {
    guard #available(iOS 26, *) else { return nil }

    let edges = view.edgeInsets(for: .safeArea())
    let beside = view.edgeInsets(for: .safeArea(cornerAdaptation: .horizontal))
    let below = view.edgeInsets(for: .safeArea(cornerAdaptation: .vertical))
    let least: CGFloat = 40
    if beside.left > edges.left + least {
      return CGRect(x: 0, y: 0, width: beside.left, height: below.top)
    }

    return beside.right > edges.right + least
      ? CGRect(x: view.bounds.width - beside.right, y: 0, width: beside.right, height: below.top) : nil
  }

  // What the app wants of the screen.
  override var prefersStatusBarHidden: Bool { !program.screenCare.hasBars }
  override var prefersHomeIndicatorAutoHidden: Bool { !program.screenCare.hasBars }
  override var supportedInterfaceOrientations: UIInterfaceOrientationMask { program.screenCare.sides ?? .all }
}
