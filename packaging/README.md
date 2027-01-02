# Packages for computers

Nothing here publishes anything. The repositories are separate from the source and the release downloads.

## Once

- Create the public repositories `ungodlyhour/homebrew-tap` and `ungodlyhour/scoop-bucket`. For automation give a separate write deploy key to each, or use a GitHub App with Contents write on just those two repositories.
- Register with the AUR, add a dedicated SSH key, and clone `ssh://aur@aur.archlinux.org/everyfin-bin.git`. Set `AUR_MAINTAINER` for that copy. An AUR SSH key acts for the account, so keep it out of the build and use a separate publishing job or push by hand.
- Make a dedicated OpenPGP signing key with a project identity for all Linux repositories. Back it up offline. Put the ASCII-armoured secret signing key, usable without an interactive passphrase, in the protected release environment as `EVERYFIN_SIGNING_KEY`. Keep the same key across releases. Record the public fingerprint independently so people can check what they import.
- The site deployment includes `site/_redirects` alongside `site/_headers`. The redirect carries the version and file name to GitHub, including for older apt lists. RPM metadata gives the GitHub base address to dnf. A second redirect serves zypper, which asks the site for the RPM, and two more serve pacman, which takes the version from the name of the file. Only repository metadata and the public key go on the site.

## Every release

1. Collect the final `everyfin-<version>-x86_64.AppImage`, `everyfin-<version>.dmg` and `everyfin-<version>-windows-x64.zip` together. Check the Mac signature and notarisation on the Mac that made the image. Use the file after stapling. If `newest.json` is there its version and all three checksums must match.
2. On x86-64 Linux with Python 3 and Docker, run `tool/packages.py <version> <folder>`. Everything below is relative to `<folder>/packages/<version>/`. The build reads the signing key over standard input inside an offline disposable container. Keep publishing credentials out of that job.
3. Add all files from `release/` to the matching GitHub draft: the deb, the RPM, the package for pacman and its signature. The release workflow can use its repository token with Contents write. Make the release public and verify the download addresses before pointing any package manager at it.
4. Replace `site/public/linux/` with the staged directory of the same name. Git leaves it out, as it does the live app beside it, and a deployment without it is refused, because that would take the repositories away. Deploy through the existing site process, retaining the last snapshot for rollback. Do not put the packages themselves on the site. GitHub can open a site change with Contents write and Pull requests write here. Leave deployment to the existing site process so that the release job needs no Cloudflare credentials.
5. Copy the contents of `homebrew/` to the tap and `scoop/` to the bucket. Check the changes and push each repository. Copy both `aur/PKGBUILD` and the hidden `aur/.SRCINFO` to the AUR checkout, check the maintainer line and push to its master branch.

The packages are called `everyfin`. Only the AUR asks for `everyfin-bin`, because nothing is built from source there. The package in our own pacman repository comes from the same recipe, and each of the two takes the place of the other.

Scoop uses the portable folder. Settings and sign-ins already live under `%LOCALAPPDATA%\org.everyfin` and survive a change of version. Never persist the ZIP's `data` folder, which contains the app itself. Everyfin cannot install an update on macOS, so the cask omits `auto_updates` and a normal Homebrew upgrade includes it.

## Tests

`tool/test_packages.sh <folder> [old-version] [new-version]` takes the three versioned files of each release in the same folder. The defaults are 0.6.0 and 0.6.1. The test uses a temporary key and loopback downloads in place of the site and GitHub. It never needs the real signing key. Test the recipe for the AUR separately with `tool/test_aur.sh <AppImage>`.
