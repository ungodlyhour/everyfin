# The meeting point

`https://meet.everyfin.org` is where a device that shows a QR code and the phone that has read it find each other when the phone cannot reach the device directly. `worker.js` runs at Cloudflare, and `infra` puts it there.

- The device waits with a WebSocket at `/<name>`. The phone, or our page `https://everyfin.org/in`, sends a letter there with `POST`. The device gets `{"id", "letter"}` and says `{"id", "isRead"}`, with a `letter` of its own where it has something to say to that. The answer to the phone is this letter, or 204 once the device has read it, and 404 when nobody waits there or it could not be read.
- The name is made from the key in the QR code and says nothing about it. The letter is sealed with that key (`packages/core/lib/src/accounts/letter_key.dart`), so this place knows only that two devices have met, and the internet address of each while they are there.
- First the two make up a number that both of them show (`packages/core/lib/src/accounts/entry_pair.dart`), so that somebody can see that it is these two. Not even this place could make two different devices show the same one.
- Whoever has read the code knows the name too. So a name belongs to the device that waits there for as long as it answers, and anybody else gets 409. Only the place of one that says nothing for 3 seconds is given to the next that comes.
- Nothing is kept: no letter, no name, no address, and there is no log of them. All that is written down is when to end the line of a device that waits for longer than an hour.
- A letter has at most 16 kB, and nobody can ask more than 60 times a minute.

To try it: `npm install miniflare@4` in an empty folder outside of the repository, then `MINIFLARE=<that folder> node meet/test.mjs`.
