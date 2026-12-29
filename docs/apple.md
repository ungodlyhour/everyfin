# The keys of Apple

What it takes for Everyfin to get to TestFlight, and later to Apple's shop, for iPhone, iPad, Apple TV and Mac, and for a Mac to open the separate download without a warning. For the existing account start with [adding the Mac](#adding-the-mac-to-testflight). The first two parts are for the owner of the account at Apple, the rest is for whoever makes the builds.

## What only you can do

Everything is at [App Store Connect](https://appstoreconnect.apple.com), once Apple has let you in.

1. **Agree.** When a message about an agreement is at the top, open it and agree. Without that nothing else works.
2. **Ask for the API.** **Users and Access**, then **Integrations**, then **Request Access**. Tick the box and press **Submit**. Apple looks at each request by itself, so this can take a while.
3. **Make two keys** on the same page, under **Team Keys**, with **Generate API Key**, and with the **+** for the second one. Put each of them into Infisical right away, as the next part says.

   | Name | Access | For |
   | --- | --- | --- |
   | `setup` | Admin | Making the certificate, and handing a build to people who test it. It can do nearly everything, so it is never on GitHub |
   | `github` | Developer | Sending builds, and having Apple look through the image for Macs. It can hand none to others and put none into the shop |

   Then say that the keys are there. We make the rest with `setup`.
4. **Make the app**, once we say that its ID is registered. No key can do this. **Apps**, the **+**, **New App**: tick iOS and tvOS, name `Everyfin`, language English, bundle ID `org.everyfin`, SKU `everyfin`, Full Access. If the name is taken, it says so here.

   **Not in France at first,** as decided on 27 December 2026, because France alone [wants a declaration about encryption](https://developer.apple.com/help/app-store-connect/reference/app-information/export-compliance-documentation-for-encryption/). So when the app is offered in the shop: the app, **Pricing and Availability**, **App Availability**, [**Set Up Availability**](https://developer.apple.com/help/app-store-connect/manage-your-apps-availability/manage-availability-for-your-app-on-the-app-store/), **Specific Countries or Regions**, and tick all of them but France. All three shop builds say that Apple needs no papers about encryption, and that is only right without France. TestFlight needs nothing for this: Apple wants that paper only from an app that is on the App Store in France.

5. **Make the certificate for Macs**, once we send you a file called `Everyfin.certSigningRequest`. No key can do this either. It is no secret, and neither is what you get for it, so both may go through a chat or a mail.
   1. Open [the page for new certificates](https://developer.apple.com/account/resources/certificates/add). Under **Software** choose **Developer ID Application**, not Installer, and press **Continue**.
   2. Where it asks for an intermediary, take **G2 Sub-CA (Xcode 11.4.1 or later)**. The other one ends on 1 February 2027. Press **Choose File**, take our file, and press **Continue**.
   3. Press **Download**, and give us the file, which ends with `.cer`.

   **Your name is in it,** as Apple knows it. Whoever downloads the app can look it up in the signature. macOS does not show it by itself.

You have nothing to do on GitHub.

## How a key gets into Infisical

Apple gives out the file of a key **only once**, and keeps no copy. It is a short text, so it can go straight from your browser to Infisical:

1. Open Infisical in a second tab first, at the project that has `ANDROID_KEYSTORE` already.
2. Press **Download** beside the key at Apple. The file is called `AuthKey_`, the ID of the key, and `.p8`.
3. Open it with a text editor. Copy all of it, with the lines `BEGIN PRIVATE KEY` and `END PRIVATE KEY`.
4. Paste it into Infisical as the value of a new secret with the name below, and save it.
5. Copy the two IDs from the page at Apple in the same way. They are no secrets, but this way nobody has to type them.
6. Load the page in Infisical anew and see that the secret is there. Then delete the file, empty the trash, and copy something else.

| New secret in Infisical | What goes in |
| --- | --- |
| `APPLE_SETUP_KEY` | The file of `setup` |
| `APPLE_SETUP_KEY_ID` | **Key ID** in the line of `setup` |
| `APPLE_UPLOAD_KEY` | The file of `github` |
| `APPLE_UPLOAD_KEY_ID` | **Key ID** in the line of `github` |
| `APPLE_ISSUER_ID` | **Issuer ID** above the list, the same for both |

**Never put the file or its text into a chat,** also not one with an assistant, nor into a mail, a picture of the screen, or a command in a terminal: all of these keep what they were given. "They are in Infisical" is all that anybody needs to hear.

**When a file is lost, or somebody may have seen it:** on the page with the keys press **Edit**, choose the key, **Revoke Key**, and make a new one. That costs nothing, and no app that anybody has stops working.

## What we make with it

Once, and again every year, because the certificate and what comes with it end after one. A build says so when that has happened. It was done for the first time on 27 December 2026, and that certificate is good until 27 December 2027. It takes an empty folder outside of this repository, and `APPLE_SETUP_KEY`, `APPLE_SETUP_KEY_ID` and `APPLE_ISSUER_ID`, either in the environment, where `infisical run` puts them, or as files with these names in that folder.

**For the QR code of a TV**, put the [site](../site/README.md) online first. Check that `https://everyfin.org/.well-known/apple-app-site-association` answers directly with 200 and `Content-Type: application/json`. [Apple looks for it](https://developer.apple.com/documentation/xcode/supporting-associated-domains) when someone installs or updates the app.

To renew just the profiles, put the saved `APPLE_CERTIFICATE` decoded from base64 in `distribution.p12` and `APPLE_CERTIFICATE_PASSWORD` in `password` in that private folder. The commands below use the same certificate and leave both files alone. In step 3 replace only the two profiles in both places, then [send a build](#sending-a-build).

1. See what Apple has already. This changes nothing, and says whether `ASSOCIATED_DOMAINS` is on and when an agreement is missing:

   ```sh
   tool/toolchain/make_apple_keys.py --look <folder>
   ```
2. Make the rest:

   ```sh
   tool/toolchain/make_apple_keys.py <folder>
   ```

   It registers `org.everyfin` for all systems of Apple and makes the certificate if needed. It turns on Associated Domains for that ID once. That invalidates both profiles, so it makes new ones for iOS and tvOS. Only the iPhone and iPad app asks for the right. When it stops halfway it says why, and goes on when it is run again with the same folder. It takes nothing away at Apple. So when there is a certificate already whose key is not in the folder, it stops. If that key is lost, the owner has to [revoke the certificate](https://developer.apple.com/account/resources/certificates/list) first. Apps in the shop [stay there](https://developer.apple.com/help/account/certificates/certificates-overview/).
3. Put four more secrets into Infisical, and seven into the environment `release` on GitHub. `gh secret set <name> --env release <file` reads a value without showing it.

   | Secret | What goes in | On GitHub |
   | --- | --- | --- |
   | `APPLE_CERTIFICATE` | `distribution.p12` in base64 | yes |
   | `APPLE_CERTIFICATE_PASSWORD` | `password` | yes |
   | `APPLE_PROFILE_IOS` | `ios.mobileprovision` in base64 | yes |
   | `APPLE_PROFILE_TVOS` | `tvos.mobileprovision` in base64 | yes |
   | `APPLE_UPLOAD_KEY`, `APPLE_UPLOAD_KEY_ID`, `APPLE_ISSUER_ID` | As above | yes |
   | `APPLE_SETUP_KEY`, `APPLE_SETUP_KEY_ID` | As above | **no** |
4. Delete the folder. The key of the certificate was made in there, and is now only in Infisical and on GitHub.

## Adding the Mac to TestFlight

The download keeps its own [Developer ID certificate](#the-certificate-for-macs) and disk image. The Mac app in TestFlight has the same ID as the download and the apps for iPhone, iPad and Apple TV.

1. In App Store Connect open **Apps**, **Everyfin**, then [**Add Platform**](https://developer.apple.com/help/app-store-connect/create-an-app-record/add-platforms/) in the sidebar. Choose **macOS**, press **Add**, check the version (Apple starts it at 1.0) and the details, and save. This takes the Account Holder, an Admin or an App Manager. Do this once on the existing record for `org.everyfin`. Apple keeps its Apple ID, SKU and bundle ID.

   The [API for the same step](https://developer.apple.com/documentation/appstoreconnectapi/post-v1-appstoreversions) is `POST /v1/appStoreVersions` with `attributes.platform` set to [`MAC_OS`](https://developer.apple.com/documentation/appstoreconnectapi/platform), `attributes.versionString` set to the app version and `relationships.app.data` pointing to the existing app by its Apple ID. Use either route once. The keys command and the workflow leave the record alone.
2. In a private folder outside this repository put the existing `APPLE_CERTIFICATE` decoded from base64 in `distribution.p12`, and `APPLE_CERTIFICATE_PASSWORD` in `password`. Have the three setup values [above](#what-we-make-with-it) at hand in that folder or the environment. Use the Apple Distribution certificate here. The one for the disk image cannot sign for the shop.
3. Run these in order on the computer with that folder.

   ```sh
   tool/toolchain/make_apple_keys.py --look <folder>
   tool/toolchain/make_apple_keys.py --macos <folder>
   ```

   The first only reads. The second uses the registered ID and existing certificate for the [`MAC_APP_STORE` profile](https://developer.apple.com/documentation/appstoreconnectapi/profilecreaterequest/data-data.dictionary/attributes-data.dictionary). It uses a separate key in `installer` to request [`MAC_INSTALLER_DISTRIBUTION`](https://developer.apple.com/documentation/appstoreconnectapi/certificatetype). Both certificates use [WWDR G3](https://developer.apple.com/help/account/certificates/wwdr-intermediate-certificates/). Nothing changes for iOS, tvOS or the download. If a run breaks off, use the same folder again. If the installer certificate already exists, restore its two files below first. When renewing Apple Distribution, run the Mac step again for the new profile.
4. Save these three secrets in Infisical and in the GitHub environment `release`. Keep the existing upload key and its two IDs. Check the saved values before deleting the private folder.

   | Secret | What goes in | On GitHub |
   | --- | --- | --- |
   | `APPLE_PROFILE_MACOS` | `macos.provisionprofile` in base64 | yes |
   | `APPLE_MAC_INSTALLER` | `installer/distribution.p12` in base64 | yes |
   | `APPLE_MAC_INSTALLER_PASSWORD` | `installer/password` | yes |

5. Once **check for apple** passes on the Mac, run `gh workflow run testflight.yml --ref main -f system=macos`. The workflow [uploads](https://developer.apple.com/help/app-store-connect/manage-builds/upload-builds/) the signed `.pkg` and waits for Apple to accept that upload. Check the Mac build in **TestFlight** and its testing group. Test a sign-in across two starts, discovery, voice, casting and video on a Mac before inviting others. Only then add instructions for testers to the README.

### Trying the sandbox

On a Mac after `tool/setup.sh macos`, **check for apple** does this with throwaway keys and no account.

```sh
tool/toolchain/try_apple_keys.py <new folder>
TRY_SIGNING=yes FOR_SHOPS=yes APPLE_KEYS=<new folder> tool/build_macos.sh
tool/test_mac_sandbox.sh
```

The check signs the app and packs it, the package without a signature because `productbuild` takes only a certificate that the Mac trusts. Then it starts a copy under a separate ID. An [App Store distribution build cannot be run locally](https://developer.apple.com/documentation/technotes/tn3125-inside-code-signing-provisioning-profiles). The copy has the sandbox rights alone and an ad hoc signature. It has no team for hardened library validation. It must draw the page for connecting, find both folders in its container, read back its settings and play at least a second of the sample video from an HTTP server on the Mac. Nothing looks around the network. This cannot check the real certificates, permission prompts, other devices, hardware decoding or what the picture looks like on a screen.

Try a paired controller in the sandboxed copy too. [Game Controller](https://developer.apple.com/documentation/gamecontroller) uses `GCSupportsControllerUserInteraction` and the `ExtendedGamepad` profile in `Info.plist`. Apple lists no separate sandbox entitlement for that. The app leaves pairing to the system and asks for no direct [Bluetooth or USB access](https://developer.apple.com/documentation/xcode/configuring-the-macos-app-sandbox).

## The certificate for Macs

This is what the image for Macs in a release is signed with. It ends after a year as well, and is made in two runs with the same empty folder outside of this repository. No Mac is needed for it, and no key of Apple's API.

1. Make the key and the request:

   ```sh
   tool/toolchain/make_mac_certificate.py <folder>
   ```

   It says in three lines what the owner of the account does with `Everyfin.certSigningRequest`, as [above](#what-only-you-can-do).
2. Put the file from Apple into the folder, and run the same again. It finds out when that is of another kind, or was made with another request.
3. Put two more secrets into Infisical, and into the environment `release` on GitHub:

   | Secret | What goes in | On GitHub |
   | --- | --- | --- |
   | `APPLE_MAC_CERTIFICATE` | `distribution.p12` in base64 | yes |
   | `APPLE_MAC_CERTIFICATE_PASSWORD` | `password` | yes |

   `APPLE_UPLOAD_KEY` with its two IDs is there already. A release hands the image to Apple with it.
4. Delete the folder.

- **Never revoke this certificate because its key is lost.** That is not as with the other one: no Mac [installs or opens](https://developer.apple.com/help/account/certificates/create-developer-id-certificates/) an app any more that was signed with it. Make another one instead, as an account can have five. Only when somebody else may have the key does it have to go, and then a new release has to be there first.
- **When it ends, nothing happens to what is out already.** The next release stops, and says that it needs a new one.

### Trying it before a release

On GitHub: **Actions**, **release**, **Run workflow**, from `main`. It builds everything and makes no draft. The job **mac** says what Apple thinks of the image, which is among the files of the run. Do that some days before the first release: others report that Apple takes many hours for the first files of a new account.

To build it on a Mac of one's own:

```sh
APPLE_KEYS=<folder> tool/build_macos.sh
KEY_ID=<ID> ISSUER=<ID> API_PRIVATE_KEYS_DIR=<folder with AuthKey_<ID>.p8> tool/toolchain/notarise.py apps/client/build/macos/everyfin-*.dmg
```

The first line can be tried without an account:

```sh
tool/toolchain/try_apple_keys.py <new folder> macos
TRY_SIGNING=yes APPLE_KEYS=<new folder> tool/build_macos.sh
```

What comes of that runs on that Mac. macOS warns about it as soon as it was downloaded.

### Seeing that it worked

On a Mac with Xcode, with the image downloaded by a browser, so that macOS has marked it. `xattr -p com.apple.quarantine everyfin.dmg` shows that mark, and a file that came another way gets one with `xattr -w com.apple.quarantine '0083;0;Safari;' everyfin.dmg`.

| Command | What it says |
| --- | --- |
| `xcrun stapler validate everyfin.dmg` | `The validate action worked!` |
| `spctl -a -vv -t open --context context:primary-signature everyfin.dmg` | `accepted`, `source=Notarized Developer ID` |
| Open the image, drag the app into Applications, then `spctl -a -vv /Applications/Everyfin.app` | `accepted`, `source=Notarized Developer ID` |
| `codesign --verify --deep --strict --verbose=2 /Applications/Everyfin.app` | `valid on disk`, `satisfies its Designated Requirement` |
| `codesign -dvv /Applications/Everyfin.app` | `flags=0x10000(runtime)`, a `Timestamp`, and the team at `TeamIdentifier` |
| `codesign -d --entitlements - /Applications/Everyfin.app` | `com.apple.security.device.audio-input` and nothing else |
| `codesign -dr - /Applications/Everyfin.app` | It ends with the team, and names no `cdhash`. By this macOS knows the next version again |

Then open the app. macOS asks once whether you are sure, and says that Apple checked it. Play a film, which loads all libraries, and look for something with the microphone in the search: macOS asks whether it may listen, and then the words appear.

## What to tell the review

App Store Connect has a field for whoever looks at the app at Apple (**App Review Information**, **Notes**). What the app does out of sight is worth a line each, as it cannot be seen within some minutes:

- **Background audio:** play an album and lock the device. It goes on, with its controls on the lock screen.
- **Background fetch:** what somebody watched in plane mode is told to their own server later on.
- **Background processing:** films that somebody has ordered for the night in the sheet "Download as…" are loaded from their own server while the device charges. That needs our plugin on the server, and a film that was ordered. With every server, it is also for the next episodes of a series for which somebody has turned on "Keep the next episodes ready": the app asks at night which one that is, and has it come.

## Sending a build

On GitHub choose **Actions**, **testflight**, **Run workflow** from `main`. Leave `all` for all three systems, choose one, or use `both` for iOS and tvOS together. Each choice needs only the keys for those systems. For each system a Mac builds, signs and sends the package, then hands the upload ID to a job on Ubuntu. That job waits up to an hour for Apple's answer about that upload. When it ends well, the build is there to be tried. Without the keys it stops at once and says so. It does nothing for anybody but the owner of the repository, also when somebody else starts one of the owner's runs again.

The first time, make a group for yourself at App Store Connect: the app, **TestFlight**, the **+** beside **Internal Testing**, with **Enable automatic distribution** ticked. Invite yourself, and open TestFlight on the device. From then on each build is there by itself, for 90 days. Such a group takes no review.

- **When Apple says that the key may not send anything:** Apple gives the role Developer the right to send builds, but we could not find out whether that also holds in the account of a single person. If not, the key `github` has to be made anew as App Manager. That role could also put the app into the shop, so it is for the owner to decide.
- **When it says that Apple has not said anything yet:** as a rule the build was sent, and Apple is only slow. It goes on without us, and tells you in a mail. Look under **TestFlight** before you send it again.
- **When it says that the build is there already:** Apple takes no number twice. It needs a newer commit, see [Releases](design.md#releases).

## Building it on a Mac of one's own

The folder from above is all it takes. `tool/toolchain/sign_apple.sh` says what has to be in it.

```sh
FOR_SHOPS=yes APPLE_KEYS=<folder> tool/build_ios.sh
FOR_SHOPS=yes APPLE_KEYS=<folder> tool/build_tvos.sh
FOR_SHOPS=yes APPLE_KEYS=<folder> tool/build_macos.sh
```

The certificate goes into a keychain of its own for as long as signing takes. The keychains of whoever uses that Mac stay as they are. All of it can be tried without an account:

```sh
tool/toolchain/try_apple_keys.py <new folder>
TRY_SIGNING=yes FOR_SHOPS=yes APPLE_KEYS=<new folder> tool/build_ios.sh
```

No device and no shop takes what comes of that.

## Lending GitHub a Mac of one's own

GitHub has few Macs, and a job gives up when it gets none within 15 minutes. While this runs, the Mac jobs of a release and of TestFlight go to a Mac of one's own instead:

```sh
MAC=<name as ssh knows it> tool/lend_mac.sh 3
```

The number is how many jobs it takes, one after the other. Start it first and the workflow right after. The Mac has to be awake, with the lid open. On its battery it takes no further job below 40%. When it falls away in the middle, start the job again: GitHub's Macs are asked then.

**This repository is public, so never leave a runner standing.** Whoever may start a job here could then run anything on that Mac. The script makes one for a single job, under a name nobody can know before, and pull requests never get there. As a second lock, **Settings**, **Actions**, **General**, "Approval for running fork pull request workflows" stays on "all external contributors".

The keys of Apple are on that Mac for as long as a job signs, in a folder of the job and a keychain of their own, and are gone with it.
