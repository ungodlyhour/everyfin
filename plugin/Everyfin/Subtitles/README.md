# Subtitles without waiting

What it does for people is in [the README of the plugin](../../README.md#subtitles-without-waiting), how it is built in [docs/design.md](../../../docs/design.md#subtitles-beforehand).

## What an app asks

Nothing. It asks Jellyfin for subtitles as it always has, and gets them sooner. `GET /everyfin/api/about` says whether it is on, with no other field ([example](../../examples/about/with-subtitles.json)):

```json
{"subtitles": {"on": true, "v": [1]}}
```

`true` means that the server gets to it in time, not that a certain title is ready.

## Its files

| | |
| --- | --- |
| `Titles` | What people are likely to watch soon, asked of Jellyfin |
| `Preparation` | Takes one after the other, as `Work` for the `Workshop` |
| `NextEpisode` | The same for the next episode alone, while somebody watches the one before it |
| `Trickle` | Has the ffmpeg of that stand still most of the time, and while the film that somebody watches needs the disk |
| `Extraction` | Has Jellyfin take the subtitles and fonts out of one file, ends that, and works around what goes wrong there |
| `Report` | What ffmpeg says about how it went, so that only what was read to its end counts |
| `Shelf` | What is ready, how much room it takes, and what goes when there is no more. It notes that in `data/everyfin/subtitles.json` |

The subtitles lie in Jellyfin's own `data/subtitles`, and the fonts in `data/attachments`, where it looks for them when somebody asks.
