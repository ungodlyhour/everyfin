# Downloads made overnight

What it does for people is in [the README of the plugin](../../README.md#downloads-made-overnight), how it is built in [docs/design.md](../../../docs/design.md#downloads-beforehand).

An app orders a film in another quality, and the server makes it while nobody watches, in the hours that an administrator allows. Then it is a file like any other. Only a picture that has to be converted is worth an order: everything else comes at once as it always has.

## For whom

In [`about`](../../examples/about/with-downloads.json):

| `on` | `state` | |
| --- | --- | --- |
| `true` | `on` | It is there for this person |
| `false` | `off` | It is turned off. Nothing else is there then |
| `false` | `not_for_you` | They lack one of the rights to download, to repackage and to convert video in Jellyfin, or they have a [limit of time](../Limits/README.md#films-on-the-way) and this is not the one device on which they can |
| `true` | `not_for_you` | The same for an administrator, who is told what is turned on |

- `from`, `to` and `zone` are the hours in which films are made, such as `01:00`, `07:00` and `Europe/Berlin`. When both times are the same, that is always.
- `codecs` are those that this server makes a picture in: `h264`, `hevc` and `av1`, as far as Jellyfin is set to and can.

## What can be asked

Below `/everyfin/api/downloads/1/`. Everything belongs to the person and the device that ask, by their sign-in to Jellyfin. No other device of theirs and nobody else sees it.

| Question | Answer |
| --- | --- |
| `POST forecast` | [What would come](../../examples/downloads/forecast.json) of an order, which stays none |
| `POST orders` | [The order](../../examples/downloads/ordered.json). Who asks for the same again gets the same one, so it can be sent once more when no answer came |
| `GET orders` | [All of them](../../examples/downloads/waiting.json), the first one first |
| `DELETE orders/<id>` | Those that are left. For when the device has the film, or nobody wants it any more. One that is not there is no fault |
| `GET orders/<id>/file` | The film, an MP4. With `Range` and `If-Range` it goes on where it was broken off. A film that was made anew has another `ETag`. With `?edition=<edition>` only the one that `orders` tells of comes |

An order says what a film is to become, and never how:

| Field | |
| --- | --- |
| `source` | The version of the title: the `Id` of its `MediaSource` |
| `codec` | One of `codecs` |
| `bitrate` | The most bits a second, of the picture and the sound together |
| `width`, `height` | How large the picture is at most. `null` for as large as it is |
| `sound` | The `Index` of its track. `null` for the one that Jellyfin plays by itself |
| `soundCodecs`, `channels` | What the device plays in an MP4. Such sound stays as it is, if there are enough bits for it. Any other becomes AAC |

The answer says what comes of that, as Jellyfin decides it for a film that is converted at once: `codec`, `width`, `height`, `bitrate` and `size`. With few bits a picture can be smaller than it was asked for. The size is a guess that is seldom too small, and exact once the film is made. `progress` is in percent. `readyAt` is when the film should be ready. It moves when somebody watches in these hours, and is `null` when nothing is to be made.

What is [made](../../examples/downloads/made.json) has an `edition`. When the server loses a film that nobody has fetched yet, it makes it anew for the same order, and that is another edition. A part of the one before does not go with it, even if both are equally long. So an app says with each question for the file which one it means, and throws away what it has when that is gone.

## How it stands

| `state` | `POST` | `GET orders/<id>/file` | |
| --- | --- | --- | --- |
| `waiting` | 200 | 409 | For its turn, for the hours, for a quiet moment, or for Jellyfin to look at a file that was replaced |
| `making` | 200 | 409 | |
| `made` | 200 | 200, 206 | It waits 14 days for its device. Then the order is gone. The file of an `edition` that is gone is a 409: an app asks for its orders again |
| `no_room` | 200 | 409 | There is not enough of it, on the disk or by what an administrator allows. It goes on by itself |
| `failed` | | 409 | Twice. The log of the server says why. The same order again has it tried again |
| `changed` | | 409 | The file is another one than when it was ordered. An app orders it anew, as the tracks may have other numbers |
| `gone` | 403 | 403 | The title is not there, or not for this person |
| `not_for_you` | 403 | 403 | They lack a right, or with sound that changes the one to convert that, or they have a limit of time and this is not their one device |
| `impossible` | 400 | | The server does not make that codec, cannot make it of this file, or not in so few bits. 192,000 a second are always enough |
| `too_many` | 403 | | Somebody has 500 orders |
| `unknown` | | 404 | There is no such order, or none of this device |
| `off` | 404 | 404 | An app asks `about` again |

Every question looks anew at rights and files. Somebody who loses a right keeps the order, and gets the film when they have it again. An order without a film ends after 30 days.

[states.json](../../examples/downloads/states.json) has the status of each question in each of these states, and every other file there a question with its answer.

## Its files

| | |
| --- | --- |
| `Versions` | What Jellyfin says about a file, and who may have it |
| `Lines` | Has Jellyfin say what it would make of a wish, and write the lines for its ffmpeg |
| `Recipe` | A wish, and what the server makes of it. Two with the same recipe share a film |
| `Orders` | Who has ordered what, and whose turn it is. It notes films in `data/everyfin/downloads.json`, and orders with each person |
| `Conversion` | Makes one film after the other, as `Work` for the `Workshop` |
| `Ffmpeg`, `Pieces`, `Mp4` | Run it, know which of its pieces are whole, and look whether a file is there to its end |
| `Stock` | How much room films take, in `everyfin/downloads` of Jellyfin's cache, and what goes |
| `Hours` | When films may be made |
