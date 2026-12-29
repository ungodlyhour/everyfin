# Trying it in a car

Everyfin plays music and audiobooks through Android Auto, and the sound of films, series and channels: the phone does the work, and the car shows it. This is for a car or a radio with Android Auto, by cable or without, and a phone or tablet with Android 9 or later that has Everyfin on it. It has played in one real car so far, and otherwise in a program that behaves like a car. The steps with Android Auto itself are what Google describes, and the menus can have slightly different names on yours.

## Letting Android Auto show it

Android Auto shows an app only when it came from Google's store. Everyfin does not, so it has to be told once:

1. On the phone, open Settings and search for "Android Auto". That opens the settings of Android Auto.
2. Scroll down to "Version" and tap it. Then tap "Version and permission info" ten times, until it asks whether to allow the development settings. Agree.
3. Open the menu at the top right, then "Developer settings". Turn on "Unknown sources".
4. Unplug the phone from the car and plug it in again. Everyfin is among the apps in the car. If it is not, look for it under "Customize launcher" in the settings of Android Auto.

If Everyfin is gone from the car one day, look at step 3 again: an update of Android Auto may have turned it off.

Open Everyfin on the phone and sign in before you drive. After that the phone can stay in your pocket, locked. The car plays the music of whoever used Everyfin on the phone last, and does not ask for a PIN. What that person may see at home, they find in the car as well, under Films & TV.

A phone that is connected by Bluetooth alone has the title in the car and its buttons work, but there are no lists to choose from.

## Saying it

Press the button for the voice on the wheel and say what you want, with the name of the app at the end: "Play Harbour on Everyfin". It finds songs, albums, artists, playlists, books, films, series and channels by their names. "Play Everyfin" goes on with what was on last.

## Without a car

Google has a program for a computer that behaves like the screen of a car, the [Desktop Head Unit](https://developer.android.com/training/cars/testing/dhu). It comes with Android Studio (SDK Manager, SDK Tools, "Android Auto Desktop Head Unit Emulator"), and Google wants you to accept its licence for that. It needs a real phone, because Android Auto does not run in an emulator:

1. Do the steps above. In the menu of the settings of Android Auto, choose "Start head unit server".
2. Connect the phone by cable, with USB debugging turned on, and run `adb forward tcp:5277 tcp:5277`.
3. Start `desktop-head-unit` from the folder `extras/google/auto` of the SDK. `day` and `night` in its console switch between light and dark, and `mic play harbour.wav` says something to it.

What to look at then is in [requirements.md](requirements.md) under "In the car".

## A car with Android built in

Such a car (Google calls it Android Automotive, or "Google built-in") needs no phone: it runs the app itself. Everyfin is made for that: while the car is parked it shows everything, films in their picture as well, and only the sound of them goes on while it drives. But these cars take apps from Google's store only, and Everyfin is not there. So there is no way to get it into one today, and it has only been tried with Google's emulator of such a car.

What a phone brings into a car with Android Auto stays lists and sound, also while it is parked, unless you go the way below.

To try it, make a device of the kind "Automotive" in the Device Manager of Android Studio (Android 14 or newer; Google wants you to accept the licence of its image) and install the file with `adb install`. In the menu of the emulator under "Car data", a speed above zero with the gear D has the car drive, and the gear P parks it.

## Films on the screen of a parked car, from a phone

**Google does not support this.** Android Auto shows games of a phone on the screen of a parked car, and there is an app of ours that says it is one: "Everyfin video". An update of Android Auto may end it on any day. The way that Google plans for films is for a few makers of cars and of apps so far, and needs Android 17.

**It has worked in one real car so far**, a Leapmotor B10 in December 2026, with live TV and after the phone had been restarted. A film, any other car, and what the car does with it when you drive off have not been tried in a real one. Films and channels play on the second screen of an emulator, which has no Android Auto. The picture does not depend on what the car does: see below when there is one.

"Everyfin video" stands beside Everyfin on the phone and has the same pages. Everyfin stays as it is, with its lists and its sound in the car. Links open in Everyfin alone. What you watch in one of them, the other knows from your server.

It takes a phone with Android 15 or newer, and no computer. The app is in every release after 0.5.0:

1. On the phone, open [`https://github.com/ungodlyhour/everyfin/releases/latest/download/everyfin-car.apk`](https://github.com/ungodlyhour/everyfin/releases/latest/download/everyfin-car.apk). It leads to the newest version.
2. Open the file and press "Install". The first time, Android wants you to allow your browser to install apps, [as with the usual file](../README.md#trying-it-on-an-android-phone-or-tablet).
3. Open "Everyfin video" on the phone and press "Sign in with Everyfin on this phone". Everyfin opens and asks who. The first person ticked is the one who watches. Each app has a sign-in of its own. That takes an Everyfin after 0.5.0. Without one, sign in as you do anywhere else.

   If only some people get in, "Everyfin video" says so and keeps them signed in. If the first person could not sign in, it asks "Who's watching?", even if only one other person got in.

   If your server has Quick Connect turned off, type your password in "Everyfin video". Either way, it keeps the addresses from Everyfin, including one that only works away from home. It leaves out any address where a different server answers.

4. Restart the phone, once. In the car where it worked, the app was only there after that.
5. Allow "Unknown sources" in Android Auto, as described [above](#letting-android-auto-show-it), and plug the phone in.
6. While the car is parked, look for "Everyfin video" among the apps on its screen. If it is not there, look under "Customize launcher" in the settings of Android Auto.

If it is not there either, it may be the car: one that tells Android Auto that its screen cannot be touched gets no such apps. [AABrowser](https://github.com/kododake/AABrowser), a browser for cars, asks for its place in the same way. Where that one shows up, the reason is Everyfin's.

Put the phone where it lies still: in the tray, not in your hand or your pocket. The picture comes eight seconds after nothing has moved any more. Until then, and whenever the phone moves, there is only the sound. That is how Everyfin makes sure that nobody sees a film while the car drives, because Android Auto does not tell it whether it does. After the phone has moved, or after a look at something else on the car's screen, touch the sign for "Watch" to have the picture back, and do that only when the car is parked.

When a new version is there, "Everyfin video" says so on the phone, never on the car's screen, and fetches it by itself. Nobody has tried yet whether the phone needs a restart after that as well.

### If you have the file for the car from 0.5.0 or before

That one was Everyfin itself with the car's screen in it. With its next update it becomes the usual Everyfin, everybody stays signed in, and it says once that the car has an app of its own now. It waits until the home page is in view and nothing is playing, even if you close the app or update it again in the meantime. Do the steps above for the new app.

### Making the file yourself

`CAR_SCREEN=yes tool/build_android.sh` makes `apps/client/build/android/everyfin-car.apk`, and `adb install -r everyfin-car.apk` installs it. It takes `ANDROID_KEYS` as every other version does. Everyfin only signs in an app with the same key as its own, so make both files yourself, or neither, or sign in by hand. A file with a key of your own does not go over the one from GitHub either.

Without a car, any second display of an emulator with Android 15 or newer will do. `adb shell settings put global overlay_display_devices 800x480/160` adds one, `adb shell am start --display 2 -n org.everyfin.car/org.everyfin.CarDoor` puts the app there, and `adb emu sensor set acceleration 1:0:9.81` moves the phone. The number of the display is in `adb shell dumpsys display`. Android Auto is not there to say that this is a car, so without a stand-in for that (a provider called `androidx.car.app.connection` that answers 2) it counts as a monitor.
