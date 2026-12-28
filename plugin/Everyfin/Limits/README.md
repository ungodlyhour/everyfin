# Time for children

An administrator says how long somebody may watch in a day, on the page of the plugin or in the app. What it does for people is in [the README of the plugin](../../README.md#time-for-children), how it is built in [docs/design.md](../../../docs/design.md#limits-of-time). It holds in every app for Jellyfin, and an app needs none of what is here. One that asks can say how much is left.

## For whom

In [`about`](../../examples/about/with-a-limit.json):

| `on` | `minutes` | `people` | `away` | |
| --- | --- | --- | --- | --- |
| `true` | a number | `null` | `false` | This person may only watch for so long, today for as many minutes as that. All of a day is 1440, for whoever has a limit on other days alone. They cannot download films or episodes on this device |
| `true` | a number | `null` | [`true`](../../examples/about/with-a-limit-away.json) | The same, but this is the [one device](#films-on-the-way) on which they can |
| `false` | `null` | `null` | `null` | They have no limit |
| `true` | `null` | a number | `null` | An administrator, who is [told](../../examples/about/with-limits-for-others.json) how many people have a limit, or 0 when nobody has. They never have one themselves |

## What an app asks

`GET /everyfin/api/limits/1/me`, always a 200:

```json
{"state": "on", "minutes": 120, "left": 2880, "next": "2026-12-28T03:00:00Z"}
```

| `state` | |
| --- | --- |
| `off` | No limit. Everything else is `null` |
| `on` | `left` are the seconds that are left today |
| `finishing` | The time is over. The episode that was playing may finish in the app where it plays, and nothing else begins |
| `over` | The time is over |

`minutes` is for today, with what was given for today alone. `next` is when the next day begins on which they may watch at all, which is at 4:00 in the morning where these people live, or `null` when there is none. Each state has an example in [plugin/examples/limits](../../examples/limits). Nobody can ask here about somebody else.

## Films on the way

Whoever has a limit has no downloads, because nobody counts a film that plays without the server. An administrator can name one device for them that counts by itself, and there they have what everybody has: downloads, copies made overnight, and films that play without the server. **At worst that costs a day twice**: once there without the server, and once at home, before either has heard of the other.

An app that can do that says so, for as long as somebody with a limit is signed in on it. Before it has done that once, no administrator can choose this device.

`POST /everyfin/api/limits/1/me/away`, by which it tells [what it has counted](../../examples/limits/away-report.json):

```json
{"name": "4f1c2a9e", "days": {"2026-12-27": 2160, "2026-12-28": 600}}
```

- **`days` has all that was ever counted on a day**, in seconds, by the names that the server gave to the days. So it can be sent again whenever there was no answer: it counts once. Without news it is empty.
- **`name` is one of the app's own for that count**, of letters, digits and `-`. An app that has lost its count, or begins a new one, takes another name.
- It counts for the day on which it was watched. One that is over is over. One that is still to come, for a device whose clock was put forward, has so much less when it comes.
- What comes from a device that was chosen once, and is no longer, counts as well.
- An app tells only of films and episodes that it played while the server did not hear of it. Of all the others the server knows from the player's own word, as from every app.

The answer is that of `1/me` with what the app goes by until it hears the next one, or `null` where that is [not this device](../../examples/limits/away-elsewhere.json):

```json
{"state": "on", "minutes": 120, "left": 720, "next": "2026-12-28T03:00:00Z",
  "away": {"now": "2026-12-27T12:00:00Z", "until": "2027-01-26T03:00:00Z",
    "days": [{"day": "2026-12-27", "from": "2026-12-27T03:00:00Z", "minutes": 120, "left": 720, "counted": 2160}]}}
```

| | |
| --- | --- |
| `now` | What the server's clock says. That of the device may be wrong, or was changed by somebody |
| `days` | 30 of them, from this one on. Each ends where the next one begins. What was given for today is in `minutes`, and with it the days of the week, so an app needs to know neither |
| `left` | The seconds that are left of it, as far as the server knows |
| `counted` | How much of what is gone it knows from this very count. What the app has counted beyond that goes off `left` |
| `until` | Then it is over, and films there need the server again. Any answer before that begins 30 new days |

What ends it: an administrator names another device or none, or `until` has come, or they sign out there. The files stay, and play again as soon as the app hears that they may. Without a limit nothing of this is asked.

**The device is the one of the sign-in.** Every app says itself which device it is, so for these people the server looks up whether the sign-in belongs to that device. Another app that uses the name of the one device gets no downloads.

## What an administrator asks and changes

For administrators alone, with a 403 for everybody else. An API key may, too.

| | |
| --- | --- |
| `GET 1/people` | Everybody who can have a limit, by their names: [people.json](../../examples/limits/people.json) |
| `PUT 1/people/<id>` | Sets how long they may watch from now on, and answers as above with this person |
| `PUT 1/people/<id>/device` | Names the one device on which they can take films along, and answers with them as well |
| `POST 1/people/<id>/today` | Gives them more for today alone, and answers with them as well |

```json
{"minutes": 120, "days": {"sat": 180, "sun": 0}, "rev": "120", "offsets": [60, 60, 60, 120, 120, 120, 120, 120, 120, 120, 60, 60]}
```

- `minutes` is for every day that has none of its own in `days`, from `mon` to `sun`. `null` is no limit, 0 is a day without any time, and all of them together are what holds from then on.
- **`rev` is the one that this app was last told.** When somebody else has changed the time of this person meanwhile, nothing is changed and the answer is a 409. Then the app asks again and shows what is there. What was given for today has nothing to do with it.
- `offsets` may be left out. They say how many minutes the device is away from UTC at noon on the first day of each month of this year, and the server finds a time zone that does the same. It is only used as long as nobody has chosen one. Apps on some devices know how late it is, but not the name of the place.

```json
{"device": "tablet-1", "rev": "120.sat180.sun0"}
```

- `device` is one of the `devices` of this person, or `null` for none. Those are the ones that have said that they count, and on which they are still signed in. `seen` is when they were last used. Their names are those in Jellyfin's dashboard, where an administrator can change them.
- `rev` is as above, and also another one with each device. So whoever changes the times keeps the device. With the limit the device goes as well.
- The `device` that is chosen stays there when they have signed out of it, though it is not among `devices` any more.

```json
{"more": 15, "order": "1798333200000-7"}
```

- `more` are minutes, and below 0 they are taken back, though never more than what was given. The last ones go first. Each new day begins without any.
- They count from now on. Whoever has watched more than they might by then, such as the end of an episode, does not pay for that with them, and `extra` is still only what was given. With what is taken back that is gone, too.
- **`order` is one of the app's own for each press**, of letters, digits and `-`. The same one counts once, so an app that got no answer sends it again. It may do so until the end of the next day: what was given yesterday does not count for today then.

Whoever is concerned hears of it at once, as below.

## What an app hears

Nobody has to ask again and again. When ten minutes are left, when one is, and when none is, the server sends Jellyfin's own message (`GeneralCommand`, `DisplayMessage`) to whatever this person watches with. Its `Arguments` have one more field, `"Everyfin": "time"`. An app with words of its own takes that as a sign to ask, and does not show the text. The same comes when an administrator gives them more or less for today, and when a change of their limit begins or ends their time. It also comes with every first limit, however long that is, and when there is none any more: to everything that they are signed in with, whether or not anything plays there. Only a day that begins without any time says nothing, as that is in the night.

When an administrator names another device, the old one and the new one get the same message with `"Everyfin": "away"`. An app with words of its own asks `about` then.

When the time is over:

| | |
| --- | --- |
| A player | gets Jellyfin's order to stop, and once more every ten seconds while it says that it goes on |
| `POST /Items/<id>/PlaybackInfo` | answers with `"ErrorCode": "NotAllowed"` and no file, as Jellyfin does |
| `POST /LiveStreams/Open`, and everything that is part of a film | is a 403 |
| What still goes out after ten seconds | is cut |

The address for downloads (`/Items/<id>/Download` and `/File`) is a 403 for films and episodes whenever somebody has a limit, and so are the copies that Everyfin takes along. An app that plays by that address plays nothing for them. On their one device both go out, at any time of the day. The app there also asks what a film can be converted to when their time is over, with `everyfinCopy=true` at the end of the address of `PlaybackInfo` and of the list of versions. Nothing of a film goes out by that.

## What counts

- Films, series, recordings and live TV, from one word of the player to the next. A pause costs nothing, two devices at once cost no more than one, and a player that says nothing for five minutes costs nothing since its last word.
- Whoever watches with somebody else after "Pick for us" pays for that, too, until they leave. Nothing longer is proposed than what everybody has left. When their time is over all the same, the film goes on, because it is that of whoever plays it.
- What no player tells of costs as much as the film in it lasts, however quickly it was loaded: a quarter of a file is a quarter of its film, and a converted piece says how long it is. Channels, and films that are converted into one file, cost the time in which they go out. The server waits 30 seconds for a player to say something first. So a film that is closed before its player has said a word costs what was loaded of it.
- That shares its time with other devices, too, as far as it can have been watched by then. What was loaded for later costs its time in any case.
- What a player tells of hides only what goes to the same device, or to one that nobody knows.
- What their one device has counted without the server costs the time of the day on which it was watched.
- Music, audiobooks and books cost nothing, and go on when the time is over.

Whose a film is that goes out without a sign-in is found out by `Viewers` in [Frame](../Frame/Viewers.cs). It is refused only when everybody it could be is out of time.

**Not covered:** somebody without a limit who has the same internet address, when a film is opened by its bare address in another player. Behind a proxy that Jellyfin does not know, everybody has the same one. A film that somebody loads as one converted file without telling of it costs only as long as that takes. What goes out as a file when somebody gets their first limit is not cut, only told to stop. For as long as an episode may finish, an app that does not say which device it is can have that episode by its address, too. A channel that is cut keeps its tuner until the app closes it (`/LiveStreams/Close`), as without a limit. Jellyfin only counts how many have it open, so closing it for an app that then does so itself would take it from somebody else.

## Its files

| | |
| --- | --- |
| `Allowance` | The rules for one person: what is left, what may finish, and what they are told. It knows nothing of Jellyfin and is given the time |
| `LastMinutes` | When they have watched lately, so that no moment costs twice, and what is given back when a player was switched off |
| `Gifts` | What was given for one day alone, and from when on it counts |
| `Away` | What their devices have counted without the server, by the day and by the name of that count |
| `AwayDevices` | Which devices can count by themselves, noted in `limits-devices.json` beside the other |
| `Days` | When a day begins, and which is the next with any time |
| `LimitsSettings` | How long each of them may watch on which day, and the one device |
| `Zones` | A time zone by what a device knows of its own |
| `Keeper` | Looks every second, counts, tells players to stop, and notes in `data/everyfin/people/<id>/limits.json` once a minute what somebody has watched for certain |
| `Children` | Who can have a limit |
