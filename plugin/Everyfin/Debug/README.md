# Debug information

An administrator can ask for reports for an hour, a day or a week. The apps send them to the person's own Jellyfin. Nothing here sends a report on to anyone else.

## What an app does

Ask `GET /everyfin/api/about` as usual after the first page. Only a **fresh** [offer of debug version 1](../../examples/about/with-debug.json) with `on: true`, `until` and a positive `remainingMs` of at most a week starts collection. Show `until` (ISO 8601 with a time zone) in local time. Count the milliseconds from the start of the request using elapsed time, even if the clock is wrong. Another answer for the same period can shorten the time left. It cannot extend it. Keep the opaque `period` for this collection. `server` is the Jellyfin version for the report.

When an administrator starts, stops or deletes a collection, the plugin tells the open Everyfin and Everyfin video sessions of the people concerned. This is the message on Jellyfin's WebSocket.

```json
{"MessageType":"GeneralCommand","Data":{"Name":"DisplayMessage","Arguments":{"Everyfin":"debug"}}}
```

Ask `about` once on that signal. It carries no choice, name or deadline. Older apps find neither a header nor text and show nothing. Ask again after a break in the connection and on returning to the foreground. One request covers both when the connection reopens on return.

Without a line to the server, ask at startup and on returning to the foreground. This applies to the light app until it opens a line for Live TV, and to any Roku client without one. Never poll. The deadline runs locally, even offline. A batch after an early stop gets 404.

With no feature or no common version do nothing. When collection starts, show a short local message once and the end time in About, with a way to turn it off on this device. Keep that choice for the period, even offline, across restarts and after signing out and back in.

Send JSON to `POST /everyfin/api/debug/1/batch` with the same Jellyfin sign-in as for the offer, including its device ID. Only this person's own signed-in device may send. A device or person in the body has no effect.

```json
{
  "period": "e45cdbc5-21b9-486d-81b9-c9c82aeac124",
  "stream": "9da1cdae-ff2e-4090-947d-b7242d86df94",
  "number": 1,
  "text": "Everyfin on TV\\n"
}
```

- Make a new random UUID for `stream` each time the app starts collecting. Start at 1. Send in order, one at a time. Wait for [the receipt](../../examples/debug/accepted.json) before increasing the number. Retrying the same number is harmless, including after a restart of Jellyfin. Keep the latest journal entries in memory during a cut and give the count lost when it fills.
- Begin with the device and app details of the usual report. Include only journal entries from this sign-in, ending lines with a newline. Leave out background downloads and work shared between people. Keep late messages from a previous player with its own sign-in.
- With "Don't note what I watch" on, leave out all journal entries from that time and all private playback, including titles, positions and figures. This also applies to entries from before the offer. Never measure a rate across private playback.
- Remove passwords, PINs, sign-in keys, provider credentials and server addresses before sending. Leave searches out. Every ten seconds during video include position, buffered time, incoming bits per second, dropped pictures and delivery method. Count dropped pictures and measure incoming bits between two readings of the same playback outside private mode. Use a question mark for unknown figures, including the first reading.
- Send every 15 seconds and after an error. Skip the opening of a video. With no new lines or outstanding batch, send nothing. Keep each text within 200,000 UTF-16 units and the complete JSON within 256 KiB in UTF-8. `400` means the request is invalid. `200` with `{"state":"no_room"}` means the server could not keep it. Wait before trying again.
- To decline, stop locally at once and send just `{"period":"e45cdbc5-21b9-486d-81b9-c9c82aeac124","off":true}` to the same address. Retry this if offline. A later collection has another period.
- Stop at the deadline, on a new answer switching it off, at sign-out, when the person changes or on 401, 403 or 404 from either address. Check again before each send, including retries after waiting for an address. Ask `about` again on 404. No pending text carries over to another person.

## Administrators

All paths below begin with `/everyfin/api/debug/1/`. The dashboard's Save button never starts or extends collection.

| Request | Effect |
| --- | --- |
| `GET status` | [People, current choice and devices](../../examples/debug/status.json). A null end means it is off. Sizes are bytes. |
| `POST start` | Send `{"hours":24,"selected":null}` for everybody, or an array of account IDs from the list in `selected`. Hours can be 1, 24 or 168. A second start while active gets 409. |
| `POST stop` | Stop now and keep the reports. |
| `GET download` | One zip of UTF-8 files. Each person and device keeps its own file name while reports remain. `devices.json` lists the devices as in status at the time of download, with the matching `file` names. No device name becomes a path. |
| `DELETE reports` | Stop now and delete all reports. |

Start, stop and delete return the same answer as status. Each person's reports stay with their other notes. Each collection expires a week after its end, even if another has begun or a copy was downloaded. The first batch stays while the oldest following blocks make room under 5 MiB per device. Together the files may hold 100 MiB.
