<img src="docs/icon.svg" alt="" width="96">

# Everyfin

A native client for Jellyfin: one app for TVs, phones, tablets, computers and browsers, and the same on all of them.

[![A film goes on from the TV to the phone, the tablet and the computer](docs/film.webp)](https://everyfin.org/film/)

[Watch the whole film](https://everyfin.org/film/), 45 seconds with sound, or [try the app in your browser](https://everyfin.org/#try).

It runs on [Android TV and Fire TV](#trying-it-on-a-fire-tv-or-android-tv), [Apple TV](#trying-it-on-an-apple-tv), [iPhone and iPad](#trying-it-on-an-iphone-or-ipad), [Android](#trying-it-on-an-android-phone-or-tablet), [Android Auto](#trying-it-in-a-car), [Windows](#trying-it-on-windows), [Mac](#trying-it-on-a-mac), [Linux](#trying-it-on-linux), in [browsers](#in-a-browser), on [Samsung TVs](#trying-it-on-a-samsung-tv) and [LG TVs](#trying-it-on-an-lg-tv).

On a computer you can also use a [game controller](docs/design.md#a-game-controller). The lower button is OK and the one on the right goes back.

It plays films, series, live TV, recordings, music, photos and books, for everyone in the house. What it does and does not do yet, next to the official app, is in [docs/parity.md](docs/parity.md).

**Everyfin's code is mostly written by AI.** A person sets the direction, makes the design decisions, and tests it on real TVs, phones and computers. Every version has to pass thousands of automated tests before it goes out. Changes by others are welcome, however they are written.

## Trying it on a Fire TV or Android TV

It is one file, [`everyfin.apk`](https://github.com/ungodlyhour/everyfin/releases/latest/download/everyfin.apk), for TVs, sticks and boxes with Android TV, Google TV or Fire TV, from Android 7.1 on, with an ARM processor, which nearly all of them have. So far it has run on one TV, with Android 11, and in emulators. Nobody has tried it on a Fire TV yet, so those steps are only what others describe. The menus can have slightly different names on yours.

On a Fire TV, first see whether it can have the app: open Settings, then "My Fire TV" (on a TV with Fire TV built in, "Device & Software"), then "About". "Software Version" has to say "Fire OS" and 6 or more. If it says "OS" without "Fire", the device takes apps from Amazon's shop alone.

1. Install the app "Downloader" from the app store of the TV.
2. Allow Downloader to install apps.
   - **Fire TV:** in "About", press OK on the name of the device seven times. Go back once and open "Developer Options", then "Install unknown apps", and turn on Downloader.
   - **Android TV and Google TV:** wait until the TV says that Downloader may not do that. Choose "Settings" there, and turn it on. If the TV has no such button, open Settings, "Apps", "Security & Restrictions", "Unknown sources". On older ones "Security & Restrictions" is in "Device Preferences".
3. Open Downloader and type `everyfin.org/apk`. It fetches the newest version. The TV asks whether to install it, and may have "Cancel" selected, so go to "Install".
4. Downloader then offers to delete the file. Do that: the app stays.

You need Downloader only once. The app says when a new version is there. Press Install, and it fetches and installs that itself, over the old one. Many TVs ask once more, as they did with Downloader. Everybody stays signed in. The first time, it opens the page where you allow Everyfin what you allowed Downloader before. Turn it on there and go back.

If that does not work, open the address from step 3 in Downloader again: it always leads to the newest version.

If films do not play from a server with `https`, although the menus work: Android before 10, which is Fire OS 6 and 7, needs a server that allows TLS 1.2 and not only 1.3.

## Trying it on an Apple TV

It is for tvOS 15 or later. So far it has run on one Apple TV.

1. Install [TestFlight](https://apps.apple.com/app/testflight/id899247664) on the Apple TV and on an iPhone or iPad with the same Apple account.
2. Open [this link](https://testflight.apple.com/join/ptcnEthJ) on the iPhone or iPad, and press Accept.
3. Everyfin is in TestFlight on the Apple TV then. Install it there.

### Without TestFlight

Somebody has to sign the app before it can go onto the device. [atvloadly](https://github.com/bitxeno/atvloadly) does that on a computer that stays on in the same network, with a free Apple ID made just for this, and signs it again before the 7 days are over.

1. Set up atvloadly, as its page explains.
2. On the Apple TV, open Settings, Remotes and Devices, Remote App and Devices, and leave that page open. Choose the Apple TV in atvloadly and enter the code that the TV shows.
3. Download [`everyfin-tvos.ipa`](https://github.com/ungodlyhour/everyfin/releases/latest/download/everyfin-tvos.ipa) on that computer, choose it in atvloadly, sign in with the Apple ID and press Install.

## Trying it on an iPhone or iPad

It is for iOS 15 and iPadOS 15 or later. So far it has run on one iPad and on simulated devices, and nobody has tried it on a real iPhone yet.

1. Install [TestFlight](https://apps.apple.com/app/testflight/id899247664), Apple's own app for test versions.
2. Open [this link](https://testflight.apple.com/join/ptcnEthJ) on the iPhone or iPad, and press Accept, then Install.
3. Open Everyfin. It asks whether it may find devices on your local network. Allow it, or it cannot reach a server in your home.

New versions come by themselves through TestFlight. They can be there a few days later than on this page, because Apple looks at them first.

### Without TestFlight

Nobody has put it on a device in this way yet: these steps are what the makers of AltStore and SideStore describe. Apple lets an app from outside its store onto a device only after someone has signed it. [AltStore Classic](https://altstore.io) and [SideStore](https://sidestore.io) do that for free, with an Apple ID. Make one just for this: now and then Apple has locked those that such programs use.

1. Set up AltStore or SideStore, as their pages explain. Both need a computer the first time.
2. Download [`everyfin.ipa`](https://github.com/ungodlyhour/everyfin/releases/latest/download/everyfin.ipa) on the iPhone or iPad and open it with that app.
3. Open Everyfin. It asks whether it may find devices on your local network. Allow it, or it cannot reach a server in your home.

The signature lasts 7 days. AltStore signs again by itself while the computer is on and in the same network, and SideStore does it on the device. If the 7 days are over, Everyfin no longer opens until it is signed again. Nothing it keeps is lost. Beside the version, the settings say when a new one is out. With a free Apple ID there can be 3 such apps on a device, and AltStore or SideStore is one of them.

## Trying it on an Android phone or tablet

It is for Android 7.1 and later on an ARM processor, which nearly every phone and tablet has, and the same file as for a TV. So far it has mostly run in emulators, and hardly on real phones and tablets. The menus can have slightly different names on yours.

1. On the phone, download [`everyfin.apk`](https://github.com/ungodlyhour/everyfin/releases/latest/download/everyfin.apk). The browser may say that such a file can do harm, and asks whether you want it all the same.
2. Open the file. The first time, Android does not let your browser install apps. Press "Settings" there and allow it. If Android does not then ask by itself whether to install Everyfin, go back. On Android 7.1 that is "Unknown sources", in the settings under "Security", and you open the file once more afterwards.
3. Press "Install". If Google Play Protect says that it does not know the app, look for "Install anyway", which can be behind "More details".

The app says when a new version is there. Press Install, and it fetches and installs that itself, over the old one. The first time, it opens the page where you allow Everyfin what you allowed the browser before. Everybody stays signed in.

## Trying it in a car

On a phone with Android, music, audiobooks and the sound of films, series and channels also play through Android Auto. That has to be told once that it may show an app from outside of Google's store: [docs/car.md](docs/car.md).

Films and channels on the screen of a parked car are for people who like to try things. They have an app of their own beside Everyfin, called Everyfin video: [`everyfin-car.apk`](https://github.com/ungodlyhour/everyfin/releases/latest/download/everyfin-car.apk), in every release after 0.5.0. You install it by hand, sign in with one press, and restart the phone once. Google does not support this, and it has worked in one real car so far, with live TV. [How that goes](docs/car.md#films-on-the-screen-of-a-parked-car-from-a-phone).

## Trying it on Windows

It is for Windows 11, and Windows 10 from version 1809 on, on a PC with a 64-bit processor from Intel or AMD. So far it has only played in virtual PCs, with Windows 10 and with 11. Nobody has tried yet how it does with a real graphics chip, or on a screen with HDR.

1. Download [`everyfin-windows-x64-setup.exe`](https://github.com/ungodlyhour/everyfin/releases/latest/download/everyfin-windows-x64-setup.exe). The browser may say that hardly anybody downloads this file, and wants to be told to keep it. In Edge, point at the file, press the three dots and "Keep", then the arrow beside "Delete" and "Keep anyway".
2. Open it. Windows says "Windows protected your PC", because nobody paid for a certificate that it knows. Press "More info", then "Run anyway".
3. Press Install. It is only for you, so nobody asks for the password of an administrator, and nothing else is installed. Everyfin is in the start menu after that.

If you made the certificate of your server yourself, add the authority behind it to Windows first. If Everyfin was open then, close it and open it again: it reads those of Windows only when it starts.

When the app offers a new version, press Install. It fetches the new version, closes and opens again by itself. Everybody stays signed in. If your copy still opens the download page, install the new version over the old one as above. To remove the app, go to Settings, Apps. It asks whether your settings and sign-ins should go too.

**With [Scoop](https://scoop.sh)** there is no warning, and `scoop update everyfin` brings new versions:

```sh
scoop bucket add ungodlyhour https://github.com/ungodlyhour/scoop-bucket
scoop install everyfin
```

If you would rather install nothing, take [`everyfin-windows-x64.zip`](https://github.com/ungodlyhour/everyfin/releases/latest/download/everyfin-windows-x64.zip), extract all of it to wherever you like, and open `everyfin.exe` in there. The same warning comes once. For new versions this copy opens the download page.

On some PCs that came with Windows 11, Smart App Control is switched on. It blocks every program it does not know, and has no button to allow one. The app cannot run there until it is in the Microsoft Store. If you switch to the Store copy, close the other copy first and sign in once more. The Store copy keeps its own settings and sign-ins.

## Trying it on a Mac

It is for Macs with Apple silicon (M1 and later) and macOS 12 or later. So far it has run on one Mac, with macOS 26. Nobody has tried it on an older one yet.

1. Download [`everyfin.dmg`](https://github.com/ungodlyhour/everyfin/releases/latest/download/everyfin.dmg), open it, and drag Everyfin onto the folder beside it.
2. Open Everyfin from your Applications. macOS asks whether you are sure, because it comes from the Internet. Press Open.

   Up to version 0.2.0 it says instead that it could not check the app, because nobody had paid Apple for that. Press Done, not Move to Bin. Then open System Settings, Privacy & Security, and scroll down to Security. Beside the line about Everyfin, press Open Anyway, and confirm it with your password or your finger. The button is only there for an hour. On macOS 14 and earlier there is a shorter way: hold Ctrl, click the app, and choose Open, twice if need be.
3. From macOS 15 on, it also asks whether Everyfin may find devices on your local network. Allow it, or it cannot reach a server in your home.

When a new version is there, press Install. Everyfin shows how far the download has come, closes and opens again in its place. Everybody stays signed in. If something is playing or downloading, press Install again when it has finished.

If you see "Open the download page", download the image and drag Everyfin over the old one. That happens with older versions, on the image itself and where Everyfin cannot replace the app. After version 0.2.0 macOS asks once more about your local network, and then no more.

If the new one fails to open, press Shift+Cmd+. in the folder with the app to show hidden files. The earlier copy is in a folder beginning with `.everyfin-update-`. Move it back in place of the new one.

**With [Homebrew](https://brew.sh)** it is one line, and `brew upgrade --cask everyfin` brings new versions:

```sh
brew install --cask ungodlyhour/tap/everyfin
```

## Trying it on Linux

For 64-bit Intel and AMD PCs with Ubuntu 22.04, Debian 12, Fedora 36, Arch or newer.

**From our own repository** Everyfin installs like any other package, and new versions come with those of your system.

Debian and Ubuntu:

```sh
sudo curl -fsSL https://everyfin.org/linux/everyfin.sources -o /etc/apt/sources.list.d/everyfin.sources
sudo apt update && sudo apt install everyfin
```

Fedora:

```sh
sudo curl -fsSL https://everyfin.org/linux/everyfin.repo -o /etc/yum.repos.d/everyfin.repo
sudo dnf install everyfin
```

openSUSE:

```sh
sudo curl -fsSL https://everyfin.org/linux/everyfin.repo -o /etc/zypp/repos.d/everyfin.repo
sudo zypper install everyfin
```

dnf and zypper ask whether to trust our key. Its fingerprint is `F910 C5CF 797C F5CB 469C F1D5 1CE4 0AD9 9E4C C3A8`.

Arch and what is built on it, such as CachyOS, EndeavourOS and Manjaro. The first two lines tell pacman to trust that key, and the third adds the repository, so run that one only once:

```sh
curl -fsSL https://everyfin.org/linux/everyfin.asc | sudo pacman-key --add -
sudo pacman-key --lsign-key F910C5CF797CF5CB469CF1D51CE40AD99E4CC3A8
printf '\n[everyfin]\nServer = https://everyfin.org/linux/arch\n' | sudo tee -a /etc/pacman.conf
sudo pacman -Syu everyfin
```

**As one file**, for every other system and for the Steam Deck:

1. Download [`everyfin-x86_64.AppImage`](https://github.com/ungodlyhour/everyfin/releases/latest/download/everyfin-x86_64.AppImage).
2. Right-click it, open Properties and tick "Is executable" or "Executable as Program".
3. Open it and sign in. Say yes to put it in your menu. You can also do this later in Settings, On this computer.

**Steam Deck** · Do this in Desktop Mode and say yes to Steam. Back in Game Mode, look under Non-Steam in your library.

The menu opens a copy in `~/Applications/Everyfin.AppImage`. Once that works you can delete the download, unless an older Steam shortcut still uses it. After version 0.7.0 you press Install when a new one is there, and Everyfin opens again in its place, even in Game Mode. If it runs unpacked, cannot replace the file or another program looks after the menu entry, it offers the download page instead.

If the new one fails to open, show hidden files in the same folder. The earlier one is in a folder beginning with `.everyfin-update-`. Move it back to the old name. To remove Everyfin, take it out of the menu in Settings and out of your Steam library, then delete the copy. Settings and sign-ins are in `~/.local/share/org.everyfin`, saved pictures in `~/.cache/org.everyfin`.

If nothing opens, run the file in a terminal to see what is missing. For "Cannot mount AppImage", install `fuse3` or run the file once with `--appimage-extract` in a folder of your own. Open `squashfs-root/AppRun` there. Delete `squashfs-root` to remove that copy.

## In a browser

Everybody who has an account on your server can watch in a browser, with nothing to install: on any computer, in Chrome, Edge, Firefox or Safari. Whoever runs the server puts Everyfin there once, as a plugin for Jellyfin 10.11 or newer, and it is at the address of the server with `/everyfin` at its end. If they want, it is what everybody gets who opens that address in a browser.

How to install it, and what a browser cannot do, is in [plugin/README.md](plugin/README.md).

## Trying it on a Samsung TV

This is a test version. It has run on one TV so far, The Frame of 2021, and is made for every Samsung TV from 2021 on (Tizen 6.0). It is in English, and not in Samsung's app store.

1. Download [`everyfin.tpk`](https://github.com/ungodlyhour/everyfin/releases/latest/download/everyfin.tpk).
2. Put the TV in Developer Mode: [how that goes](https://github.com/Apps2Samsung/Apps2Samsung/wiki/FAQ#-how-to-enable-developer-mode-on-your-tv).
3. Open [Apps2Samsung](https://github.com/Apps2Samsung/Apps2Samsung) on a computer or phone in the same network, pick the TV, pick the file and press Install.

Install the next version the same way, over the old one, and everybody stays signed in. Beside the version, the settings say when a new one is out.

**On a TV of 2021 or 2022**, Apps2Samsung may say that the Tizen certificate has ended. Choose "Try anyway": The Frame still takes it. A Samsung certificate would be another signature, and with that the TV wants Everyfin removed first.

**TVs from 2023 on** want to know who installs an app. Nobody has tried Everyfin on one of them yet. This is what others say about their apps:

- The first time, Apps2Samsung opens a page in the browser of the computer or phone, where you sign in with a Samsung account. Any account will do. Nobody signs in on the TV.
- Export the certificate that it makes then, and keep it. The TV takes the next version only with the same one. With another one you have to remove Everyfin first, and everybody has to sign in again.
- If the remote has no digits, press its key 123 to type 12345. On Tizen 10, go down to "App Settings" before you type.
- If Apps2Samsung does not find the TV, pull its plug for a minute. The power button only puts it to sleep.
- A large update of the TV can remove Everyfin, as the one from Tizen 9 to 10 does. If your TV offers that one, take it first.

**TVs up to 2020** cannot run it, because Samsung blocks what it is made with there. A stick or box with Android TV or Fire TV, plugged into such a TV, is a way around that.

## Trying it on an LG TV

This is a test version. It has run on one LG TV so far, an OLED of 2025. It plays on TVs with webOS 26, version 11.2 or later. That is what TVs of 2026 come with, and LG is bringing it to many of 2022 to 2025 as a free update, one model after the other. What yours has, and whether there is more for it, is in "All Settings", "Support", "Software Update". On older ones, from webOS 5 on, the app should open, but nothing plays, and it says that the TV needs webOS 26.

You need a computer or an Android phone in the same network as the TV, and an account for developers at LG, which costs nothing. The menus can have slightly different names on yours.

1. Make that account on [LG's page for developers](https://webostv.developer.lge.com): press "Sign In" there, then "Create Account". LG sends a mail with a link in it, which you open.
2. On the TV, search for the app "Developer Mode", install it and open it. Sign in with the account, and press "Dev Mode Status". The TV restarts.
3. Open "Developer Mode" on the TV again and switch on "Key Server". Leave it open: it shows the address of the TV and a passphrase with six characters.
4. On the computer or phone, install [webOS Dev Manager](https://github.com/webosbrew/dev-manager-desktop/releases/latest). On that page, the file that ends in `x64_en-US.msi` is for Windows, `.dmg` for a Mac, `.apk` for Android, and `amd64.deb` or `amd64.AppImage` for Linux.
5. Open it, choose "Use Developer Mode", and press "Next", then "Skip". Type the address and the passphrase that the TV shows, with capitals as they are there, and press "Finish".
6. On the same computer or phone, download [`everyfin.ipk`](https://github.com/ungodlyhour/everyfin/releases/latest/download/everyfin.ipk). In webOS Dev Manager, open "Apps", press "Install" and choose that file. Everyfin is among the apps of the TV then.

Install the next version the same way, from step 6 on, over the old one, and everybody stays signed in. If webOS Dev Manager does not reach the TV, do step 3 again first: "Key Server" is off after every restart. Beside the version, the settings of Everyfin say when a new one is out.

**Developer Mode ends after 1000 hours, which is not quite six weeks. Then the TV removes Everyfin**, and everybody has to sign in again after you have installed it anew. The same happens when the TV restarts ten times without a network. So start the time anew before it is over, in one of these ways:

- On the TV, open "Developer Mode" and press "Extend". The time that is left stands there as well.
- In webOS Dev Manager, open "Info" and press "Renew session". The TV shows the new time only after its next restart. "Renew automatically" beside it explains how a computer that is always on does that by itself.

An account counts for one TV at a time. If you sign in with it on a second one, Developer Mode ends on the first.

**With the [Homebrew Channel](https://www.webosbrew.org)** on the TV, new versions come without a computer. Open its settings with the gear, press "Add repository", and type `https://github.com/ungodlyhour/everyfin/releases/latest/download/webos.json`. Everyfin is in its list then. Open it there to install it, and later to see whether there is a new version, which "Update" installs. Nobody has tried this on a TV with Everyfin yet. The Homebrew Channel does not make Developer Mode last longer.

## Subtitles without waiting

This is for whoever runs the server. On Samsung and LG TVs, iPhones, iPads, Apple TVs and Chromecasts, the server has to get subtitles out of a film before they can be shown. The first time that somebody turns them on, it reads the whole file for that. On Android and on computers Everyfin finds them in the film by itself.

With the [Everyfin plugin](plugin/README.md#subtitles-without-waiting) the server does that beforehand, while it has nothing else to do, and there is nothing to set for it.

Jellyfin's own plugin [Subtitle Extract](https://github.com/jellyfin/jellyfin-plugin-subtitleextract) does it as well, if you would rather have that one. It has run here on Jellyfin 12.4 and 10.11 with a film of 20 GB, and got out plain subtitles, styled ones, and the pictures of Blu-ray discs (PGS). These are the times for plain ones, with the server and Everyfin on the same PC:

| From turning plain subtitles on until they were there | Without | With |
| --- | --- | --- |
| Fast disk | 8 to 27 seconds | less than half a second |
| Disk that reads 150 MB a second, as a hard disk may | 2 minutes 8 seconds | less than half a second |

The server gets all subtitles of a film out at once, so the other kinds save the same wait. Pictures are large, though, and still have to come over your network. Jellyfin 12.4 sends them piece by piece. 10.11 sends all of them, 60 MB in our film, before Everyfin can show the first.

1. In Jellyfin, open Dashboard, Plugins, and choose "Available". Open "Subtitle Extract", press Install, and restart the server.
2. By itself it does nothing yet. Open it again under Plugins, press Settings, turn on "Extract subtitles and attachments during library scan", and save. From then on every scan does it for what is new, and takes longer. Leave "Text Subtitles" and "Graphical Subtitles" on, as they are.
3. For the films and episodes you have already, open Dashboard, Scheduled Tasks, and start "Extract Subtitles" once, then "Extract Attachments", which is for the fonts of styled subtitles. The first reads every file with subtitles from beginning to end, so start it when nobody watches.

The server keeps what it got out. That was 60 MB for the pictures in our film, and next to nothing for words.

## When something is wrong

Settings, About Everyfin, Send a report puts what the app did on your own Jellyfin server, without passwords or addresses. Attach that file to an [issue](https://github.com/ungodlyhour/everyfin/issues) and say which device you have and what happened. The app sends nothing of what you do to anyone but the servers you sign in to.

It asks one other place: about once a day every device looks on this project's page at GitHub whether there is a new version. You cannot switch that off. The question is the same from everybody and has nothing about you, your device or your server in it. GitHub sees the internet address of your home and the time, as every web page does that you open. If you press Install or open the download page, it sees that as well.

## Licence

[Mozilla Public License 2.0](LICENSE). Code by others keeps its own licence: see [third_party](third_party/README.md) and `apps/client/assets/licences`. Everyfin is not made by the Jellyfin project.

## Working on it

You need Linux, Docker, Python 3, rsync and ffmpeg. The design, and what has been tested on a real TV, is in [docs/design.md](docs/design.md).

| Task | Command |
| --- | --- |
| Install the pinned toolchain | `tool/setup.sh` |
| Check everything | `tool/check.sh` |
| Run the tests of the shared rules in a browser, as WebAssembly or as JavaScript | `tool/test_in_browser.sh dart2wasm core`, which explains itself |
| Build the app for Samsung TVs | `tool/build_tizen.sh` |
| Build the packages for Samsung TVs, LG TVs, Linux, Android and Jellyfin servers as for a release | `tool/setup.sh plugin`, `tool/setup.sh webos`, then `tool/release.sh`, which explains itself |
| Say what is new in a version, for the page of the release and for the app | A line or two in [docs/news.md](docs/news.md) |
| Have GitHub build the packages for every device, and keep them as a draft | `git tag v<version>`, then `git push origin v<version>` |
| Build the app for Linux, with a player of its own, as a folder and as one file | `tool/build_linux.sh` |
| Build the app for Android TV. A part of it is written in Rust, which comes in the container | `tool/build_android.sh` |
| Build the app for LG TVs | `tool/setup.sh webos`, then `tool/build_webos.sh` |
| Put Flutter's engine for LG TVs on GitHub, after a change to what it is made of | `tool/toolchain/release_webos_engine.sh`, which explains itself |
| Build the app for browsers, as a folder that any server can hand out. It needs `brotli` | `tool/setup.sh web`, then `tool/build_web.sh` |
| Try that in a browser, with a private Jellyfin | `tool/test_web.sh .test-server/server.json` |
| Make the folder where anybody can try the app on the site, from what `tool/build_web.sh` has built, and try that | `tool/build_try.py`, then `tool/test_try.sh` |
| Build the app for a Mac, with a player of its own, on a Mac with Xcode | `tool/setup.sh macos`, then `tool/build_macos.sh` |
| Build the app for iPhones and iPads, on a Mac with Xcode | `tool/setup.sh ios`, then `tool/build_ios.sh` |
| The same from another computer, on a Mac that `ssh` reaches | `MAC=<name@address> tool/build_ios.sh` |
| Build the app for the Apple TV, on a Mac with Xcode or with `MAC=<name@address>` from another computer | `tool/setup.sh tvos`, then `tool/build_tvos.sh` |
| Send the app for iPhone, iPad, Apple TV and Mac to TestFlight, once Apple's keys are there | The job `testflight` on GitHub, started by hand: [docs/apple.md](docs/apple.md) |
| Build the app for Windows from Linux, on a PC with Microsoft's Build Tools that `ssh` reaches | `WINDOWS_PC=<name@address> tool/build_windows.sh` |
| The same on that PC, with the player that `tool/build_player.sh windows` made on Linux | `powershell -ExecutionPolicy Bypass -File tool\build_windows.ps1` |
| Try a real player with real videos | `tool/test_players.sh` |
| Try the player of the web app with them, in a browser | `tool/test_web_player.sh`, and with `js` as JavaScript |
| Try the player for LG TVs with them, on such a TV | `tool/test_webos_player.sh`, which explains itself |
| Click in the app that was built for a Mac, on that Mac | `tool/test_mac_mouse.sh` |
| Try the buttons, the pointer and the rest of an LG TV with the program around the app | `tool/test_webos.sh` |
| Run the app for LG TVs on this PC, with a pretended TV around it | `tool/device/webos_on_pc.sh`, which explains itself |
| Install it on a TV in Developer Mode | `APPS2SAMSUNG=<apps2samsung-cli> tool/device/install.sh` |
| Start a private Jellyfin with generated films | `tool/test_server/start.py .test-server` |
| Drive the app on the TV from the PC | `tool/device/bridge.py`, which explains itself |
| Time the app, and compare with before a change | `tool/device/tour.py`, which explains itself |
| Find out what a Chromecast makes of us | `tool/device/cast_try.sh`, which explains itself |
| Do things to a simulated iPhone, iPad or Apple TV: install, start, fingers and keys or the remote, take a picture, read what is there and the log | `tool/device/ios.sh`, which explains itself |
| Put it on an iPhone or iPad of your own, signed with your Apple Account in Xcode, on that Mac | `tool/device/install_ios.sh`, which explains itself |
| Do things to an Android device: install, start, press keys, take a picture | `tool/device/android.sh`, which explains itself |
| Find out how the app does on an Android device, by itself in twenty to thirty minutes, or which keys of its remote arrive | `tool/device/measure_android.py`, which explains itself |
| The same on an iPad or iPhone, in less than twenty minutes and without a sound | `tool/device/measure_ios.py`, which explains itself |
