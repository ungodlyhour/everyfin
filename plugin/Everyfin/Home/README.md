# Home in one request

`GET /everyfin/api/home/1` gives the signed-in person [their first rows](../../examples/home/rows.json).
An app can ask at start without waiting for `about`. A server without this version answers 404.
The flag `allLibraries` tells a client it can use this list without also reading `/UserViews`. Earlier plugins returned only film, series and live TV libraries.

An empty home is a success with an empty `rows` list. The same answer includes film, series, live TV, music, collection, playlist and mixed `libraries` for the bar,
in the order of `/UserViews`. Each has just `id`, `name` and `collectionType`. Leaving a library out of
the latest rows does not hide its place in the bar. Older answers without this field need `/UserViews`.

Keep the [order](../../examples/home/order.json) of the person's Jellyfin Home slots and libraries.
The first occurrence wins. Each `kind` names a translation in the app. Leave out unknown kinds.
Empty rows, hidden items and libraries outside the person's access stay out.
Continue watching and Next up also leave out libraries excluded from new titles.
A grouped view takes its new titles from the accessible folders in the group.

- `continue_watching` has unfinished films and episodes, most recently played first.
  On Jellyfin 12, use the position and length of the most recently watched unfinished cut.
  Two positions give one card with the main title ID. Jellyfin 10.11 keeps one position per film.
  See the [two server examples](../../examples/home/grouped.json).
- `on_now` has programmes on air if the person has access to live TV.
- `next_up` asks Jellyfin for one episode of each of at most twenty series in the last hundred watched episodes.
  This bounds the work even when every series has ended. This row and Continue watching honour removals.
  `?nextUpDays=30` leaves out series nobody has watched for longer, and `&rewatching=true` has what comes next
  for people who watch a series again. Earlier plugins ignore both.
- `latest_in` supplies `library` for the heading, newest additions first. It respects the person's exclusions
  and option to hide watched items. Episodes of the same series share a card with the number of new episodes in the batch.

Each row holds up to twenty cards. Use `id`, `type` (Movie, Episode or Program) and `name`.
Other fields are optional. The heading uses the series and episode numbers, year, running time, ratings,
picture dimensions, up to 200 characters of the summary and, for programmes, times, `channelId` and `channelName` when visible.
The user's mark gives position and watched state. Ask Jellyfin for the pictures at display size with the
supplied tags (`primary`, `thumb`, `backdrop`, `seriesPrimary` and the person's `face`). A parent backdrop
uses `parentBackdropItemId`, and the wide picture of an episode's series `parentThumbItemId` with
`parentThumbImageTag`. A grouped card opens `seriesId` when the person can see the series, even
when there is no series poster. Play uses the episode's `id`. Read the full title and position when it opens.

The plugin stores no extra settings for this answer. The client's pinned and merged rows and the six places
of the simple page are separate.
