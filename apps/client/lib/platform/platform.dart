import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' show DisplayFeature;

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../app_icon.dart';
import 'browser_page.dart';

abstract interface class WithLaunchers {
  Launchers? get launchers;
}

/// The old copy stays until the new one has opened its first page.
abstract interface class WithRestart {
  Future<void> opened();
}

/// Pictures from servers. Those that are kept stay on this device as long as there is room.
abstract interface class PictureStore {
  /// From here, or else from the server, wherever that is by now. One that is not the server's own [isOutside] and comes
  /// from its address as it is. Those that the server shows to nobody without a sign-in need its [authorization]. Throws
  /// [ServerUnreachable] when it cannot be reached, and a [NetworkImageLoadException] when there is no such picture.
  Future<Uint8List> load(
    Uri uri, {
    required String serverId,
    String? authorization,
    bool isOutside = false,
    bool isKept = true,
  });

  /// Forgets one picture. Returns whether it was here.
  Future<bool> drop(Uri uri, {required String serverId});

  /// Forgets all pictures of a server.
  Future<void> removeServer(String serverId);
}

/// What goes on while nobody can see the app.
enum WhileHidden {
  nothing,
  music,

  /// Music, and the sound of a video for whoever wants that.
  sound,
  everything,
}

/// What is known of the car on whose screen the app is. A car with Android built in says so itself. A phone that brings the app
/// there hears nothing from the car, and goes by whether it lies still.
enum CarState {
  /// The app is on the phone itself.
  away,

  /// The car that had the app is gone. The app is on the phone again, or has no page any more.
  gone,

  /// The car does not say, or a phone cannot tell because the car shows something else.
  unknown,
  parked,
  driving,

  /// The phone has moved, or did not lie still for long enough yet.
  moving,

  /// The phone lies still, but has moved before, or the car has shown something else meanwhile. Or the car has taken its screen
  /// away and the app is on the phone by that. It can be parked or wait at a light, so there is no picture until somebody asks
  /// for it, see [Car.ask].
  still;

  /// Whether the app is on the screen of a car.
  bool get isInCar => this != away && this != gone;
}

/// The car on whose screen the app is, or may be brought to.
abstract interface class Car {
  Observable<CarState> get state;

  /// Somebody wants to see the picture where nobody can tell whether the car is parked. That counts as their word that it is,
  /// for as long as nothing moves.
  void ask();
}

extension ScreenOfCar on ClientPlatform {
  /// Whether the app is on the screen of a car right now.
  bool get isInCar => car?.state.value.isInCar ?? false;
}

/// What Back does on the first page.
enum BackAtStart {
  /// Nothing. People close a window or put the app away, and the device has no way back of its own.
  nothing,

  /// Closes the app, after a question.
  asks,
  closes,

  /// Leads out of the app, which goes on as it is until someone comes back.
  hides,
}

/// The window filling the screen it is on, with nothing around it.
abstract interface class FullScreen {
  /// Also follows when the desktop does it by itself.
  Observable<bool> get isOn;

  Future<void> set({required bool isOn});
}

/// Which way up the app is.
enum ScreenTurn {
  /// As the device is held, and as its owner has set it.
  free,
  lying,
  upright,
}

/// The screen of a device that people hold in their hands.
abstract interface class ScreenCare {
  /// Whether the device does what [turn] asks for. Large screens and windows do not, and a phone that folds is only
  /// sometimes one.
  Observable<bool> get canTurn;

  /// Holds until it is asked for something else.
  Future<void> turn(ScreenTurn turn);

  /// What the system has along the edges, such as the time and the way out. While it is hidden, a pull from the edge
  /// brings it back for a moment.
  Future<void> showBars({required bool isOn});

  /// How bright it is, from 0 to 1 in steps that look alike.
  Future<double> getBrightness();

  /// While this app is in sight, and not in the small window: a screen has one light for all that is on it. Null gives it
  /// back to the system.
  Future<void> setBrightness(double? brightness);

  /// Null where only the person may change it.
  DeviceVolume? get volume;
}

/// How loud the whole device is, which its own keys change as well.
abstract interface class DeviceVolume {
  /// From 0 to 1.
  Future<double> get();

  /// A device has few steps, so it may end up a little beside this.
  Future<void> set(double volume);

  /// Whether the app hears those keys first, and can use them for something else.
  bool get lendsKeys;
}

/// The video in a small window in front of other apps.
abstract interface class SmallWindow {
  Observable<bool> get isOn;

  /// Whether the whole app is in it then, no larger than that window, so that only the picture and its subtitles have room.
  /// Otherwise it has nothing but the picture, and the page stays where it was, also in front of everybody.
  bool get takesApp;

  /// While something plays, with the size of its picture. From then on the app goes there by itself when someone leaves it
  /// for another one. Null takes that back.
  Future<void> offer(Size? picture);

  /// Goes there now. Returns false when the device does not let it.
  Future<bool> enter();

  /// Brings the picture back to its page, where that is in front.
  Future<void> leave();
}

/// What people say when the device asks them whether the app may use something of it, such as the camera.
enum AccessAnswer {
  yes,
  no,

  /// The device no longer asks them, and says no by itself. Its settings can change that.
  never,
}

/// What the camera sees, for a [Texture] with that ID.
class CameraPicture {
  const CameraPicture({required this.id, required this.size, required this.quarters});

  final int id;

  /// As it comes from the camera, which may lie on its side.
  final Size size;

  /// How often it has to be turned to the right by a quarter, to stand as people see it. That changes with the way in
  /// which they hold the device.
  final Observable<int> quarters;
}

class CameraFailure implements Exception {
  const CameraFailure(this.reason);

  final String reason;

  @override
  String toString() => 'No camera: $reason';
}

/// Finds QR codes with the camera. What that sees stays on the device, and nothing of it is kept.
abstract interface class CodeReader {
  /// Whether the app may use the camera by now. Asks nobody.
  Future<bool> isAllowed();

  /// Has the device ask, where it still does.
  Future<AccessAnswer> ask();

  /// Where people can allow it later.
  Future<void> openSettings();

  /// The camera is on from here until [close]. [onCode] gets what a code says, again and again while it is in sight.
  /// [onEnd] is called when the device takes the camera away. Throws a [CameraFailure].
  Future<CameraPicture> open({required void Function(String text) onCode, required void Function() onEnd});

  Future<void> close();
}

/// What becomes of what somebody says while it is turned into text.
enum VoiceWay {
  /// It does not leave this device.
  stays,

  /// It goes over the internet to whoever does it.
  sent,

  /// Another app of this device does it, and may send it on.
  handedOn,
}

/// Who turns what somebody says into text.
class Transcriber {
  const Transcriber(this.way, {this.name = ''});

  final VoiceWay way;

  /// Empty where it is this device itself.
  final String name;
}

class VoiceFailure implements Exception {
  const VoiceFailure(this.reason);

  final String reason;

  @override
  String toString() => 'Nothing was heard: $reason';
}

/// Has the device write down what somebody says. The microphone is on during [listen], and at no other time.
abstract interface class VoiceInput {
  /// Null when nobody here does it. Asks nobody for anything.
  Future<Transcriber?> find();

  /// Has the device ask whether the app may listen, where it still does.
  Future<AccessAnswer> ask();

  /// Where people can allow it later.
  Future<void> openSettings();

  /// Has the one that [find] named last listen, and nobody else, until somebody has said something, or nothing for a while.
  /// Then it returns all that this can have been, the most likely first, and nothing when nobody knows. [onText] gets what
  /// is understood so far. Throws a [VoiceFailure].
  Future<List<String>> listen({required void Function(String text) onText});

  /// That was all somebody has to say.
  Future<void> finish();

  /// Nobody wants to know any more.
  Future<void> stop();
}

/// What the touch surface of a remote is for.
enum SurfaceUse {
  /// A swipe is an arrow, and so is a press near the left or right edge.
  arrows,

  /// Whoever listens knows what a swipe means.
  thumb,

  /// And a press is OK, wherever that is.
  thumbAndOk,
}

enum ThumbPhase { down, move, up }

/// What a thumb on that surface does, and where. That it is lifted is not always told.
typedef ThumbNews = ({ThumbPhase phase, ThumbSpot spot});

/// The touch surface of a remote. Nobody has to look after it where a swipe is an arrow.
abstract interface class RemoteSurface {
  /// Nothing comes while a swipe is an arrow.
  Stream<ThumbNews> get thumb;

  set use(SurfaceUse use);
}

class PictureFailure implements Exception {
  const PictureFailure(this.reason);

  final String reason;

  @override
  String toString() => 'No picture: $reason';
}

/// One of the pictures that somebody has on the device. They choose it with what the device has for that, so the app sees
/// no other and needs nobody's permission.
abstract interface class PictureChooser {
  /// Whether they do that in another app, with this one out of sight.
  bool get hidesApp;

  /// The whole file, as it is there. Null when they left without one. Throws a [PictureFailure].
  Future<Uint8List?> choose();

  /// Makes a JPEG of a picture that is as wide as it is high. Each pixel has four bytes, for red, green, blue and one that
  /// counts for nothing. Throws a [PictureFailure].
  Future<Uint8List> pack(Uint8List pixels, {required int side});
}

/// Addresses of ours that another app opens in this one, such as the camera of the phone.
abstract interface class AppLinks {
  /// From now on [onOpen] gets each of them, and first the one that the app was opened with.
  Future<void> begin(void Function(String address) onOpen);
}

/// Whether the other one of our two apps is on this phone, and can let people in from there. By the names of `Sibling.kt`.
enum SiblingState {
  /// It is not there, or somebody else has signed it.
  none,

  /// It is of a version that cannot.
  old,
  ready,
}

/// The other one of our two apps on the same phone: that for the screen of a car beside the usual one, and the other way round.
/// Nobody else is ever taken for it. What they say to each other is a [SiblingWord].
abstract interface class Sibling {
  /// From now on [onWord] gets what it says, and first what it has opened this app with.
  Future<void> begin(void Function(String word) onWord);

  Future<SiblingState> find();

  /// Opens it with a [word]. Returns whether it is there to hear that.
  Future<bool> say(String word);

  /// Whether this is a usual app that had the screen of a car in it up to 0.5.0, and the app for that is not here.
  Future<bool> isMissed();
}

/// What the app does itself of what its menus offer.
enum MenuChoice { settings, undo, redo, cut, copy, paste, selectAll, search, zoomReset, zoomIn, zoomOut }

/// The menus that a Mac has at the top of the screen.
abstract interface class AppMenus {
  Stream<MenuChoice> get chosen;

  /// Everything else is grey until this is called again.
  void offer(Set<MenuChoice> choices);
}

/// A device whose windows have a bar that looks like a part of our page below it.
abstract interface class WithTitleBar {
  /// Someone clicked twice where nothing of ours is. The system does what its owner wants of that.
  void pressTitleBar();
}

/// Falling asleep and waking up, on a device that says so beforehand.
abstract interface class SleepWatch {
  /// The device waits a moment for [onSleep], and calls [onWake] once someone is there again. Returns what ends this.
  void Function() listen({required Future<void> Function() onSleep, required void Function() onWake});
}

extension ToggleFullScreen on FullScreen {
  void toggle() => unawaited(set(isOn: !isOn.value));
}

/// The player that the device has for the sound of all apps: on the lock screen, after a restart, behind the keys of
/// headphones. What plays gets there as [MediaControls]. This is for while nothing does, and the app may not even run.
abstract interface class SystemPlayer {
  /// From now on this app can be asked. [onGoOn] plays on where someone stopped, and returns false when there is nothing.
  /// [onRest] comes before the device ends the app, and completes once nothing gets lost by that.
  void answer({required Future<bool> Function() onGoOn, required Future<void> Function() onRest});

  /// What someone could go on with, which the device offers also while the app does not run. Null for nothing.
  Future<void> remember(PlayingTitle? title);

  /// Whether a video is on here. It may also wait for someone who looks, and then a key begins nothing else instead.
  Future<void> noteVideo({required bool isOn});
}

/// What somebody may ask for where the device draws a [MediaTree] itself. Everything throws a [MediaException] that says
/// why there is nothing.
abstract interface class MediaTreeAnswers {
  /// Null opens the top.
  Future<List<MediaEntry>> open(String? id);

  Future<List<MediaEntry>> search(String words);

  Future<void> play(String id);

  Future<void> playWish(MediaWish wish);

  /// Null when there is none to be had.
  Future<Uint8List?> loadPicture(Artwork picture);
}

/// Shows a [MediaTree] outside of the app, such as in a car. All it shows comes from [MediaTreeAnswers], and it may ask
/// for something while nobody has opened the app.
abstract interface class MediaTreeHost {
  /// From now on it can ask.
  void answer(MediaTreeAnswers answers);

  /// Something else is in the place with this [id] by now. Null for all of them.
  Future<void> renew(String? id);
}

/// Where titles can be kept that people take along.
class TitlePlace {
  const TitlePlace({
    required this.id,
    required this.path,
    required this.free,
    required this.total,
    this.isCard = false,
    this.name,
  });

  /// Empty for the device itself.
  final String id;
  final String path;

  /// How many bytes nobody uses yet, and how many there are.
  final int free;
  final int total;
  final bool isCard;

  /// As the device calls a card.
  final String? name;
}

/// What is on its way to this device, in words that the system can show.
class DownloadNews {
  const DownloadNews({
    required this.title,
    required this.kind,
    required this.isRunning,
    required this.mayCost,
    required this.pause,
    this.detail,
    this.share,
  });

  final String title;
  final String? detail;

  /// What all of these are called in the settings of the system.
  final String kind;

  /// The word on the button that has all of it wait.
  final String pause;

  /// How much of it is here, from 0 to 1. Null when nobody knows.
  final double? share;

  /// Otherwise it waits for something, such as another network.
  final bool isRunning;

  /// Whether some of it may come where every byte costs something.
  final bool mayCost;

  (String, String?, String, double?, bool, bool) get _facts => (title, detail, kind, share, isRunning, mayCost);

  @override
  bool operator ==(Object other) => other is DownloadNews && other._facts == _facts;

  @override
  int get hashCode => _facts.hashCode;
}

/// What servers make for this device while nobody watches, and what of that is on its way since. Or that somebody may have watched
/// an episode elsewhere, so that the next one is to come. Nobody sees any of it.
class NightNews {
  const NightNews({required this.next, required this.isLoading, required this.isRunning, required this.mayCost});

  /// When it is worth asking them next. Null while there is nothing to wait for.
  final DateTime? next;

  /// Whether some of it is made and not here yet.
  final bool isLoading;

  /// Whether that comes right now. Otherwise it waits for something, such as another network.
  final bool isRunning;

  /// Whether some of it may come where every byte costs something.
  final bool mayCost;

  (DateTime?, bool, bool, bool) get _facts => (next, isLoading, isRunning, mayCost);

  @override
  bool operator ==(Object other) => other is NightNews && other._facts == _facts;

  @override
  int get hashCode => _facts.hashCode;

  /// For the log.
  @override
  String toString() => [
    if (next case final DateTime next) 'to be asked at ${next.toLocal()}',
    if (isLoading) 'some on its way, ${isRunning ? 'running' : 'waiting'}',
  ].join(', ');
}

/// What has come to this device while nobody looked, in words that the system can show.
typedef ArrivalNews = ({String title, String detail, String kind, DateTime at});

/// Keeps titles on this device, and has them come also while nobody looks at the app. See [Downloads].
abstract interface class TitleKeeping {
  /// The device itself first, then what cards there are in it.
  Future<List<TitlePlace>> findPlaces();

  /// Somebody has put a card into the device, or taken one out.
  Stream<void> get placeChanges;

  /// Somebody has pressed "Pause" on what the system shows.
  Stream<void> get pauses;

  /// Whether somebody has pressed that itself, to see what is on this device. Whoever shows it to them sets this back.
  Observable<bool> get isAskedFor;

  /// [findChosen] is the ID of the place that someone wants titles in.
  DownloadFolder openFolder({required String Function() findChosen});

  Fetcher openFetcher(DownloadFolder folder, {required DateTime Function() now});

  /// To be told of everything that changes. For as long as there is something the app may go on without a page, and the
  /// device starts it again for the rest. Null once nothing is left to come. A device may give more time to what somebody
  /// pressed for ([asked]) than to what the app fetches by itself ([unasked]).
  Future<void> tell({required DownloadNews? asked, required DownloadNews? unasked});

  /// Asks people whether the system may show them how far it is, where that is a question. It goes on without as well.
  Future<void> askToShow();

  /// Whether some server [isWaiting] to hear what somebody did here without it. The device starts the app for that as soon
  /// as there is any network, and again later until nothing is left. To be said after each try.
  Future<void> tellWaiting({required bool isWaiting});

  /// The device has the app ask servers now, or tell them something.
  Stream<void> get wakes;

  /// Whether the device has power for what servers have made while nobody looks at the app, and time for the app to load it. It
  /// waits otherwise.
  Observable<bool> get mayLoadUnseen;

  /// To be told whenever that changes, and only once servers were asked. The device starts the app at about that time, where it has
  /// power and a network for it, and keeps it for what is on its way. It shows nothing of that. Null once nothing is left.
  Future<void> tellNight(NightNews? news);

  /// Has the device say once and without a sound, in the morning, what has come. Null when somebody has seen it by then.
  Future<void> tellArrived(ArrivalNews? news);
}

/// The keyboard that the system of a TV has for all its apps. It fills the screen for one line of text.
abstract interface class SystemKeyboard {
  /// With a word of help in [detail]. Returns null when somebody leaves it.
  Future<String?> type({
    required String title,
    String detail = '',
    String initial = '',
    bool isSecret = false,
    bool isAddress = false,
  });
}

/// What people can use the app with, besides a remote.
typedef AtHand = ({bool touch, bool pointer, bool keyboard});

/// Where a device shows the icon that somebody chose.
enum IconReach {
  /// Wherever it shows the app, for good.
  everywhere,

  /// Wherever it shows the app, while that is open.
  whileOpen,

  /// On the window. The desktop may go on showing what is installed, even while the app is open.
  onWindow,
}

/// The icon that the device shows for the app.
abstract interface class IconChoice {
  /// Null until the device has said which one it is.
  Observable<AppIcon?> get icon;

  IconReach get reach;

  /// Returns whether the device did it.
  Future<bool> choose(AppIcon icon);
}

typedef WindowRegions = ({Rect? buttons, DisplayFeature? fold, UprightBars? bars});

/// Where the system has bars stand upright beside the page, one button below the other, as beside the camera of a closed
/// iPhone Duo. That is on a side of the device, whichever way people read. [middle] is from that side to the middle of the
/// buttons. Between [top] and [bottom], both from the top of the window, nothing of the system is in their way.
typedef UprightBars = ({bool isLeft, double middle, double top, double bottom});

/// A device that goes from a small screen in the hand to a TV through a dock.
abstract interface class WithDock {
  bool get canDock;
}

/// Everything a platform does its own way. Shared code never asks which platform
/// it is on; it reads what is supplied here.
abstract interface class ClientPlatform {
  /// How this device is listed on the server.
  String get deviceName;

  /// Changes when the device is updated. What was found out by trying holds only until then.
  String get software;

  KeyValueStore get store;

  /// What this copy of the app and any others tell each other that have the same [store] open meanwhile. Null where there can
  /// be none.
  SharedNote? get sharedNote;

  DeviceClock get clock;

  /// Goes by [now], because the device may not know the time. [addressesOf] says where the
  /// server with an ID is.
  PictureStore openPictures(DateTime Function() now, {required KnownAddresses? Function(String serverId) addressesOf});

  /// Beside the pictures, for what the app gets again when it is gone.
  SpareFiles get spare;

  /// Decides when somebody has to say who they are.
  DeviceUse get use;

  /// Read each time it is hidden, because a computer can hide it behind other windows or close its own.
  WhileHidden get whileHidden;

  /// Whether the app has its window, on a device that is on. Null where it ends with that, never had one, or hears of it in
  /// another way.
  Observable<bool>? get hasWindow;

  /// Null where the app is out of sight before the device sleeps.
  SleepWatch? get sleep;

  /// Whether people look at it from an arm away, and not from across the room.
  bool get isNear;

  /// Whether its own remote points at the screen, so that there is a pointer from across the room too.
  bool get isPointedAt;

  /// Whether texts are typed with keys, or with a keyboard that the system shows. Otherwise the app has one of its own.
  bool get hasTextInput;

  /// Types whole lines in place of the one that the app has. Null where there is none.
  SystemKeyboard? get keyboard;

  /// Whether the app is shown the keys as well that someone chooses the right words with, as in Japanese. Elsewhere only
  /// those come that this had no use for.
  bool get hasKeysOfComposing;

  /// Whether the app plays louder and quieter by itself. Otherwise the device sees to that, and has keys for it.
  bool get hasVolume;

  /// Whether the screen is the app's to protect. Read each time, because that changes with a window.
  bool get needsScreensaver;

  /// What there is of it at the moment. That changes when a keyboard is connected or a mouse is switched off.
  Observable<AtHand> get atHand;

  /// Parts of the window that Flutter does not report, in points of the screen.
  Observable<WindowRegions?> get windowRegions;

  /// Null where the remote has only keys, or tells nobody what a thumb does there.
  RemoteSurface? get remoteSurface;

  /// Null where the app always fills the screen.
  FullScreen? get fullScreen;

  /// Null where the screen looks after itself, as on a TV and in the window of a computer.
  ScreenCare? get screenCare;

  /// Null where the device has none.
  SmallWindow? get smallWindow;

  /// Null where there is no camera, or nobody could point it at anything.
  CodeReader? get codeReader;

  /// Null where people have no pictures of their own, or the app cannot ask for one. Read each time, because a phone in a car
  /// has no room for it.
  PictureChooser? get pictureChooser;

  /// Null where the system lets no app listen, or has nobody who writes down what is said.
  VoiceInput? get voiceInput;

  AppLinks get links;

  /// Null where there is only ever one of our apps, as everywhere but on phones and tablets with Android.
  Sibling? get sibling;

  /// Null where the app is no page of a browser.
  BrowserPage? get page;

  /// Null where the system has none, or lets no app put anything there.
  StartPage? get startPage;

  /// Null where no car can have the app.
  Car? get car;

  /// Null where the app has none outside of its window.
  AppMenus? get menus;

  /// Null where the icon stays the one that the app was installed with.
  IconChoice? get iconChoice;

  /// How many bytes of memory pictures may take.
  int get pictureMemory;

  /// What this device can show and play right now. That changes when a receiver is switched on, or when the window goes to
  /// another screen, so whoever needs it asks each time.
  PlaybackCapabilities get capabilities;

  VideoPlayer get player;

  /// False from when a video finds nowhere to send its sound until there is something. Null where that cannot happen.
  Observable<bool>? get hasSoundOutput;

  /// Null where the player cannot be given lists of our own.
  PlaylistRelay? get relay;

  ServerDiscovery get discovery;

  /// Null where the system cannot look for receivers, as in a browser.
  CastSearch? get castSearch;

  /// Null where the app has none of Google's own code for casting, as everywhere but in some copies for Android.
  GoogleCast? get googleCast;

  /// Null where the app does not ask, because the device usually stays where it is.
  Network? get network;

  /// Null where this app cannot open another.
  OtherApps? get otherApps;

  /// Null where the device shows nothing of what plays outside of the app that plays it.
  MediaControls? get mediaControls;

  /// Null where the device starts no app only to have it play.
  SystemPlayer? get systemPlayer;

  /// Null where nothing draws lists of ours, as on a TV and a computer.
  MediaTreeHost? get mediaTree;

  /// Null where nobody takes titles along, as on a TV and a computer.
  TitleKeeping? get titles;

  /// The moving picture, filling the space it is given.
  Widget buildVideo(BuildContext context);

  /// Called with true when a video starts to move, and with false once it no longer does. Between the two, the device
  /// must neither darken the screen nor put something of its own over it. The same goes for music and for a slideshow
  /// where [screensaverHidesApp].
  Future<void> keepScreenOn({required bool isOn});

  /// Whether the screensaver of the device puts the app out of sight, and so ends what [whileHidden] does not let go on.
  bool get screensaverHidesApp;

  /// Whether the device ended the app while it was out of sight, and starts it once more for someone who comes back to
  /// it. Null where it does not say.
  bool? get isComingBack;

  BackAtStart get backAtStart;

  /// Whether the next Back leads out of the app. The app keeps this up to date for a system that does it by itself, which
  /// has to know before the press. Null where [exit] does it.
  Observable<bool>? get wayOut;

  Future<void> exit();

  /// What can be done here about a new version of the app. Null where somebody else sees to that, such as a shop.
  Future<VersionWay?> findVersionWay();
}
