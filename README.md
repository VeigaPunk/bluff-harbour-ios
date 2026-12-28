# Bluff Harbour for iOS

Liar's dice at a dockside tavern table on iPhone and iPad, playing at the same tables as the website and the Android app.

**[Play in the browser](https://veigapunk.github.io/bluff-harbour-online/)** · **[Download the iOS app (IPA)](https://github.com/VeigaPunk/bluff-harbour-ios/releases/latest/download/bluff-harbour.ipa)** · [Latest release](https://github.com/VeigaPunk/bluff-harbour-ios/releases/latest)

Play solo against one to five computer players, offline, or open a lobby and invite friends by link or six-character room code. Friends can sit at your table from the website, the Android app or this app.

## Install

You need iOS 16.0 or later and a sideloading tool that takes an `.ipa`: AltStore Classic, SideStore, Sideloadly or similar. The app is not on the App Store.

1. Download [`bluff-harbour.ipa`](https://github.com/VeigaPunk/bluff-harbour-ios/releases/latest/download/bluff-harbour.ipa) on the phone (Safari saves it to Files › Downloads) or on the computer that runs the tool.
2. In the tool, add the IPA and let it sign and install:
   - **AltStore Classic / SideStore**: open the app on the phone → My Apps → **+** → pick `bluff-harbour.ipa`.
   - **Sideloadly** (Windows/macOS): connect the phone, drag the IPA in, enter your Apple ID, Start.
3. If iOS will not open the app: Settings → General → VPN & Device Management → trust the developer profile, and turn on Settings → Privacy & Security → Developer Mode if asked.

AltStore Classic and SideStore can also install and update it from a source, without handling the file: Sources → **+** → paste `https://raw.githubusercontent.com/VeigaPunk/bluff-harbour-ios/main/altstore-source.json`.

The tool signs the app with your own Apple ID; a free one is enough. With a free Apple ID the signature lasts 7 days: AltStore and SideStore refresh it for you, with Sideloadly install again over the old copy.

**Updating.** A new release installs over the copy you have, including the 1.0.0 prototype from the earlier [bluff-harbour-ipa](https://github.com/VeigaPunk/bluff-harbour-ipa) repository: same app, same bundle identifier, higher build number. Use the same tool and Apple ID you installed with, and your settings, record and player name stay.

**Invites.** Invite links from friends (`https://veigapunk.github.io/bluff-harbour-online/?room=CODE`) open in Safari, where the web game joins the same table. To join in the app instead, tap **Join lobby** and type the code or paste the whole link. `bluffharbour://join?room=CODE` links open the app directly.

## What the app is

The same Bluff Harbour game the website serves and the Android app 1.2.0 bundles, file for file, inside a small iOS shell (Swift and WebKit). The shell serves the game from inside the app, so solo tables need no network, and adds what a phone app needs: the share sheet for invites, invite links, landscape full screen, the screen kept on, a keyboard that never covers the name or code field, and a launch splash.

Since the 1.0.0 prototype:

- Your first table opens with a short card: the three rules that matter, and the table stakes. Your turn waits while the card is open; **Deal me in** or any move closes it.
- Table stakes for solo tables: Greenhorn (loose players, a good table to learn on), Harbour (the house table, as before) or Veteran (sharp, tight players). Change them on the card or under Table setup.
- After each reveal, a line under the verdict says what the cups held and who loses a die.
- When a table ends, the result screen looks back at your decisions next to the Old Salt's.
- Short tips at your dice, the slate and the bid picker until your first move; a held beat before the cups lift. A tap or **Next** hurries a reveal.
- New in 1.1.2 (the iOS app skipped 1.1.1, so this brings both): the music list shows only the two pieces that play, the first-turn tip names the button you see (Bid or Raise), the decisions review says "there were none" rather than "there were 0", and while the table waits for your move it no longer redraws its buttons and tips ten times a second.
- New in 1.2.0: a table menu (tap the round panel) to read the rules again or leave; an unfinished table against the computer is kept, and the title screen offers to resume it; smoother animation and lower battery use.

Lobbies are unchanged: the 1.0.0 prototype, 1.1.0, 1.1.2, 1.2.0, the Android apps and the website still sit at the same tables.

What it is not:

- Not an App Store or TestFlight app. It is ad-hoc signed with no entitlements and needs a sideloading tool, which re-signs it with your Apple ID.
- Not a background app. iOS gives a table about 30 seconds in the background; away longer, a table you host closes for your guests, and at someone else's table the Old Salt plays your seat until you come back. There is no "Hosting table" notification.
- Public `https://` invite links cannot open the app (that needs an Apple capability a free Apple ID cannot provide); paste the code instead.
- No vibration, as in the Android app.
- Built and tested on GitHub's macOS runners in the iOS Simulator only. It has not been tried on a real iPhone or iPad: sound as heard, the Ring/Silent switch, touch feel and real networks are unchecked.

What is ported from the Android app, what is adapted to iOS and why: [`docs/PARITY.md`](docs/PARITY.md).

## Layout

| Path | What |
| --- | --- |
| `Web/` | The web game, an untouched copy of the files the Android APK bundles. Never edit it. |
| `web-source.txt` | Source repository, commit and git blob id of every copied file. |
| `upstream-checks/` | The source's own Node checks (untouched copies). |
| `App/` | The iOS shell: `Sources/` (Swift), `Info.plist`, `Resources/Assets.xcassets`. All iOS-specific glue lives here. |
| `UITests/` | XCUITest: the main screens, first tables, lobby interop with a browser player, and the release smoke test. |
| `ci/` | `web-peer.mjs`, the browser player (Playwright Chromium on the public website) the UI tests share lobbies with; `sim-openurl.sh` for the release smoke test's links. |
| `project.yml` | [XcodeGen](https://github.com/yonaskolb/XcodeGen) spec; `BluffHarbour.xcodeproj` is generated, not committed. |
| `tools/` | `sync-web.sh`, `check-web.sh`, `check-server.sh`, `package-ipa.sh`, `check-ipa.py`, `ipa-to-sim.sh`, `make-icon.sh`. |
| `.github/workflows/` | `ios.yml` builds and tests every push; `ipa-smoke.yml` tries each published IPA in the iOS Simulator. |
| `altstore-source.json` | The AltStore / SideStore source. |

## Updating the game

```sh
tools/sync-web.sh ../bluff-harbour <commit>   # replaces Web/ and upstream-checks/, rewrites web-source.txt
tools/check-web.sh                            # the source's harness.mjs and room.mjs against Web/ (Node 20+)
```

Then set `MARKETING_VERSION` in `project.yml` to the Android versionName and raise `CURRENT_PROJECT_VERSION` above the last iOS build published, so the new IPA installs over the old one, and push.

## Build

There is no build on Linux; GitHub Actions builds on a macOS runner (`.github/workflows/ios.yml`): `xcodegen generate`, `xcodebuild` for `iphoneos` with `CODE_SIGNING_ALLOWED=NO`, `tools/package-ipa.sh` (ad-hoc signature, no entitlements), `tools/check-ipa.py`. The same run boots an iPhone simulator, runs the UI tests and uploads the IPA (artifact `bluff-harbour-ipa`), the screenshots and the in-app diagnostics.

On a Mac: `brew install xcodegen && xcodegen generate && open BluffHarbour.xcodeproj`.

Check a downloaded IPA anywhere (Python 3 only):

```sh
python3 tools/check-ipa.py --web-source web-source.txt bluff-harbour.ipa
```

## Third-party

See [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md).
