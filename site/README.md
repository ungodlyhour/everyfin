# What is on everyfin.org

`public` has the files as they are. `infra` puts them online. Nothing there comes from anybody else, sets a cookie or sends anything, and `_headers` has browsers see to that. Only `cast` takes one thing from elsewhere, the player of Google, and has rules of its own for that.

- `index.html`, at `/`: the start page. `page.js` turns the arrow keys into a remote, lights the room and puts the device of the visitor first. Without it everything can still be read. The page names no version, and its downloads always lead to the newest release.
- `privacy.html`, at `/privacy`: what the app does with what it knows about people. The app and the shops lead there, so it has to stay, and what it says has to be true for every version that people may still have. Whatever makes the app ask another place changes this page too, and its date.
- `support.html`, at `/support`: where to write to, and what helps most often. The shops lead there. Both pages name `hello@everyfin.org`.
- `404.html`: what stands at an address that does not exist.
- `in.html`, at `/in`: where the QR code of a TV leads. A phone with the app never sees it. Any other goes on to the page of its own server at once.
- `.well-known/assetlinks.json`: tells Android that the app may open that address by itself. It has the fingerprint of the key that every release is signed with.
- `cast`, at `/cast/`: what a Chromecast shows when the app sends something there. A person who opens it in a browser sees only that it is ready. The address is registered with Google, so it has to stay. `docs/design.md` says how it works, and `tool/test_cast_page.sh` tries it with a server. `package.json` beside `public` only tells Node.js how to read its files, and is not put online.

`tool/test_site.sh` tries the pages. The QR codes of the app lead here (`doorstepAddress`), so versions that are out need the last two files for good. Android looks for `assetlinks.json` when the app is installed.

To see them as Cloudflare hands them out, copy `public` and `_headers` into one empty folder and run `npx wrangler dev --assets <folder>`. That needs no account, and leaves out only `404.html`.

## Pictures

- `img/screens` has pictures of the app itself, signed in to a small server with open films. Its channels, programmes and people are invented. `index.html` says at its end who made what is in them, so another picture may need another line there.
- `img/rooms` was made in Blender out of plain shapes and calculated surfaces, with nothing from any collection. By night the picture of the app on the screen is the only light in the room, so another picture of the TV or the phone needs a new room too. The files for Blender are not here, because they are of no use without those pictures in full size.
- `films` has three short films for the reviewers of the shops, linked in the forms and nowhere here: asking for a film, music and a download that go on when the app is left. They play in Chrome. Safari wants pieces of a file, which Cloudflare does not hand out for these.
- Every picture is there as AVIF, with ten bits so that the dark does not fall into steps, and as WebP for browsers without that.
- Browsers keep pictures for a week and fonts for a year. So one that changes gets a new name.
- `icon.svg` comes from `tool/make_icons.py`.
- `fonts` has only the letters that the page needs, taken from Figtree and Atkinson Hyperlegible Next. A letter that is missing comes from another typeface.
