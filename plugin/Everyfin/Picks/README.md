# Pick for us

People who sit in front of one device get a film or a series that suits all of them. Each comes in with their own sign-in, which an app has for everybody on that device. Nobody can bring in somebody else, not even an administrator.

Everyfin has it as "Pick for us" ([how](../../../docs/design.md#picking-for-several-people)).

## What can be asked

`/everyfin/api/picks/1/…`, signed in as with everything. Each answer is a 200 with a `state` ([examples](../../examples/picks)):

| Question | By whom | Answer |
| --- | --- | --- |
| `POST` (nothing behind the 1) | The first one | `{"state": "ready", "id": "4c1d…", "people": 1}`: a round, with this person in it |
| `POST {id}/people` | Everybody who joins | The same, with `people` counted anew |
| `DELETE {id}/people` | Whoever leaves | The same. What was begun with them does not count for them any more |
| `GET {id}/titles?kind=film&minutes=120&from=0` | Anybody in it | Up to ten titles, and `next` |
| `POST {id}/play` with `{"title": "97a0…"}` | Whoever is signed in where it plays | What begins, and from then on it is played for all of them |

- `kind` is `film` or `series`. `minutes` is how long it may take at most, for a series its first episode. Without it any length will do.
- `next` is the `from` of the next question, and `null` when there is nothing more. The order stays as long as the people, `kind` and `minutes` do, so an app can fetch the next ten early, or ask for the same ones again. With other people or another length it begins at 0.
- **`titles` can be empty while `next` is not `null`.** Then 900 titles of a large library were looked at and nothing suited. An app can ask again.
- `gone`: there is no such round, or this person is not in it any more. A round ends half an hour after the last question, with the server, and with the account of anybody in it. An app opens another one with the people it has.

A title is

```json
{"id": "97a0…", "start": "97a0…", "versions": ["97a0…", "b41c…"], "why": {"genre": "Crime", "rating": 8.1}}
```

- `start` is what begins: the film itself, or the first episode of a series. If that file is too long and another version of it is not, `start` is that version, so an app shows its length and not that of `id`.
- `versions` are its files (`mediaSourceId`) that all of them may see and that are short enough. `start` is one of them. An app plays no other, and another one counts for nobody else.
- `why.genre` is one that all of them watch, and `null` when there is none. `why.rating` is that of the community, and may be `null`.
- Everything else an app asks of Jellyfin, by the IDs.

`play` answers `{"state": "ready", "start": "…", "versions": ["…"]}`, or `not_for_you` when the title does not suit all of them any more, or was not among those of this round.

## What suits

A film or a series that each of them may see, by their libraries, ages and tags, that has a poster, and that nobody has begun. Whoever has seen one version of a film has seen the film. A series counts as begun with any of its episodes. If somebody has a limit of time, nothing is longer than what they have left of the day. An app never hears who was the reason: neither who has seen something, nor whose limit counts.

All of that is asked of Jellyfin again for each title at the moment it goes out, and for the last time with `play`.

Among 300 of these, by chance, the best come first: by their rating, and by how much the genre is watched by the one who watches it least, in what each has seen last. Some chance is in there as well, so that not every evening begins with the same film.

## Watched for all

Once the title was seen to its end on the device that has asked for `play`, it counts as watched for the others, too. The end begins where Jellyfin has it (`MaxResumePct`, 90 % as a rule), measured by the version that was played. Jellyfin notes it for the one who plays it, as always. Nobody joins their session in Jellyfin, so nobody else can control it, and nothing else that is played there counts for them.

- Whoever stops in the middle can go on with it later. It still counts for all until twelve hours after `play`.
- Whoever leaves the round is not counted any more, also when the round itself is over by then and the answer is `gone`. When the one who plays it leaves, it counts for nobody else.
- It is over once another title or a version that is not among `versions` begins there, once somebody else plays there, and once it was seen. What comes before the film, such as a trailer, does not end it, as long as it is no longer than five minutes and begins within ten. The next episode is another title: an app that wants it to count for all needs another round.
- What an app keeps to itself ("Don't note what I watch") counts for nobody. Nor does a file whose length Jellyfin does not know, or an end without a place: Jellyfin takes both for seen, wherever somebody has stopped, and any film of less than five minutes as well.
- Whoever has a limit of time has it counted (`Together` in [Frame](../Frame/Together.cs)).

## Its files

| | |
| --- | --- |
| `Rounds`, `Round` | Who chooses together. Only in memory, 20 at most |
| `Titles` | What each may see and has not seen, and whether a title suits all of them, asked of Jellyfin |
| `Deck`, `Taste` | The order. They know nothing of Jellyfin |
| `Frame/Together`, `Frame/TimeLeft` | Who watches together, for whatever counts time, and how long something may be, from whatever limits it |
