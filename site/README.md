# What is on everyfin.org

`public` has the files as they are. `infra` puts them online. Nothing there comes from anybody else, sets a cookie or sends anything, and `_headers` has browsers see to that. Only `cast` takes one thing from elsewhere, the player of Google, and has rules of its own for that.

- `index.html`, at `/`: the start page. `page.js` turns the arrow keys into a remote, lights the room and puts the device of the visitor first. Without it everything can still be read. The page names no version, and its downloads always lead to the newest release.
- `live.js` and `live.css`: the app itself in the TV of the start page, from `try`. It starts with a press on "Try it here". Nothing of it is fetched for whoever only reads. Once a mouse or the keys come to the TV, or a finger taps it, `page.js` has the browser fetch in advance what the app begins with (`try/ahead.json`), but not where the browser speaks of data saver, mobile data or a slow line. `light.js` has the light of the room follow what the app shows.
- `privacy.html`, at `/privacy`: what the app does with what it knows about people. The app and the shops lead there, so it has to stay, and what it says has to be true for every version that people may still have. Whatever makes the app ask another place changes this page too, and its date.
- `support.html`, at `/support`: where to write to, and what helps most often. The shops lead there. Both pages name `hello@everyfin.org`.
- `404.html`: what stands at an address that does not exist.
- `copy.js`: gives the address of the plugin on the start page a button that copies it. Without it, one press on the address still marks all of it.
- `in.html`, at `/in`: where the QR code of a TV leads. Where the camera opens the app directly the browser never sees it. Otherwise the page goes straight on to the server. For a TV that knows no server yet it asks for the address, and sends that to the TV through the meeting point (folder `meet`), sealed. The TV answers with where the server lets it in, and the page goes on to that.
- `.well-known/assetlinks.json`: tells Android that the app may open that address by itself. It has the fingerprint of the key that every release is signed with.
- `.well-known/apple-app-site-association` names the team and app for iPhone and iPad. Only `/in` with something behind the `#` opens the app. The file has no extension. `_headers` gives it the type `application/json`.
- `cast`, at `/cast/`: what a Chromecast shows when the app sends something there. A person who opens it in a browser sees only that it is ready. The address is registered with Google, so it has to stay. `docs/design.md` says how it works, and `tool/test_cast_page.sh` tries it with a server. `package.json` beside `public` only tells Node.js how to read its files, and is not put online.
- `film`, at `/film/`: the film about Everyfin, 45 seconds, with what it says and shows as text. The start page shows this same page in two places. The link at its top leads there, and `film.js` opens it over the page instead. It fetches the page after all else, about 9 KB, so that a press plays at once in Safari too. The button that closes it is in the start page, so it is there before the film is. Between the rooms and what the app does the film is a part of the start page, in a frame that the browser fetches when somebody comes near. Nothing of the film itself is fetched before a press. See below.
- `try`, at `/try/`: the web app to try out, with a server that is only pretended inside of the page. The folder is made and not in git, see below.

`tool/test_site.sh` tries the pages. The QR codes of the app lead here (`doorstepAddress`), so keep `/in` and both files in `.well-known` for versions that are out. Put them online before the app goes out. Android looks for `assetlinks.json` at installation. [Apple checks the association](https://developer.apple.com/documentation/technotes/tn3155-debugging-universal-links) when someone installs or updates the app and can cache its answer. Check that `https://everyfin.org/.well-known/apple-app-site-association` returns 200 with JSON and no redirect.

To see them as Cloudflare hands them out, copy `public` and `_headers` into one empty folder and run `npx wrangler dev --assets <folder>`. That needs no account, and leaves out only `404.html`.

## The app to try out

`site/try` has what the pretended server knows: its code in `server`, the titles, people and channels in `library.json`, and what there is to see and hear in `pictures`, `previews` and `play`. The web app goes with it into `public/try`:

```sh
tool/setup.sh web && tool/build_web.sh   # The app itself, as for everybody else
tool/build_try.py                        # Puts both together
tool/test_try.sh                         # Goes through it in a browser, by itself and in the TV of the start page
node tool/try_page/site.mjs site/public 8080 0.0.0.0   # Hands out the site as Cloudflare does, for looking at it
```

- `made-of.json` in there has a checksum of all the files that it was made of, and one of all the files that it has. `infra/domain/site.tf` counts them again, and refuses to put the site online when the folder is missing, not whole, or made of anything else. `tool/build_try.py --check` says the same without it. So whoever changes the app builds this anew before the next time that the site goes online.
- `tool/record_try.py` makes `library.json`, `pictures`, `previews` and `play` from a private Jellyfin of one's own. Nothing about that server or its PC goes along, which `tool/test_site.sh` looks for. A change of a name or a text can also be made by hand.
- In the TV the app begins with what is on the picture there. `STARTS` in `live.js` has the addresses for that, which name titles of `library.json`. The pictures `tv-*` are of a window of 1280 by 720, and so is the app, so that it stands exactly where the picture was. A new picture needs the same size.
- What plays are the first seconds of recordings and parts of films that may be shared. `index.html` says at its end who made them, so another one needs a line there.
- Every piece of a film lasts three seconds, or a channel would stumble over it.

## The film

`site/public/film/play` has the film in pieces of four seconds, 1080 lines high (10 MB) and 720 lines high (5 MB) for phones and for whoever saves data. Cloudflare hands out only whole files, and without parts of files Safari plays no MP4 and Chrome cannot skip in one.

```sh
tool/cut_film.sh <film.mp4> <poster.jpg>   # Makes the pieces, their lists, and the pictures before and after the film
```

- Safari reads the list `film.m3u8` by itself. For all others `pieces.js` does, so nothing like hls.js is needed. It fetches 12 seconds ahead. The first piece is always a small one, so that the film begins in half the time, and on a slow line so are the others.
- Over the page all is black first, and then the film comes. Whoever waits longer than half a second sees the picture before the film, and that it is starting. The controls of the browser would lie over the first words of the film, so they come only once somebody moves the mouse, presses or taps. Whoever began it with a key has them at once.
- The rules of the start page let in no film at all, and stay that way. `/film/` has rules of its own.
- There is one film at a time. `film.js` in there tells the start page when it plays, and `film.js` of that page puts the other one back to how it was before its first press. Whoever has seen it to its end in one place finds its last picture and what leads on in the other.
- The frame below the rooms has its height from `style.css`, and `film.js` changes it only while the words of the film are open. Safari breaks off its way to the downloads when anything changes its height meanwhile.
- The app in the TV of the start page falls silent while the film plays, and the film when somebody goes back to the app. `live.js` listens for that.
- Its last picture has nothing on it: the controls go, and below it are the ways into the app, to the downloads and back to its beginning. The first of them says `try` to the start page, and `page.js` listens. From the page of the film by itself it leads to `/#try`, which starts the app too.
- Browsers keep the pieces for a week. A film that changes needs another folder than `play`.
- What it says stands on its page. The credit of the films in it is at the end of the start page.

## Pictures

- `img/screens` has pictures of the app itself, signed in to a small server with open films. Its channels, programmes and people are invented. `index.html` says at its end who made what is in them, so another picture may need another line there. `tv-pick-for-us` was drawn by the code of the app in a test, with a pretended server. It hangs in `living-room-night-film`, whose light is red and violet as Cosmos Laundromat is, so that film has to stay the one it suggests. It shows only films that Alex has not begun or seen in the other pictures, because the page says so of what it suggests.
- `img/rooms` was made in Blender out of plain shapes and calculated surfaces, with nothing from any collection. By night the picture of the app on the screen is the only light in the room, so another picture of the TV or the phone needs a new room too. The files for Blender are not here, because they are of no use without those pictures in full size.
- `films` has three short films for the reviewers of the shops, linked in the forms and nowhere here: asking for a film, music and a download that go on when the app is left. They play in Chrome. Safari wants pieces of a file, which Cloudflare does not hand out for these.
- Every picture is there as AVIF, with ten bits so that the dark does not fall into steps, and as WebP for browsers without that.
- Browsers keep pictures for a week and fonts for a year. So one that changes gets a new name.
- `icon.svg` comes from `tool/make_icons.py`.
- `fonts` has only the letters that the page needs, taken from Figtree and Atkinson Hyperlegible Next. A letter that is missing comes from another typeface.
