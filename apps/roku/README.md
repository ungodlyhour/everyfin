# Everyfin on Roku

From the repository root with Python 3.10 or newer, run `python3 tool/roku.py package`.
It writes `build/roku/Everyfin.zip`. The manifest goes at the root of the zip. The package takes only the
English words used on these screens, the [TV fonts and licences](../../tool/fonts/README.md),
the Everyfin launch picture and the small pictures for the controls and fades.
The two launcher icons use the Sunset drawing from `tool/make_icons.py`.

## Trying it on a device

Use a device set up for [development](https://developer.roku.com/dev/docs/developer-setup).
Installing replaces the single sideloaded app. Set the developer password in `ROKU_PASSWORD`
or point `ROKU_PASSWORD_FILE` at a text file outside the checkout. The three installer commands
also accept `--password-file FILE`. The developer password belongs to the device alone.

```sh
python3 tool/roku.py facts "$ROKU"
python3 tool/roku.py install "$ROKU"
python3 tool/roku.py start "$ROKU"
python3 tool/roku.py keys "$ROKU" Down Right Select
python3 tool/roku.py picture "$ROKU" build/roku/menu.jpg
python3 tool/roku.py log "$ROKU" --seconds 20
python3 tool/roku.py remove "$ROKU"
```

Use the forwarded host as `ROKU`. The port options are `--web-port` (80), `--ecp-port` (8060)
and `--console-port` (8085). Open the console before reproducing a problem. Pictures show
the sideloaded app's menus. Roku keeps the video plane out of screenshots.
[Control by mobile apps](https://developer.roku.com/dev/docs/external-control-api) must allow remote commands.

On the keyboard press Play or move down to Connect. Authorise the six digits in Jellyfin
or choose a name and enter the password. Someone else opens the keyboard for a name.
Roku's [password field](https://developer.roku.com/dev/docs/texteditbox) masks the text.
The login disclaimer of the server stands below the names, without its formatting.
The TV saves the session. It never saves the password.

With several people, choose a face. The star on Home or the face in the bar opens the menu of whoever is watching,
with everybody else in it. "Manage people" there leads to the faces again. Down offers PIN management and removal. A new PIN needs four digits twice. A locked face
asks again on startup, on switching, before changing or removing its PIN and before removal.
The TV checks each matching older sign-in at its own address with `/Users/Me` before
adding an address or setting a PIN. A lock on either copy protects the one remaining face.
The server ID and user ID identify the same person at a second address. If verification
fails, retry or go back. A face with an expired sign-in can still be removed.
Removal checks that face’s PIN locally and asks for confirmation. It leaves other
faces alone. Only a salted digest is stored beside the session. The PIN helps people sharing a remote.
It offers little protection against someone who can read the app's registry.
On a failed or empty Home, use Back or the star to
change people or servers. OK retries. "Find the server" (`components/Seek.brs`) asks at the known address and then at
home, without the sign-in, and everybody on that server moves along once somebody agrees. A refused sign-in only counts
as over when the server it belongs to has refused it. Adding or removing a person waits for the TV to
save the change. If that fails, OK retries and Back keeps the previous list.

Up from the first row or Back from a row leads to the bar. Down on Home opens the top row.
Right in the bar reaches the libraries in the person's order. OK goes to the grid. Down goes to the
tabs and tools. Right from the last card in a row reaches the letters in a long list.

`rules/lists.brs` says which tabs a library has, and which orders, filters and tools each of them.
It also builds the path for the server. A tab is a list or has rows, which are in `rules/shelves.brs`
and `components/Shelves.brs`. `components/Lists.brs` has the menus of the tools. A panel whose choices take a request
is opened with `loadMenu` in `components/Panels.brs`. How a tab was left stays
in `m.memory`. The server keeps its order and pictures as for the official apps. Its filters, whether there are names below
the pictures and the order of music stand in `lists` beside the person, for the last sixteen lists (`leftHere`). Random lists ask once for the whole order and
then for each page by its IDs, because the server would mix again for every page. A list over another page,
such as all with a person, is a grid with a `heading` and its `parent`. `openList` opens it and `leaveList` goes back.

The grid keeps at most three pages of three rows each, with at most four rows of posters.
A failed page can be retried from the grid. The other controls stay available.
Poster, letter and number searches all expand collections. A change that can affect membership
clears the filtered pages. The grid waits for the server and reloads at the nearest position.
A collection has the page of a title. `components/Collection.brs` puts what it holds below the buttons. `rules/collection.brs`
sorts that into rows by kind. A single kind, or more than five hundred titles, becomes one row with a `book` of pages,
which `paintPosters` draws like a library. What only that page can do with a card stands in `specialHere`. A playlist has a page of its own in `components/Entries.brs`. It keeps up to three pages
of 50 entries and draws only the rows in sight. OK acts when it is let go, because holding it opens
the menu of an entry. `source/playlists.brs` reads the whole order before it moves or removes anything. The heart before Settings shows up to twenty favourites per kind.
Libraries without a kind, such as Recordings, use their actual name and begin with their folders.
OK on a film or episode opens its page. Resume and the remote's Play key use the saved position.
Play from the start begins again. Watched and Favourite change the marks in Jellyfin. Up and
OK shows the full story. More opens information about the title or its file. Down visits the
cast, similar titles and Find more. Back returns to the same button or card.

A grouped card in a library row opens the series. Play on the series uses Jellyfin's Next up.
Down leads to the seasons and Down again to the episodes. OK on a season opens a list.
Left from the list leads to Play, Shuffle and the other actions. Right returns to the episodes.
Only available episodes are shown. Soon on TV opens the programme page or tunes a channel already on air.

The Everyfin bar sits over the [Video node](https://developer.roku.com/dev/docs/video).
OK pauses or resumes. Tap or hold an arrow, then rest or press OK to jump. Down reaches
the available buttons. Back cancels a pending jump, hides the controls and leaves the video.
The sound panel uses the tracks Roku reports. Subtitles come from Jellyfin as lines with their times.
`source/captions.brs` makes them ready on the network thread, `rules/subtitles.brs` reads them by the examples in
`conformance/subtitles.json`, `components/Captions.brs` times them and `components/SubtitleView.brs` draws them.
`components/Files.brs` searches for more and deletes those beside a video, by the rules in `rules/files.brs`. Pictures
of words, and whatever else somebody leaves to the server, come in the picture. `components/More.brs` has what stands
under More, `components/About.brs` what a title is about and who is in it, `components/LiveMore.brs` the same as More over a channel and `components/Insight.brs`
the playback information. `components/Unopened.brs` tells of a channel that does not come. The [Video node keeps focus for Roku’s Options overlay](https://developer.roku.com/dev/docs/onkeyevent).
The star and volume keys stay with Roku. When backing
out of the app, allow up to 2.2 seconds to send the last stop. A forced exit can interrupt delivery.
A temporary failure gets two retries, ahead of the next film. Returning to Home shows the
local progress first. Once Jellyfin acknowledges the stop, Home checks the rows again
and keeps the selected title if it is still there. On a failed title or playback request
Try again repeats the request, including the choice to resume or start over.
On now opens the channel. The [requirements](../../docs/requirements.md#on-roku)
list the pages and controls still missing.

## Search

Left from Home in the bar opens Search. Down reaches the letters. Switch to nine keys
at the bottom left or press a number on the remote. Press once for each letter.
For example, 9 then 4 finds Wing It! Up from the top of the pad reaches other possible
words. Right from the end of a row enters the results. Left from the first card returns
to the keys. The search button in a library keeps that library selected until you
choose Everywhere.

Search offers suggestions when empty. Opening a result remembers the search on this
Roku for this person. Forget these clears the list. On a
[voice remote](https://developer.roku.com/dev/docs/ifremoteinfo), Roku's
[voice field](https://developer.roku.com/dev/docs/voice-text-edit-box) accepts dictation.
The app uses the resulting text and requests no microphone permission.

Jellyfin supplies the results after a pause of 400 ms. Up to three kinds load together.
New searches cancel old requests and discard late replies. Telephone keys match pages
of film and series names on the network thread. Only matches cross to the screen.
This trades the instant local name index for a smaller memory footprint and a fresh
check of what the person can see. A rare name may need several requests.

## Music

Music is a library like the others. Its songs are a list from `components/Songs.brs` whose pages come from the grid.
`components/Corner.brs` has what Up leads to from the top of a page: the song that plays and the face.
An album and an artist have pages of their own in `components/Records.brs`, with their songs as rows from
`components/Songs.brs`. Songs from an instant mix, an artist or for the queue are fetched by `gather` in
`components/Song.brs` and arrive on whatever page is open by then. Play on an album starts the first song. A queue begins with
the songs already loaded and asks for the next part ten songs before the end. Back leaves it playing. Options or Replay brings it back.
A video or a change of person stops it. The Audio node asks Jellyfin for MP3.
Seeking starts a new response from that time in the same play session. The TV adds
that offset to positions it sends for progress, pause, resume and stop.
More on the page of a song is the menu of its card with `songWays` in front. Such a menu lies over all pages (`ofSong`) and
stays while songs and pages change below it. `components/Queue.brs` has the queue beside the cover. What needs a page of its own puts the song away first (`leaveSong`), which says
how to get back (`backToSong`).
"Don't note what I watch" is `components/Unnoted.brs` with `rules/unnoted.brs`. A film or a song hands its steps for taking
back to `source/reports.brs`, a channel or a recording to `source/tuner.brs`, where they wait for what is on its way and are
tried again while the server is away. The code in `source` runs on the network thread, which has none of the rules.

## Server replies

Incomplete replies pass through `source/answers.brs` before dispatch. A missing required
field fails the request. Lists drop individual broken entries unless that would move
the rest of a numbered page. The network thread checks number matches before filtering.

While the server is away, `components/Again.brs` asks again for what is missing on the open page. Whatever shows or keeps a
failure calls `tryLater`, and `askMissing` looks five seconds later at what is still open. While other answers for the page are on
their way (`isAwaiting`), it looks again after that. What is asked for that way leaves the page as it is until there is an answer.
Roku says only that no answer came, not whether anybody is there. So a request that `ask` has sent four seconds ago leads to a
small question to the same server (`isDoubted` in `source/http.brs`). Any answer gives all that it was asked thirty seconds in
place of eight.

## Settings

Move to the gear after the libraries, then press Down or OK. The names of the pages are at the left, and the page of the
one with the highlight is beside them (`components/Settings.brs`). Its rows come from `rules/settings.brs`: what is chosen,
whether a switch is on, what opens, and which heading they stand under. `components/Cards.brs` draws them. Back returns to
the names and then to the bar. A page that is opened from another stands alone.
Display, the combined Home row and playback choices follow each person, apart from missing episodes and the pictures of episodes, which Jellyfin keeps for all apps. The app
reads Jellyfin display preferences for `settings` with client `everyfin` at sign-in
and before writes. The newer timestamp wins per choice, including resets to a default.
Joining two addresses of the same person uses that same rule.
Only those choices are cached here. A failed sync can catch up at the next sign-in.

With the plugin, Home also edits Jellyfin’s ten row slots, the libraries to leave
out of new titles and whether to hide watched items. Subtitles uses the same Jellyfin
configuration, and says how they look. What goes for everybody at this TV, such as which of them the
server draws, is in `m.here` and in the registry under `here`. Music
sets the MP3 rate for the next song on this TV. Server shows the address and About
shows the installed version. `components/Rest.brs` is the screensaver, by the rules in `rules/rest.brs`. Roku's own comes over it when its time is up.

Jellyfin accepts whole settings documents. The network thread in
`source/documents.brs` queues reads and edits across pages. Each edit starts
with a fresh, checked copy for that account. If a write loses its reply, a
second read checks what arrived before the queue moves on. A failed or
incomplete read offers Try again. Nothing clears even an unfamiliar Home row.
Two clients can still write between one another’s read and save.

## Live TV

Live TV follows Jellyfin’s order in the bar. Use a plugin that includes Live TV in its
list of places or plain Jellyfin. In Guide, Down from the tab goes to the programmes.
Left from now reaches the day, favourite channels, number pad and badge settings, which stay open until Back.
OK watches a channel or opens a future programme. Use Play to tune from any time.
Hold OK for the menu of a programme or a channel. `components/Broadcasts.brs` has it for every page, also outside Live TV.
Record and cancel are available with permission. Stopping a recording asks first.

Up and Down change channels after 400 ms of rest. OK shows what is on and what comes
next. OK again pauses. Down from the line reaches Channels, numbers, Guide, the previous
channel and the other controls. Left and Right move through the available part of the
stream. Go to live leaves a little video ahead of the player. Use the remote digits or
the pad for a number such as 10.1. Back cancels a number or closes the open controls.

The directory loads in pages of 100 names and numbers. The guide uses server time and
asks for four hours on ten channels at a time, with at most two requests in flight.
It reuses eight rows, keeps only nearby blocks and reads a description after a rest.
The [Roku clock setting](https://developer.roku.com/dev/docs/ifdeviceinfo) sets the time format.

The message loop owns one tuner. It keeps the latest choice while waiting for the
previous return, including unanswered openings. An opening that comes too late
or whose claim could not be sent goes back through LiveStreams/Close. Playback
uses the same source that supplied the tuner ID. If that source is incomplete
the app returns it without starting another source. A progress
report claims the stream, then a second clears it from the session before HLS
conversion. Playback reports leave out the stream ID. See [the server behaviour](../../docs/design.md).

For a shared input, end the conversion first and lend the stream to the session
while that runs, for up to two seconds. A stop gives the stream back once. On
exit or with a private input the stop names both IDs. A late playlist can end
its encoder again without a second counted return. After 50 seconds without
contact, leave the return to the server. If an opening never answers, its ID
is unknown and another opening has to wait. The player requests HLS with AAC sound.

Channel numbers follow ChannelDial. A prefix alone waits, and confirming it
leaves the picture alone. Inside either list, the number moves the highlight.
The day picker keeps the local time shown at the left edge where possible.
The port also finishes Record after leaving the programme and waits for changes
to recordings and favourites on a normal exit.

Try long pauses, a held key, seeking in live HLS, a recording running alongside and
leaving with the system Home key on a device. A forced exit can interrupt release.
A running recording has no tuner of its own. `source/tuner.brs` looks after it like a channel, but ends only its conversion.

The tabs are Guide, Programmes, Channels, Recordings, Schedule and Series. `liveTabs` in `rules/live.brs` leaves out
the last three for someone who may not record, unless there is something in them. `components/Programme.brs` keeps the pages above a tab in a stack, so Back
returns to the same row. A title needs the app for itself: `components/LiveBack.brs` closes live TV for it, remembers the pages,
what the list below shows and which channel was on, and builds all of it again on the way back. A change to a timer goes through `source/documents.brs`. It reads the newest version, changes one
field and sends the whole timer back, because Jellyfin replaces all of it.

## How Home is made

The [plugin](../../plugin/Everyfin/Home/README.md) sends the person's first rows in one
answer, with the image tags, short facts and ordered places in the bar. Older versions
and plain Jellyfin use `/UserViews` for the bar. Jellyfin alone supplies a fixed set of rows.
The fallback asks for no total counts and can show the other rows before Next up arrives.
The plugin does not say which kind of HDR a film has. `askColours` in `components/Facts.brs`
asks Jellyfin for that once Home is there, for the row that is lit and the next.

[Roku lists PNG, JPEG, GIF and BMP](https://developer.roku.com/dev/docs/media) and supports
WebP from OS 9.4 after a version check. We ask Jellyfin for JPEG at display size and
PNG for logos and faces to preserve transparency, whatever format the library uses.

For multiple cuts the plugin can pair an otherwise hidden version with its own position on
Jellyfin 12. Without that answer the TV can compare only the versions the server exposes.
Roku reports codecs, profiles, sound and display properties. Its decoder probe supplies no
bit rate ceiling. The profile uses [Roku's limits](https://developer.roku.com/dev/docs/media)
of 10 Mbit/s for H.264 and 40 Mbit/s for HEVC. Jellyfin decides whether to return the original,
repackage it or convert it. Authentication stays in the HTTP agent.

Run `python3 tool/look.py` when the Flutter theme changes. The tool reads the TV measures,
colours, type, timing and icon numbers from the client. `python3 tool/look.py --check` checks
the generated BrightScript. `python3 tool/look.py css` prints the same values as CSS variables.
The packer prepares the gradients, button ends and rounded frames at build time. The look
also includes the letter widths from Figtree for sizing the buttons and wrapping short lines.
SceneGraph uses a 1280 by 720 canvas and scales it by 1.5 at Full HD.

The Home backdrop waits for a resting highlight, with a single load at a time. The screen reuses
rows and cards and keeps at most one extra row on either side. Models identified in
`hasRoom` from [Roku's hardware table](https://developer.roku.com/dev/docs/hardware)
have OpenGL ES and at least 1 GB. They include the 3830X stick and 4800X Ultra.
They get backdrop fades, sliding rows, a growing focus frame, rounded idle cards and long names that run past
(`components/Passing.brs`). On the 512 MB 3840X,
the 5000X without OpenGL and unidentified models those effects are off. Check the actual
player for a highlight within 100 ms, Home with pictures in 3 seconds and app memory below 60%.

## Unattended run

Use a dedicated test account. Playback really changes its watch history. Give it at least two
cards and a film longer than 30 seconds. The server and collector must be reachable **from the Roku**.
Keep the sign-in file outside the checkout. Give it the fields below, or replace `userId` and
`token` together with `username` and `password`. Omit `itemId` to play the first film on Home.

```json
{"server":"https://media.example.org","userId":"USER_ID","token":"ACCESS_TOKEN","itemId":"FILM_ID"}
```

```sh
MEASURE=https://collector.example.org/result python3 tool/roku.py package --account "$ACCOUNT_FILE"
python3 tool/roku.py install "$ROKU" build/roku/trial.zip
```

Installation normally starts the app. Each launch runs the trial once. The private zip contains
the test sign-in in plain text. Keep it out of releases, remove the sideload after testing,
discard the zip and revoke the test sign-in. Without a file the trial can use a previous
sign-in or Quick Connect. It never saves its test account. Packaging without `MEASURE`
excludes the trial code and settings and rejects `--account`.

The trial posts one JSON object, without Jellyfin credentials, to the exact collector URL.
It records model, software, app memory, graphics and display resolutions, decoder answers,
the first page and Home with images, and the number of missing pictures. Each of 60
directional presses runs the normal handler and checks the highlight on the next timer
turn. These times include the wait for that turn. They cannot measure remote radio delay
or when the TV displays a frame. Memory is the app's headroom and percentage of its limit,
or the system memory level on older players. The trial plays for 15 seconds excluding
pauses, asks for a ten-second jump and a one-second pause, then stops. A 90-second deadline
ends a stalled run. Errors carry stage and number only. A failed delivery is not retried.

## Checks

`python3 tool/roku_test.py` tests the packer and device commands using local servers.
`python3 tool/look_test.py` checks the theme reader and the icon file.
With a separate installation of brs-node, run the rules and event handlers from the repository root in Bash.

```sh
brs-cli --root "$PWD" apps/roku/rules/*.brs apps/roku/source/{reports,dial,colours,tuner,answers,documents,playlists,neighbours,letters,captions,speed}.brs apps/roku/measure/run.brs apps/roku/test/rules.brs
brs-cli --root "$PWD" apps/roku/rules/*.brs apps/roku/components/{Device,Everyfin,Server,Actions,Joining,Editing,Person,People,Related,Series,Season,Player,Controls,Captions,Offers,About,More,LiveMore,Unopened,Trouble,Again,Insight,Library,Lists,Shelves,Tiles,Favorites,Pin,Digits,Profile,Connect,Seek,SignIn,Guests,Typing,Question,Reset,Fins,Qr,Search,Live,Guide,Watch,Recordings,LiveRows,LiveBar,Channels,Numbers,Options,Cards,Rest,Agenda,Details,Choices,Memory,Collection,Entries,Songs,Records,Corner,Programme,Broadcasts,LiveBack,Plans,Song,Facts,Passing,Pinned,Suggested,NowPlaying,Queue,Panels,Files,Preferences,Settings,Arrangement,Debug,Unnoted}.brs \
  apps/roku/source/{http,reports,registry,dial,tuner,answers,documents,playlists,neighbours,letters,captions,speed}.brs apps/roku/test/session.brs
```

Check the final line for zero failures. The same address cases, [row order](../../plugin/examples/home/order.json) and [home response](../../plugin/examples/home/rows.json)
are read by the other clients or the plugin. To check the screens with BrighterScript, unpack each
built zip separately and run `bsc --create-package false --copy-to-staging false --files '**/*'`
in that folder. No Node tools are required to package or install.
