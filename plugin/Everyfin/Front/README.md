# Everyfin at the server's own address

What it does for people is in [the README of the plugin](../../README.md#at-the-address-of-your-server), how it is built in [docs/design.md](../../../docs/design.md#the-servers-own-address).

## What an app asks

Nothing. `GET /everyfin/api/about` says whether it is on, with no other field ([example](../../examples/about/with-front.json)):

```json
{"front": {"on": true, "v": [1]}}
```

`true` means that a browser is led from the server's own address to Everyfin. `/web/` has Jellyfin's page either way, so that is where a link to it goes.

## Its files

| | |
| --- | --- |
| `FrontFeature` | The setting, which counts as soon as it is saved |
| [`Entrance`](../Frame/Entrance.cs) | Whether it is on, for the next one |
| [`FrontDoor`](../Frame/FrontDoor.cs) | The step before Jellyfin's own, which changes where Jellyfin leads a browser |
