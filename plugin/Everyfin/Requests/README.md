# Requests

People request films and series with [Seerr](https://seerr.dev), which an administrator connects once on the page of the plugin. An app asks the server what it would ask Seerr, and gets Seerr's own answer without what is nobody's business. It holds no address, no key and no sign-in of Seerr. Seerr has to be 3.3 or newer, because older ones cannot say who somebody from Jellyfin is.

## On the page in the dashboard

Until an address is saved the line says "Not connected." Only administrators can use these two addresses. Both take `address`, `key` and `without` (the IDs of people left out). An empty key uses the saved one only at the saved address. The plugin follows no redirects.

- **Test the connection** sends `POST /everyfin/api/settings/requests/test`. It tries the fields without saving or disturbing the connection in use. Beside the button stands the [answer](../../examples/settings/test-requests.json) with the version and how many people Seerr knows, or the same `problem` as when saving. Only the test asks for the version and the count. If Seerr cannot give them, the connection can still work.
- **Save** sends `POST /everyfin/api/settings/requests`. Leaving both fields empty turns requests off. Who is left out can change even while the saved Seerr is away. If a new connection is refused, the old settings stay, the page repeats the reason just above Save and the log gets one warning without the key or address.

## For whom

In [`about`](../../examples/about/with-requests.json), without asking Seerr:

| `on` | `state` | |
| --- | --- | --- |
| `true` | `on` | It is there for this person |
| `false` | `off` | Nobody has connected Seerr here. An app may connect it by itself |
| `false` | `not_for_you` | An administrator has left them out, or Jellyfin has an age limit for them. An app does not connect it either |
| `true` | `not_for_you` | The same for an administrator, who is told what is turned on |

`GET /everyfin/api/requests/1` asks Seerr as well, and is always a 200 with a `state`. Somebody who is new to Seerr is added to it with that, if Seerr lets new people in by themselves: "Enable New Jellyfin Sign-In" and "Enable Jellyfin Sign-In" have to be on there.

| `state` | |
| --- | --- |
| `on`, `off`, `not_for_you` | As above |
| `unknown_there` | Seerr does not know them and does not let them in. An administrator adds them there |
| `unreachable` | Seerr does not answer, or not as it should, or it could not add this person. The page says why |

## What can be asked

`/everyfin/api/requests/1/api/v1/…`, and then as in Seerr's own API. Everything else is a 404 without a content.

| Question | Leaves out |
| --- | --- |
| `GET settings/public`, `settings/discover` | How people sign in there, and what only its own page needs |
| `GET auth/me` | All but `id`, `displayName`, `jellyfinUserId` and `permissions` |
| `GET user/<id>/settings/main` | All but `locale`, which is only there when somebody has chosen one |
| `GET user/<id>/quota` | |
| `GET user/<id>/requests`, `request` | See below |
| `GET request/count` | |
| `GET search`, `discover/trending`, `discover/movies`, `discover/tv`, each of the two with `/upcoming`, `/genre/<id>`, and `/studio/<id>` or `/network/<id>` | See below |
| `GET movie/<id>`, `tv/<id>`, `collection/<id>`, `person/<id>`, the first two with `/recommendations`, the last with `/combined_credits` | See below |
| `GET genres/movie`, `genres/tv` | |
| `GET service/sonarr/lookup/<id>` | All but `tvdbId`, `title`, `year` and `overview` |
| `POST request`, `PUT request/<id>` | Of what is sent, only `mediaType`, `mediaId`, `is4k`, `seasons` and `tvdbId` get to Seerr |
| `POST request/<id>/approve`, `/decline`, `/retry`, `DELETE request/<id>` | |

- Of the parameters these get there: `language`, `page`, `query`, `genre`, `keywords`, `watchRegion`, `watchProviders`, `take`, `skip`, `filter`, `sort`.
- What comes from TMDB is as it was. `mediaInfo` and `media` lose the addresses, names and numbers of Radarr, Sonarr and Jellyfin's page, and problems that people have reported. The IDs of titles in Jellyfin stay.
- **Who asked for something is only there for whoever may see that in Seerr.** Everybody else sees the requests of others without `requestedBy`, because their state and seasons say how a title stands. Requests of others that were declined are not there at all.
- Rights are those that Seerr has for this person at that moment, and it is Seerr that says no.

`GET /everyfin/api/requests/1/picture/<size>/<file>` has a picture from TMDB, by the name that `posterPath`, `backdropPath`, `profilePath` and the like have. The sizes are `w185`, `w342`, `w500`, `w780` and `w1280`. It wants the sign-in like everything else, and may be kept for a year.

## Refusals

| Status | Content | Means |
| --- | --- | --- |
| 404 | `state` is `off` | Seerr is no longer connected here. An app asks `about` again |
| 403 | `state` is `not_for_you` or `unknown_there` | As above |
| 424 | `state` is `unreachable` | As above. Asking again within 15 seconds changes nothing |
| 424 | `state` is `failed` | Seerr answers, but could not do this one thing. It says so for a title that TMDB does not know |
| any other | `message` or `error` | Seerr's own answer with its own status, also a 202 when there was nothing left to request. Only its 401 is a 403 here, because an app takes a 401 for the end of its sign-in to Jellyfin |

All of it has examples in [plugin/examples/requests](../../examples/requests): [states.json](../../examples/requests/states.json) has the status of each state, and every other file a question, its status and its answer. The answers are from Seerr 3.5.2 with long lists cut short, and the tests of the plugin make each from what Seerr itself said.
