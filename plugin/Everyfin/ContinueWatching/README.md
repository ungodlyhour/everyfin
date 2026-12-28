# Continue watching and Next up

A person can leave a title out of both lists in every app. Jellyfin keeps their place and what they have watched. Open the title itself to go on with it.

## What an app asks

[About](../../examples/about/with-watching.json) offers `watching` version 1. Both addresses begin with `/everyfin/api/watching/1/` and need the sign-in of the person whose lists change. Neither takes a body.

| Question | Answer |
| --- | --- |
| `PUT removed/{title}` | [removed](../../examples/watching/removed.json) |
| `DELETE removed/{title}` | [restored](../../examples/watching/restored.json) |

Use the ID of a film, video or episode, or the ID of the series for all its episodes. Both answers include `changed`. It is true when the ID was added to the note or taken off it. Repeating the same question gives the same `state` with `changed` false. Offer Undo only after a PUT that changed the note. An API key, a title that is missing or out of reach, and anything else such as a whole season get 403. An administrator can turn this off on the dashboard. Then both addresses give 404 and Jellyfin shows its lists as usual.

Each person has a note of the IDs they have taken out. Playing any version of a film brings back all its versions. Playing an episode brings back that episode and its series. Other episodes taken out separately stay out. Playback changes the note at once. When the plugin writes the file it saves the latest note, including any changes made since on another device. This counts only for the person signed in on the player, also with "Pick for us". Deleting a title takes it off everybody's note.

## What other apps see

On Jellyfin 10.11 and 12 the plugin looks at `Items.GetResumeItems`, `Items.GetResumeItemsLegacy` and `TvShows.GetNextUp`. The library rows in Jellyfin Web and Android TV use `Items.GetItems` or `Items.GetItemsByUserIdLegacy`. These count only with `IsResumable` as the sole filter and `DatePlayed` descending as the first order. Other ways of browsing and requests for a single series or season go through unchanged.

Only for somebody with a note, the plugin asks Jellyfin for the list from the start through the page wanted, plus one title for each ID on the note. It leaves out the matches, subtracts their number from the count and then takes the page. This is still one request. The plugin never widens a page beyond 1,000 titles. For pages already beyond that it filters the page as it comes. A page can still be short at that limit or when one series accounts for several episodes.

The choice to show both lists in one row belongs to each app. Everyfin uses the same two lists and the dates of the last episodes watched.
