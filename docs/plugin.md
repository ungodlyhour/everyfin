# The plugin for Jellyfin, for apps and for whoever works on it

What it does for the people who use it, and how to install it, is in [plugin/README.md](../plugin/README.md). Everything here has an example in [plugin/examples](../plugin/examples) that the tests of the plugin and of the app read, so both sides mean the same.

## What an app asks first

`GET /everyfin/api/about`, signed in as with every question to Jellyfin:

```json
{"plugin": "0.5.0", "features": {"echo": {"v": [1], "on": true, "word": "Hello"}}}
```

- `features` has every feature that this plugin knows ([example](../plugin/examples/about/with-requests.json)). The first versions know none, and there it is `{}` ([example](../plugin/examples/about/without-features.json)). `echo` is one of the tests ([example](../plugin/examples/about/with-a-feature.json)).
- `v` are the versions that it answers. An app that knows none of them does without the feature.
- `on` says whether it is there for the person who asks. It is `false` for whom it is not meant, when an administrator has turned it off, and when it does not work with this Jellyfin.
- Whatever else a feature says is described with that feature.

An app normally asks after its first page, and again when its line to the server was cut, because a plugin comes and goes only with a restart. It keeps the answer for the next start. **404 means that there is no plugin**, or the one from before it had any features. So does whatever else no plugin of ours would say. An app works without it as it always has. Before forgetting a playback position, Everyfin waits for the answer, asking early if necessary. It needs a 404 or an answer that leaves out or switches off `watching`. A failed request or an answer it cannot read leaves the position alone.

## Addresses

`/everyfin/api/<feature>/<version>/…`, such as `/everyfin/api/echo/1/word`.

- **A new field is no new version.** Both sides leave out what they do not know, and never fail because of it.
- **What changes its meaning is a new version.** `v` then says `[1, 2]`, and version 1 stays for two years.
- `about` and `settings` are no features. `/everyfin/api/settings` belongs to the page in the dashboard, which always comes with the plugin that it is from. No app asks it for anything.

## Answers

They are JSON, with names that begin small, and nothing on the way keeps them. What is empty is there as `null`.

| Status | Means |
| --- | --- |
| 200 | It worked. How something stands is always a 200 with a word: `{"state": "waiting"}`, `unreachable`, `no_room` |
| 400, 415 | The question makes no sense |
| 401 | Nobody is signed in |
| 403 | Not for this person. An API key is no person, and only gets what administrators get |
| 404 | No such feature, version or address, or the feature is off. An app asks `about` again |
| 409 | Not yet: a file was asked for that is still being made. Or not any more: somebody else has changed the same meanwhile, and the app asks again before it does |
| 424 | Something behind it failed: the other server that a feature needs, or the feature itself. Asking again later may help |

**Nothing of the plugin is above 499.** The app takes a 502, 503 or 504 for a server that is away and keeps asking, and that is what a proxy says with them.

Who asks is what Jellyfin says, each time. Whether they may see a title is asked of Jellyfin too, each time, and never worked out here.

## The features

Each has a line here and its addresses in a `README.md` in its own folder.

- [front](../plugin/Everyfin/Front/README.md): whoever opens the server's own address in a browser gets Everyfin, once an administrator wants that. An app has nothing to do for it.
- [subtitles](../plugin/Everyfin/Subtitles/README.md): what people are likely to watch soon has its subtitles ready before anybody asks for them. An app gets them from Jellyfin as always, only sooner.

- [downloads](../plugin/Everyfin/Downloads/README.md): phones order films in a smaller quality, which the server makes in quiet hours. An app gets a file then that it can load in pieces, also while the phone sleeps.

- [requests](../plugin/Everyfin/Requests/README.md): people request films and series from Seerr through the server, which an administrator connects once.

- [limits](../plugin/Everyfin/Limits/README.md): how long somebody may watch in a day, which an administrator sets, also from an app. It holds in every app, and one that asks can say how much is left. On one device an app can count by itself, so that films play there without the server.

- [care](../plugin/Everyfin/Care/README.md) lets administrators name who can look after each person's home page. Each person can see who was chosen for them.

- [simple](../plugin/Everyfin/Simple/README.md) keeps six places and the subtitle choice for each person's simple home page. A helper can change them or start something on the person's own screen. Only the person hears what they have watched.

- [picks](../plugin/Everyfin/Picks/README.md): people who sit together get films and series that suit all of them, and what they have watched counts for everybody. An app needs the sign-in of each of them.

- [watching](../plugin/Everyfin/ContinueWatching/README.md) lets people take titles out of Continue watching and Next up in every app and keep their place. The answer says whether anything changed so the app knows when to offer Undo.

- [home](../plugin/Everyfin/Home/README.md) gives a TV the person's first rows, library order and the facts and pictures needed for the heading in one request.

- [debug](../plugin/Everyfin/Debug/README.md) lets an administrator collect reports and playback figures for a while from the apps of people they choose. Each device can decline.

## Adding a feature

It is a folder of its own in `plugin/Everyfin/`, and nothing anywhere names it: the plugin finds it by its attribute, and the build finds its part of the page. [The one of the tests](../plugin/Everyfin.Tests/Features/Echo) shows everything that one can do. It lies outside of the plugin altogether, and `tool/test_plugin_in_jellyfin.py` puts it into one version of it.

| File | What it is |
| --- | --- |
| `plugin/Everyfin/<Name>/<Name>Feature.cs` | The feature, in the namespace of its folder, with whatever else it needs beside it |
| `plugin/Everyfin/<Name>/page.html` | Its part of the page, if it has something to set |
| `plugin/Everyfin/<Name>/README.md` | Its addresses and answers |
| `plugin/examples/<name>/*.json` | An example of each answer |
| `plugin/Everyfin.Tests/<Name>/` | Its tests |
| `tool/plugin_tests/<name>.py` | What it does in real servers: a function `check(jellyfin)`, as in [echo.py](../tool/plugin_tests/echo.py) |
| This file | One line, in place of the comment with its name above |

```csharp
namespace Jellyfin.Plugin.Everyfin.Subtitles;

[Feature("subtitles", 1)]
public sealed class SubtitlesFeature(Kept kept, ILibraryManager library) : Feature
{
    public override void Map(Addresses addresses) => addresses.Get("1/titles/{title}", GetState);
```

The constructor gets what Jellyfin has, and the classes of the plugin. Each of those is made once and is the same one for all features, so what two of them need goes into `Frame/` and nowhere has to be registered. The time comes as a `TimeProvider`, so that tests can let it pass (`WebServer.Clock`). They also have accounts with rights and limits (`AddAccount`) and an internet of their own (`Internet`).

| In `Feature` | For |
| --- | --- |
| `Describe` | What `about` says to this person |
| `Map` | Its addresses. The methods behind them are written as for `MapGet` of ASP.NET. With `Person` as a parameter they know who asks, and `Who.Administrators` keeps everybody else out |
| `Run` | Work in the background, until it is told to stop |
| `Look` | Every request to Jellyfin, before Jellyfin answers it. It can refuse one, and hear how one ended |
| `BeforeSending` | A successful answer before Jellyfin writes it. Return a new one or null. Leave the original alone so that it can go out if the feature fails |
| `GetSettings`, `TestSettings`, `SaveSettings`, `GetState` | Its part of the page |

### What a feature keeps

`Kept` is the only class that writes files, except for what is too large for it.

- `SetSettings`: what somebody has set, all features in `config/everyfin.json`. Jellyfin's backup has it. Only the server can read the file, and the page never shows a key, only that there is one. Fields that this version does not know, because somebody went back from a newer one, stay in the file, except inside of lists.
- `SetNote`: what the feature notes by itself, in `data/everyfin/`. What is about a person is noted with that person. It is deleted within a day of their account. What cannot be deleted is in the log, and tried again each day.
- `Cache`: a folder for what is large and can be made again. The feature makes it, and ends what writes there when it is told to stop.
- People in the settings are not deleted by themselves. `People.GetIds()` says who is still there.
- A time of day is kept with its time zone.

### Work that takes long

Reading a whole film or converting one goes through `Workshop`, for all features together: one job at a time, only while the server is quiet, and stopped at once when it no longer is. [Preparation](../plugin/Everyfin/Subtitles/Preparation.cs) is one. The feature hands it over in `Run`:

```csharp
public override Task Run(CancellationToken stop) => workshop.Run(films, stop);
```

| In `Work` | For |
| --- | --- |
| `IsWaiting` | Whether there may be something to do. It is asked every five seconds, and nothing else happens while it says no |
| `Order` | What goes before what: subtitles are 0, films come after them |
| `MayWork` | What it needs beside a quiet server, for as long as it takes, such as certain hours. Whatever may go on while somebody watches says so here, as the [next episode](../plugin/Everyfin/Subtitles/NextEpisode.cs) does |
| `FindNext` | The next job, with the size and date of its file and what was there before. What is done or cannot be done any more must not come again |
| `Do` | The job. When it is told to stop, it ends what it has begun within a moment, deletes what is half done, and throws as everything does that was stopped |
| `CleanUp` | The same after a job has failed or the server was killed in the middle. Each job is noted in `data/everyfin/work.json` before it begins, and what could not be deleted stays there: it is tried again in quiet moments, and that job does not come again before it works |

- **The server is quiet** (`Quiet`) when it has run for five minutes, scans nothing, does no task of its own, records nothing, and has 5 GB free on each disk that we write to. With less than 2 GB, Jellyfin does not start. A TV service that says nothing for half a minute counts as recording, and nobody who presses play waits for it.
- **Somebody watches** (`Watching`) when a player says so, or when a film goes out and nobody says anything: in private, as a copy, to an old app. Whoever pauses for five minutes, or takes nothing more of a film for as long, watches no more. Whoever says that they have stopped does so at once, but only for what went to their device or belongs to their playback: somebody else may have the same film in private. Music does not count, unless it is downloaded as a file. `Began` is called the moment somebody presses play.
- **What goes on beside them must not be felt.** `Watching.FindLone` names whoever watches an episode while nobody else watches anything, and `Waited` grows for as long as a film makes somebody wait for the server or its disk. [Trickle](../plugin/Everyfin/Subtitles/Trickle.cs) has an ffmpeg stand still by that.
- **What fails twice is left alone** until its file is another one. When something is wrong that is no fault of one job, it rests for ten minutes. Somebody who wants to watch is no failure.

`Watching` sees every request, as soon as one feature has it in its constructor. It knows films by the names of the methods in Jellyfin's controllers, which are the same in 10.11.0, 10.11.11 and 12.4.

### Whose a film is

For the people in `Watching.Counted`, whom only [limits](../plugin/Everyfin/Limits/README.md) puts there, it also finds out whose a film is, how much of it goes out, and what their players say. While nobody is in there, nothing of that is looked up.

- **Whose:** the first of these that says something (`Viewers`): the sign-in, the number that Jellyfin gave the playback or the opened channel, everybody who has asked how to play this title from the same address, everybody who is signed in there. A film is theirs only when it can be for nobody else.
- **How much:** `TakeUnreported` has what went out and no player told of: how much was loaded for later, and when the rest can have been watched. `FindPlayers` has what the players say, also those on which somebody else plays something for them as well (see below).
- **No more:** `MayHave` says who may have which film. It is asked for every request, and once a second for what still goes out.
- A channel that the server reads from its own address, to convert it, is nobody's.

What goes wrong in `Watching` lets the film through, and the next request is looked at as usual.

### Whoever takes films along

What is on a device plays without the server. So whoever hands out films by an address of their own, or makes something to take along, asks `TakingAlong` first: `IsAllowed(person, device)`, with the device that `FindDevice` gets out of the sign-in. For most people that is every device. Those with a limit have one at most, which an administrator chooses in [limits](../plugin/Everyfin/Limits/README.md#films-on-the-way), and only our app counts by itself there.

### Whoever watches together

Several people can watch what one of them plays, and Jellyfin hears nothing of them. `Together` knows it as soon as "Pick for us" has begun something: `together.FindOthers(device, player, title)` names everybody but the player, and nobody for everything else that is played. Whatever counts for whoever watches, such as their time, counts for these people as well. Ask each time, because somebody can leave in the middle. `Seen` tells what they have seen to its end.

`TimeLeft` is the other way round. What limits the time of people sets `Of` in its constructor, to how long something may be that this person begins now, or `null` without a limit. "Pick for us" proposes nothing longer.

### Its part of the page

```html
<label data-feature="echo" class="everyfin-card everyfin-line" style="order: 17">
  <span class="everyfin-words">
    <span class="everyfin-name" role="heading" aria-level="3">Echo</span>
    <span class="everyfin-about">Says again what was said to it.</span>
    <span class="everyfin-state" role="status"></span>
  </span>
  <input type="checkbox" role="switch" class="everyfin-switch" name="isOn">
</label>
```

It is a card. What only goes on and off is a label with a switch, as here. What has more to set is a `<details>` with such a line as its `<summary>`, an `.everyfin-sum` at the end of that for a word on how it stands ("Off", "Nobody"), and an `.everyfin-body` with the fields. The name is the same as in the app, and what stands below it says what people get, in words that need no knowledge of the plugin.

The page fills every field with the setting of its name. When somebody presses Save changes, it sends all fields of every part that has changed: a box to tick as `true` or `false`, a number as a number, everything else as text. The button is only there while something differs from what was loaded. In `.everyfin-state` stands the line from `GetState`, or what is wrong. A refusal also stands beside the button with the name of the part, which opens. A feature that is off shows only why. `order` says where the part stands, because the build joins them by the names of their folders: from 11 on what is for everybody, from 21 on for some people, and from 31 on for when something is wrong.

An administrator can try settings without saving at `POST settings/<feature>/test` where a feature has a `TestSettings`. It returns a `SettingsTest` with either an `answer` or a `problem`. Else the address gives a 404.

What needs more has a `<script>` that gives its part a `show(settings)` and a `read()`. What `read()` returns before and after a change is compared, so it has to be the same for the same settings. `everyfinPage` is the page in there, and `everyfinPage.ask('GET', 'echo/1/word')` asks the plugin. Jellyfin replaces every dollar with braces in a page by a translation, so template strings do not work.

### In the app

`session.plugin` knows what this person was told last, from the start on (`packages/core/lib/src/plugin/`). `offer` is null for as long as a feature does nothing for them, or only in versions that this app does not know, and changes only with that feature:

```dart
final subtitles = session.plugin.offer(PluginFeature.subtitles);
if (subtitles.value case (version: _, :final values)) { … }
subtitles.listen((offer) => …);
```

- A feature is one line in `PluginFeature`, with the versions that the app can talk to.
- While `offer` is null, `answer.value?.stateOf(feature)` has the `state` of a feature that says one. For requests `off` means that people may connect Seerr by themselves, and `not_for_you` that they may not.
- Whoever gets a 404 from a feature calls `session.plugin.ask()`.
- Pictures of a feature want a sign-in like everything else. `pictureAt` takes it as `authorization` and sends it in the header, so no token gets into an address, a log or the name of a file.
- Its name on the page Settings, Server is one line in `plugin_rows.dart`. That page shows an administrator the `on` that they are told themselves. So a feature that does something for others alone, such as a limit for children, says `true` to administrators while it is turned on.

### The rules

A fault of the plugin must stay in the plugin, and a fault of a feature in the feature. What stands under "Otherwise" has happened in trials, on 10.11.0, 10.11.11 and 12.4.

| Rule | Otherwise | Do it like this |
| --- | --- | --- |
| Nothing is given to Jellyfin: no service, no filter, no controller | A service or a controller that misses a part of Jellyfin **ends the server** at its start. A filter answers every request to it with 500 | `Run`, `Look` and `Map` |
| No type is built on one of Jellyfin's, and none has a field with an enum or a struct of Jellyfin's | Jellyfin loads all types of a plugin at once. If one does not work, it turns off the whole plugin, with the web app | Keep the number, the name or a type of your own |
| No `await` on something that brings a type of Jellyfin's, no `await` inside a loop through a list of those, and no lambda that remembers an enum of Jellyfin's | The compiler makes hidden types with just such fields | `await task.Then(found => found.Items.Count)`. Take out what is needed before the loop |
| No `async void`, no bare thread or timer | What they throw **ends the server** | `Run`. A handler of an event of Jellyfin's is not `async`: it puts something into a queue |
| `Look` is quick | It stands in every request to the server | Compare the path first |
| What Jellyfin has renamed is looked up while running | `IUserManager.Users` is in 10.11.0, and gone in 10.11.11 | As `People` does it |

`RulesTests` finds the first four, except for threads and timers. Whatever else a Jellyfin lacks is found when the feature is made: every method in its folder is compiled before the first is called, and if one does not fit, the feature is off and says so. That does not see into generic methods.

### What stands around it

Jellyfin gets one service from us (`Features`), one filter (`RequestFilter`) and one step before its own (`FrontDoor`), which need nothing. `Features` makes each feature in the background, while the server starts, and puts a `GuardedFeature` around it:

| What throws | Then |
| --- | --- |
| Compiling it, its constructor, `Map` | It is off, and the page says that it does not work with this Jellyfin |
| `Run` | It is off until the next start, and the page says that it stopped |
| `Look` | The request goes on as if nothing had looked |
| `BeforeSending` | Jellyfin's answer goes out unchanged |
| An answer to an address | 424, and the next one is tried as usual |
| `Describe` | `"on": false` |
| `GetSettings` | The page says that they cannot be shown, and does not send them |
| `SaveSettings` | The page says that nothing was saved, and why |

The log names the feature each time, but a fault that repeats itself only once, and at most 50 of a feature until the next start. When settings cannot be read, features that need them are off and the page names the file: nothing is overwritten and no limit is forgotten without a word.

A feature is told to stop as soon as the server begins to end, and not when services are: that is up to half a minute later while somebody watches. It has five seconds.
