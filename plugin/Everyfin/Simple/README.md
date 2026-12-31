# The simple home page

[About](../../examples/about/simple.json) offers `simple` version 1. Here `on` means the feature is available. Its `enabled` says whether the person signed in has their simple page turned on. A person whose page is off can still arrange it. Without this offer the app has nothing to ask.

All addresses below start with `/everyfin/api/simple/1/`. Use a Jellyfin account ID for `{id}`. Only that person and those who [may look after them](../Care/README.md) may read or edit the page. Each request checks the accounts again. A refusal and a missing account both give an empty 404.

## Six places

`GET {id}` gives the page. It starts [empty](../../examples/simple/empty.json), with subtitles off. `places` always has six entries, in order. An empty place is `null`. A filled one has the title ID or `"carry"`, the time `at` in UTC, any `words` and the revision `stamp` when this place was filled.

A note that cannot be read or safely set aside leaves `enabled` false in `about`. Reading or changing the page and marking a place opened return HTTP 423 with `{"state":"try_again"}`. The plugin tries the file again on the next request. A broken note that was safely set aside leaves a new empty page.

- [The person](../../examples/simple/owner.json) also gets `from` (the name, or null for their own choice), `opened`, `start` (the ID to look up), `version` (see below) and `programme` (what is on a channel now, when known). Ask Jellyfin for all the distinct title, start and programme IDs in one `GET /Items`. Keep a film when watched. For a series the server asks Next up including unfinished episodes, then tries the first ordinary episode before specials. Carry on takes the latest unfinished video, passing over excluded libraries and every title or series left out of Continue watching. A missing start leaves an empty place. Carry on with nothing unfinished still has its name and opens Everything else.
- [A helper or administrator](../../examples/simple/helper.json) gets the same six places without these five fields. Carry on stays just that. Ask for their titles with the helper's own sign-in and `enableUserData=false`. A title gone or hidden from either person leaves a blank in its original place.

On Jellyfin 12, `start` names the main film or episode even when another version was played last. In that case [`version`](../../examples/simple/start.json) gives the file ID, position and length in ticks and whether it was watched. Use these together when starting it. Leave the file ID out of the question for titles. Otherwise, and always on 10.11, `version` is null and the item's own progress counts.

The app can show the six places straight away. Before showing any kept titles it checks their IDs together with Jellyfin, with images and user data off. Keep the place blank if either the title or its start has gone. Only the same account with the same viewing restrictions may use that copy.

`PUT {id}` takes one change with the `rev` just read. The answer is the page with its new revision. An old revision gives 409 with the current page for this caller. Show it before another change. A malformed choice gives 400.

| Change | Body |
| --- | --- |
| Turn it on | `{"rev":2,"on":true}` |
| Subtitles, one of `off`, `on` or `large` | `{"rev":3,"subtitles":"large"}` |
| [Put a title in a place](../../examples/simple/put.json) | `{"rev":4,"number":1,"title":"dced0000000000000000000000000001","words":"For Sunday"}` |
| Follow what the person last left unfinished | `{"rev":5,"number":2,"title":"carry"}` |
| Clear it | `{"rev":6,"number":2,"title":"empty"}` |

Numbers run from 1 to 6. The optional words on a filled place are plain text, at most 200 Unicode characters. Display them as text. A title must exist and both people must be able to see it. A missing, unsupported or restricted title gives [`{"state":"not_visible"}`](../../examples/simple/not_visible.json) with 200 and changes nothing. The app can say "Rose cannot see this film".

Turning on a page at revision zero puts Carry on in the first place. Later changes of the switch leave the places alone.

Only the person can ask for `GET {id}/picture/{number}/{stamp}`. It gives the helper's profile picture while the message in that place is new, or 404. The app uses the initial if there is no picture.

Only the person sends `POST {id}/opened` with `{"number":1,"stamp":1}`. This clears the new message for that filling of the place. It returns the page, also when repeated. A replacement gets 409 with the newer page. Opening changes neither `rev` nor what a helper sees.

The plugin keeps one note per account. The usual clean-up after an account is deleted removes its note. Removing the plugin or choosing "Delete what Everyfin keeps" removes them all.

## The person's screen

Jellyfin sends `GeneralCommand` with `Name` set to `DisplayMessage` over the person's existing Everyfin sockets. These are silent. Read `Arguments.Everyfin`.

- `simple` means the page changed. Read it again when it is safe to do so, also after a lost connection.
- `simple-switch` also asks the app to refresh `about`.
- `simple-ready` asks whether this app is in front. Only then send `POST ready/{request}` using `Arguments.Request`, without a body. One app of that person gets [`{"state":"ready","title":"dced0000000000000000000000000002"}`](../../examples/simple/ready.json). The ID is exactly the helper's choice, even for a series. Other tabs, late answers and unrelated devices get 404.

The answering app starts that title as if the person had pressed a place. `GET start/{title}` [resolves the choice](../../examples/simple/start.json) for the signed-in person only. Use the same question for the title and start IDs and the same version rules as for a place. An unavailable choice gives `not_visible`.

A helper sends `POST {id}/play` with `{"title":"dced0000000000000000000000000001"}`. The plugin checks the helper, both people's access to the title and the person's playback permission before asking their Everyfin screens and again on a claim. Books and pictures need no playback permission.

The helper hears [`sent`](../../examples/simple/sent.json) once an app claims it, [`away`](../../examples/simple/away.json) if none does within four seconds or [`not_visible`](../../examples/simple/not_visible.json) if the person cannot see or play it. No session, position or playing title comes back.
