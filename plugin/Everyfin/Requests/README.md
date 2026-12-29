# Requests

People request films and series with [Seerr](https://seerr.dev), which an administrator connects once on the page of the plugin. An app asks the server what it would ask Seerr, and gets Seerr's own answer without what is nobody's business. It holds no address, no key and no sign-in of Seerr. With this Jellyfin, Seerr has to be 3.3 or newer to say who somebody is. With Plex or Emby an administrator matches the accounts.

## On the page in the dashboard

Until an address is saved the line says "Not connected." Only administrators can use these two addresses. Both take `address`, `key` and `without` (the IDs of people left out). An empty key uses the saved one only at the saved address. The plugin follows no redirects.

- **Test the connection** sends `POST /everyfin/api/settings/requests/test`. It tries the fields without saving or disturbing the connection in use. Beside the button stands the [answer](../../examples/settings/test-requests.json) with the version and how many people Seerr knows, or the same `problem` as when saving. Only the test asks for the version. If Seerr cannot give them, the connection can still work.
- **Save** sends `POST /everyfin/api/settings/requests`. Leaving both fields empty turns requests off. Who is left out can change even while the saved Seerr is away. If a new connection is refused, the old settings stay, the page repeats the reason just above Save and the log gets one warning without the key or address.

### If Seerr uses Plex or Emby

Test and Save say which it uses. The page also tests a saved connection of this kind on opening, to show the accounts as they are now. The [test answer](../../examples/settings/test-plex.json) has `details` for administrators alone.

- `users` comes from every page of `GET user`. Each choice shows the name and e-mail address. A Plex or Seerr username or the part before @ counts for a suggestion, ignoring case, only if exactly one account matches.
- `matching` holds the address that answered, `kind` (1 for Plex, 3 for Emby) and the saved `choices`. The [page sends](../../examples/settings/save-plex.json) the Jellyfin ID of each person with the chosen Seerr `account` or `null` for Nobody. Someone with no choice yet can have a suggestion. Only Save makes it count. People who share a choice share their limits and see each other's requests.
- The plugin keeps just the Seerr number and creation time for each match. A different address or kind starts with no matches. The page marks an account that has gone, even when someone new has its number. Only a new choice can replace it.
- Entering a new key or testing the same address and kind again keeps the choices on the page. Save stops the old connection, including changes waiting for an account check and answers waiting for the library. If a tested connection goes away, times out or returns a 5xx error, Save keeps the choices for it. A refused key, a change of kind since the test or a different Jellyfin leaves the previous settings in place. The page says why.
- Before a question or a change, the plugin asks for the kind and `GET user/<number>` together. It checks the number and creation time and takes today's rights. It repeats both checks before retrying a change after a refused token. The answer to `auth/me` must name the same account by both number and creation time too. A missing or changed account gives `unknown_there`. No account is ever created.

## For whom

In [`about`](../../examples/about/with-requests.json), without asking Seerr:

| `on` | `state` | |
| --- | --- | --- |
| `true` | `on` | It is there for this person |
| `false` | `off` | Nobody has connected Seerr here. An app may connect it by itself |
| `false` | `not_for_you` | An administrator has left them out, or Jellyfin has an age limit for them. An app does not connect it either |
| `true` | `not_for_you` | The same for an administrator, who is told what is turned on |

`GET /everyfin/api/requests/1` asks Seerr as well, and is always a 200 with a `state`. Only with this Jellyfin can somebody new be added with that. Seerr has to let new people in by themselves. "Enable New Jellyfin Sign-In" and "Enable Jellyfin Sign-In" have to be on there.

| `state` | |
| --- | --- |
| `on`, `off`, `not_for_you` | As above |
| `unknown_there` | Seerr does not know them and does not let them in, or they have no match that still fits |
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
- **Who asked for something is only there for whoever may see that in Seerr.** They get the name, and whoever decides gets the e-mail address as well, both as Seerr has them. Everybody else sees the requests of others without `requestedBy`, because their state and seasons say how a title stands. Requests of others that were declined are not there at all.
- Rights are those that Seerr has for this person at that moment, and it is Seerr that says no.

### What belongs to this library

When Seerr uses Plex or Emby, `settings/public` still says `mediaServerType: 2` to an app, because it connects through Jellyfin. `auth/me` has only the number and rights. `requestedBy` is the same as with a Seerr of this Jellyfin, except that whoever may not see the requests of others gets only the number with their own: several people can share an account there, and its name is then not theirs.

For Plex and Emby the first check of a matched person's state starts a library read. Only the first read can hold up a page. A library change marks the result as old. Once a minute has passed since the read ended, the next question starts a fresh read alongside the last complete result. The same goes for a change during a read or a failed read. A failure is logged once. Until the first successful read nothing is known to be here, and a request accepted by Seerr still succeeds.

For cards, title pages and requests, the plugin finds films and series in Jellyfin by TMDB number. For a series it includes copies known only by the same TVDB number. Each item counts once and a different TMDB number rules it out. It supplies the local ID even when Seerr has no `mediaInfo`. A [film which arrived only there](../../examples/requests/plex-film.json) has no local ID. Its request stays approved here until Jellyfin has it.

- As in [Seerr 3.5.2's Jellyfin scanner](https://github.com/seerr-team/seerr/blob/v3.5.2/server/lib/scanners/jellyfin/index.ts), video wider than 2,000 pixels counts as 4K when `movie4kEnabled` or `series4kEnabled` is set for that kind of title. Otherwise every copy counts as ordinary. Each quality has its own status and Jellyfin ID, also for versions in one folder. Parts of a film count as one copy. The app can open a series even when only part of it is here in 4K and the card shows an ordinary request on its way. Virtual items and disc placeholders never count.
- A title blocked by Seerr stays blocked. For Plex and Emby, `media` and `mediaInfo` also keep Seerr's own `status` and `status4k` as `seerrStatus` and `seerrStatus4k`. The app uses these when declining a film request so Seerr keeps its availability or block. Without them the app uses the usual status.
- A season is available when the episodes here cover the count that TMDB gives in this answer. With fewer it is partly available. Without a count, it takes both a playable episode here and an available season in Seerr to say it is available. Without any episodes here it is absent. A series follows its seasons, leaving out specials.
- A finished request stays finished if the film or at least one episode of every requested season has arrived in that quality. Otherwise it shows as approved. In the [example](../../examples/requests/plex-series.json) the first season is here in ordinary quality and some of the second in 4K. The 4K request for the second season has arrived, although the series is incomplete.

### Pictures

`GET /everyfin/api/requests/1/picture/<size>/<file>` has a picture from TMDB, by the name that `posterPath`, `backdropPath`, `profilePath` and the like have. The sizes are `w185`, `w342`, `w500`, `w780` and `w1280`. It wants the sign-in like everything else, and may be kept for a year.

## Refusals

| Status | Content | Means |
| --- | --- | --- |
| 404 | `state` is `off` | Seerr is no longer connected here. An app asks `about` again |
| 403 | `state` is `not_for_you` or `unknown_there` | As above |
| 424 | `state` is `unreachable` | As above. Asking again within 15 seconds changes nothing |
| 424 | `state` is `failed` | Seerr answers, but could not do this one thing. It says so for a title that TMDB does not know |
| any other | `message` or `error` | Seerr's own answer with its own status, also a 202 when there was nothing left to request. Only its 401 is a 403 here, because an app takes a 401 for the end of its sign-in to Jellyfin |

All of it has examples in [plugin/examples/requests](../../examples/requests): [states.json](../../examples/requests/states.json) has the status of each state, and every other file a question, its status and its answer. The recorded answers are from Seerr 3.5.2 with long lists cut short. The example with two qualities uses a test library and a pretended Seerr. The plugin tests check both kinds of example.
