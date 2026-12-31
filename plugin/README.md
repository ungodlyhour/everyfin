# Everyfin on your Jellyfin server

This plugin puts Everyfin on your own server. Everybody who has an account there can then watch in a browser, with nothing to install: they open the address of the server with `/everyfin` at its end, such as `http://192.168.1.10:8096/everyfin`.

It needs Jellyfin 10.11 or newer, and somebody who may change the settings of the server.

## Installing it

1. Open Jellyfin in a browser, then the Dashboard, and there Plugins and Manage Repositories.
2. Press New Repository. The name can be Everyfin, and this is the URL:

   ```
   https://github.com/ungodlyhour/everyfin/releases/latest/download/manifest.json
   ```

3. Press Add, and go back to Plugins. Choose Available at the top, then Everyfin, then Install. Jellyfin warns of every plugin that does not come from its own people, so of this one as well.
4. Go to Dashboard and press Restart. Whoever is watching something is interrupted.

Everyfin is there once the server is back. The menu of the Dashboard has it under Plugins, with a button that opens it and, once there is something to set, the settings.

Every version has the file `everyfin-jellyfin.zip` too, on [the page of the release](https://github.com/ungodlyhour/everyfin/releases/latest). That is what your server fetches, and nobody needs it by hand.

If you use a proxy for your server, there is nothing to change: Everyfin has the same address as Jellyfin itself, also when that ends in a folder.

## What the page can do

It is the same app as on every other device, made for computers first: films, series, live TV, music, books, photos, several people with PINs, and subtitles of every kind. It runs in Chrome, Edge, Firefox and Safari. On a phone or a tablet the app for that is the better one.

What it cannot do, and the apps can:

- take films and music along, play on a Chromecast, and search by voice
- keep the screen on over plain http, because browsers allow that only with https
- play as much as it is. Your server has more to convert for a browser: sound in DTS, films in HDR, and in many browsers HEVC

## At the address of your server

Whoever opens the address of your server in a browser, such as `http://192.168.1.10:8096`, gets Jellyfin's page. If you would rather have Everyfin there, open the page of Everyfin in the Dashboard, turn on "Everyfin as the web page of this server", and press Save changes. It counts at once, and is off from the start.

- **Jellyfin's page stays at the same address with `/web/` at its end**, such as `http://192.168.1.10:8096/web/`, and with it the Dashboard. So the way back is always there: open that, go to the page of Everyfin in the Dashboard and turn it off.
- Bookmarks and links into Jellyfin's page go on, and so do its own apps, other plugins, and signing in through another service.
- A page that shows Jellyfin inside of itself, such as a start page for everything at home, needs the address with `/web/`. No other site can show Everyfin inside its own.
- In Everyfin itself, Settings, Server leads to Jellyfin's page, and an administrator to the Dashboard. Both open in a new tab. That page has a sign-in of its own, so you may have to sign in there once more.
- When the plugin is turned off or taken off, the address leads to Jellyfin's page again. It also does when an update did not fit onto the disk.

## Subtitles without waiting

Many films have their subtitles inside. When somebody turns them on, Jellyfin reads the whole film before the first words appear, which takes minutes for a large one on a slow disk. With this plugin they are there at once, in Everyfin and in every other app for Jellyfin.

For that, the server takes them out beforehand while it has nothing else to do. It does so for what people go on with, for the next three episodes of their series, and for what is new. As soon as somebody presses play it stops.

There is one exception. While one person alone watches an episode with subtitles on, the server gets those of the next one, so that they are there when it begins. It reads for that only a little at a time, and not at all while the film needs the disk. This needs Linux or a container, and leaves out files of more than 10 GB.

It is on from the start. The page of the plugin has a switch, and says how many titles are ready and how much room that took. It stops at 10 GB, and usually needs far less. With less than 5 GB free on a disk of Jellyfin's, it waits.

It needs Jellyfin 12, or Jellyfin 10.11 on Linux or in a container.

## Downloads made overnight

Somebody who takes a film along on a phone often wants a smaller one. Jellyfin makes that while the phone loads it, which takes long, and the phone has to stay awake. With this plugin the server can make it beforehand, in hours when nobody watches. Then it is ready to be loaded, and a load that breaks off goes on where it was.

Whoever downloads a smaller film in Everyfin then chooses between "Overnight" and "Now", and reads by when it is about ready. Once it is made, the phone or tablet loads it by itself: at night while it lies on its charger, over Wi-Fi, or else as soon as the app is open. So a film for the journey has to be ordered the evening before. Of a series, Everyfin can keep the next episodes ready: once you have watched one, the next is made the following night. When iPhones and iPads do that at night is up to them, so open Everyfin once before leaving, and see that it is there.

It is off until you say how much room it may take:

1. Open the page of Everyfin in the Dashboard, and turn on "Downloads made overnight".
2. Enter how many GB there are for that. 50 GB are about 25 films of two hours in a good quality. While one is made it needs twice its size.
3. Say from when to when, and press Save changes. The hours go by the clock of your browser, also when the server runs in another time zone.

- It uses the graphics and all else that is set in Jellyfin under Playback, Transcoding, as if somebody watched a film that has to be converted.
- It stops as soon as somebody presses play, and goes on from there afterwards. It waits while Jellyfin does something else, and while less than 5 GB are free.
- Whoever orders a film needs the rights in Jellyfin to download, to have files repackaged, and to have video converted, and that for audio when the sound changes. They are looked at again when the film is made and when it is loaded.
- Two people who want the same film in the same quality share one, and neither hears of the other. Otherwise they take turns.
- A film goes once every phone that ordered it has it, when the original is deleted or replaced, and after 14 days. Turning this off deletes all of them.

## Requests with Seerr

With [Seerr](https://seerr.dev), people ask for films and series that your server does not have. You connect it here once, and then it works for everybody on every device, without a password and also away from home, where only your Jellyfin can be reached. Whoever had connected Seerr in the app by themselves has nothing to do. An app older than this plugin goes on with its own connection.

1. Use Seerr 3.3 or newer, set up with this Jellyfin, Plex or Emby.
2. Open the page of Everyfin in the Dashboard, and there "Requests with Seerr". Enter the address at which your server finds Seerr. In containers that may be another one than in your browser, such as `http://seerr:5055`.
3. In Seerr, open Settings, General, copy the API Key, and enter it as well.
4. Press **Test the connection**. If Seerr uses Plex or Emby, choose an account for each person. Check the suggestions, and choose **Nobody** for anyone without an account there. People sharing an account share its limits and see each other's requests.
5. Tick whoever should not get it, and press Save changes. The page says so when something is wrong with the address or the key.

- Everybody asks as themselves, with the rights and limits that they have in Seerr. When Seerr uses this Jellyfin, whoever is new there is added if "Enable New Jellyfin Sign-In" is on in Seerr.
- With Plex or Emby, nobody is added. Only the matches you save count. If an account goes, choose another on this page. A change of address or server kind needs new matches.
- Whoever has an age limit in Jellyfin does not get it, because Seerr knows no such limits.
- Who asked for what is only for people who may see requests of others in Seerr. Its own page shows that to everybody.
- The key can do everything in Seerr. It stays on your server, and no app gets it.
- Pictures of these titles come through your server from TMDB, so that TMDB does not learn who looks at what.

## Screen time for children

You say how many minutes somebody may watch in a day, and that holds on every device and in every app for Jellyfin, not only in Everyfin. Nobody has a limit until you set one, and nothing changes for everybody else.

1. Open the page of Everyfin in the Dashboard, and there "Screen time for children". Enter the minutes below their name. "Another time on some days" is for the ones on which they may watch for longer, shorter or not at all.
2. Look whether the time zone is where they live, and press Save changes.

In Everyfin itself you find the same as "Screen time for children" in the settings, under Server, and behind your own face once somebody has a limit. There it counts with each press.

- **"15 more minutes"** is for today alone, and again and again if you like. What was too much can be taken back. It works while a film runs, and also when their time is over: in Everyfin the film then waits on their screen with "Keep watching". There you can give more at their TV as well, if you have signed in on it and have a PIN.
- Films, series, recordings and live TV count, also when an app is told not to note what is watched. A pause does not count, and two devices at once cost no more than one. Music and audiobooks do not count, and go on when the time is over.
- They hear when ten minutes are left, and when one is. Then the film stops and keeps its place. An episode with ten minutes left at most may finish.
- An app that does not obey gets nothing more of the film after ten seconds. It may show for a while what it has loaded already.
- A new day begins at 4:00 in the morning, so a late evening still belongs to the day before.
- Whoever has a limit cannot download films or episodes. An app that plays films by the address for downloads cannot play them either.
- **On one phone or tablet they can**, once you choose it for them under "Downloads". Open Everyfin there once with their account, and it is among the choices. Films there also play without your server. Everyfin counts that time by itself, stops when it is over, and tells your server as soon as it is back. Until then they can use the time of a day there and at home. A plan lasts 30 days including today. You can choose another device at any time, or none. Until a previous device confirms it has no plan or the plan ends, you see how long it may still play without your server.
- The page says how much each of them has watched today. The server keeps no list of what that was.

**It cannot help** when a child knows another account or finds one without a password, uses your phone while it is open, or has films on a device already in another app. Administrators have no limit.

If you turn the plugin off or take it off, the limits end.

## The simple home page

Someone you trust can look after six places on your home page from their phone, leave a few words with a film or start it on your TV. They cannot see what you watch. As an administrator, open Settings in Everyfin, choose "People I look after", pick the person and turn on "Simple home page". Under "Who looks after this page" you can choose who else may help.

## Pick for us

Two people have searched for a film for longer than it takes. With this, everybody who sits there comes in with their own account, and the server finds films and series that suit all of them: what each of them may see, by their age, tags and libraries, what nobody has begun, and what is not too long. What was watched to its end then counts as watched for all of them.

There is nothing to set. Sign in with everybody's account on the device you watch on. From then on, Everyfin has a sofa next to your picture at the top. Tick who is there, and choose. Whoever has a PIN enters it. The next time, the same people are ticked already, but for those with a PIN.

It counts for everybody only on the device where you have chosen it, and not when you send it to a Chromecast or another TV. The next episode of a series counts for whoever is signed in, as always.

## Continue watching

In Everyfin, open the menu of a film or episode and choose "Remove from Continue watching". For a series you can take out one episode or the whole series. It stays out of Continue watching and Next up in every app you use with this account, including the rows in a library. You keep your place. Playing any version of a film brings it back. Playing any episode brings back its series. Episodes you took out separately stay out until you play them or undo the change.

This is on unless you turn it off on the page of Everyfin in the Dashboard. With it off, taking out a film in the app forgets your place again.

## New versions

Jellyfin looks for one when it starts and once a day, and installs it by itself. It counts from the next restart on. Whoever has Everyfin open in a browser at that moment gets the new version by themselves: the page loads itself anew once the server is back, or once their film or song is over.

To have it at once, open Plugins, Everyfin in the Dashboard. **The button is in the list Revision History:** open the line with the newest version there and press Install. Jellyfin asks whether you trust it, because it does not come from Jellyfin's own list. Then restart the server from the Dashboard. If the newest version is not in the list yet, load the page again after some minutes.

The page may say "Repository: Unknown" for the version you have. Our list names only the newest one, and nothing is wrong.

For this, your server asks GitHub for the address from step 2. GitHub sees the internet address of your server, as with every download. The plugin itself asks for nothing on the internet but the pictures for requests, once you have connected Seerr.

## Taking it off

Open Plugins, Everyfin, and press Uninstall. That also deletes everything it has kept, and after the next restart nothing of it is left. Subtitles that are ready stay, because Jellyfin keeps them itself, and deletes them with the film. If you do not want it back, also remove it under Manage Repositories.

**Do not turn it off first.** Jellyfin tells only a plugin that runs that it goes. If you want to turn it off and leave it off, press "Delete" on its page before that, beside "Delete what Everyfin keeps". It keeps nothing more from then on, until Jellyfin starts with it again.

## What it keeps, and where

| | In a container | On Debian and Ubuntu |
| --- | --- | --- |
| What you have set | `/config/config/everyfin.json` | `/etc/jellyfin/everyfin.json` |
| What it notes by itself | `/config/data/everyfin/` | `/var/lib/jellyfin/data/everyfin/` |
| What is large and can be made again | `/cache/everyfin/` | `/var/cache/jellyfin/everyfin/` |

If it was turned off or deleted by hand, delete these yourself. Your films and accounts are in none of them.

**A backup that Jellyfin makes holds the first one**, so your settings come back with it. The key of Seerr is in there too, and anybody who gets the backup can read it. "Delete" does not reach backups. The other two are in no backup.

## Licence

The files in this folder are under the [Mozilla Public License 2.0](../LICENSE), like the rest of Everyfin. The finished package is under the [GNU General Public License, version 3](package/LICENSE), because it is linked against parts of Jellyfin that are. The Mozilla licence allows that. Everyfin is not made by the Jellyfin project.

## Working on it

| Task | Command |
| --- | --- |
| Make the container that it is built and tested in | `tool/setup.sh plugin` |
| Build the package and the catalogue, with the web app in it | `tool/build_plugin.sh` |
| Test its rules | `tool/test_plugin.sh` |
| Have new servers with Jellyfin 10.11.0, the newest 10.11 and 12.4 install it, update it, use its page and what it does, with a new Seerr beside each, and take it off. Needs internet | `tool/test_plugin_in_jellyfin.py` |

After a change to its packages in a `.csproj`, write the lock files anew: `docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp -e NUGET_PACKAGES=/tmp/packages -v "$PWD/plugin:/plugin" everyfin-plugin-build dotnet restore /plugin/Everyfin.Tests --force-evaluate -p:ArtifactsPath=/tmp/build`, then make the container again. How it works is in [docs/design.md](../docs/design.md#the-plugin-that-hands-out-the-web-app), and how it gets another feature in [docs/plugin.md](../docs/plugin.md).
