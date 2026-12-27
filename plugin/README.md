# Everyfin on your Jellyfin server

This plugin puts Everyfin on your own server. Everybody who has an account there can then watch in a browser, with nothing to install: they open the address of the server with `/everyfin` at its end, such as `http://192.168.1.10:8096/everyfin`.

**It is not out yet.** It comes with one of the next versions of Everyfin. Until then the address in step 2 leads nowhere.

It needs Jellyfin 10.11 or newer, and somebody who may change the settings of the server.

## Installing it

1. Open Jellyfin in a browser, then the Dashboard, and there Plugins and Manage Repositories.
2. Press New Repository. The name can be Everyfin, and this is the URL:

   ```
   https://github.com/zackpollard/everyfin/releases/latest/download/manifest.json
   ```

3. Press Add, and go back to Plugins. Choose Available at the top, then Everyfin, then Install. Jellyfin warns of every plugin that does not come from its own people, so of this one as well.
4. Go to Dashboard and press Restart. Whoever is watching something is interrupted.

Everyfin is there once the server is back. The menu of the Dashboard has it under Plugins, with a button that opens it and, once there is something to set, the settings.

If you use a proxy for your server, there is nothing to change: Everyfin has the same address as Jellyfin itself, also when that ends in a folder.

## New versions

Jellyfin looks for one when it starts and once a day, and installs it by itself. It counts from the next restart on. Whoever has Everyfin open at that moment has to load the page again.

For this, your server asks GitHub for the address from step 2. GitHub sees the internet address of your server, as with every download. The plugin itself asks nobody on the internet for anything.

## Taking it off

Open Plugins, Everyfin, and press Uninstall. That also deletes everything it has kept, and after the next restart nothing of it is left. If you do not want it back, also remove it under Manage Repositories.

**Do not turn it off first.** Jellyfin tells only a plugin that runs that it goes. If you want to turn it off and leave it off, press "Delete everything" on its page before that. It keeps nothing more from then on, until Jellyfin starts with it again.

## What it keeps, and where

| | In a container | On Debian and Ubuntu |
| --- | --- | --- |
| What you have set | `/config/config/everyfin.json` | `/etc/jellyfin/everyfin.json` |
| What it notes by itself | `/config/data/everyfin/` | `/var/lib/jellyfin/data/everyfin/` |
| What is large and can be made again | `/cache/everyfin/` | `/var/cache/jellyfin/everyfin/` |

If it was turned off or deleted by hand, delete these yourself. Your films and accounts are in none of them.

**A backup that Jellyfin makes holds the first one**, so your settings come back with it. Once a feature needs a password or a key, that is in there too, and anybody who gets the backup can read it. "Delete everything" does not reach backups. The other two are in no backup.

## Licence

The files in this folder are under the [Mozilla Public License 2.0](../LICENSE), like the rest of Everyfin. The finished package is under the [GNU General Public License, version 3](package/LICENSE), because it is linked against parts of Jellyfin that are. The Mozilla licence allows that. Everyfin is not made by the Jellyfin project.

## Working on it

| Task | Command |
| --- | --- |
| Make the container that it is built and tested in | `tool/setup.sh plugin` |
| Build the package and the catalogue, with the web app in it | `tool/build_plugin.sh` |
| Test its rules | `tool/test_plugin.sh` |
| Have new servers with Jellyfin 10.11.0, the newest 10.11 and 12.4 install it, update it, use its page and take it off | `tool/test_plugin_in_jellyfin.py` |

After a change to its packages in a `.csproj`, write the lock files anew: `docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp -e NUGET_PACKAGES=/tmp/packages -v "$PWD/plugin:/plugin" everyfin-plugin-build dotnet restore /plugin/Everyfin.Tests --force-evaluate -p:ArtifactsPath=/tmp/build`, then make the container again. How it works is in [docs/design.md](../docs/design.md#the-plugin-that-hands-out-the-web-app), and how it gets another feature in [docs/plugin.md](../docs/plugin.md).
