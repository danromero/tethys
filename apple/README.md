# Tethys for Mac and iPhone

Both apps are SwiftUI and live in one Xcode project, `Tethys.xcodeproj`. Everything in [`Shared`](Shared) goes into both: the connection, the feed, signing, posting, drafts, and the styles. [`Mac`](Mac) and [`iPhone`](iPhone) hold each app's own windows and screens, and the unit tests in [`Tests`](Tests) run against both.

To build them from a clean clone, follow [BUILD.md](../BUILD.md). This page is for working on the code.

## Shortcuts

Both apps add a **Post to Farcaster** action to Shortcuts, Siri, and Spotlight. It takes text and posts it from the signed-in account.

## Menu bar

On the Mac, turn on **Show in menu bar** in Settings to keep Tethys a click away. The icon shows or hides the window, and a right-click has New Cast, Refresh, Settings, and Quit.

While it's on, Tethys checks the feed every ten minutes, and a small dot means someone has posted since you last looked. Closing the window hides it and Tethys keeps running. You can also turn off the Dock icon and have Tethys open at login.

## Signing

`Signing.xcconfig` names the team and the bundle ID, `TETHYS_BUNDLE_ID`. Its `com.example.tethys` is a placeholder that only the Simulator accepts. Put your own in `Signing.local.xcconfig`, which Git ignores:

```bash
cp Signing.local.example.xcconfig Signing.local.xcconfig
```

Debug builds are called Tethys Dev and add `.dev` to the bundle ID, so they can sit next to a Release build with their own sign-in and drafts. The Keychain items belong to the bundle ID, so two copies with different IDs never share a sign-in.

## Run it

To build and open Tethys Dev on this Mac:

```bash
scripts/dev.sh
```

For iPhone, open `Tethys.xcodeproj`, choose the **iPhone** scheme and a device or simulator, and run.

A Debug build launched with `TETHYS_NEYNAR_KEY` or `TETHYS_SERVER_URL` in its environment uses that connection and skips the connection screen. In the Simulator, put `SIMCTL_CHILD_` in front of the name when running `xcrun simctl launch`. A key in the environment shows up in your shell's history, so type it into the app unless the shell is your own.

Debug builds also take these launch arguments:

| Argument | Does |
| --- | --- |
| `-TethysIgnoreSavedAccount` | Starts as if nothing were saved on this device |
| `-TethysProfile <name>` | Keeps its Keychain values and files under that name |
| `-TethysFID <fid>` | Mac only: reads that account's public feed without signing in |

## Test it

The quick pass, on a simulator with iOS 27 or later. This borrows one from the xcode-garden skill's shared pool, which waits when all are busy and fills in `{udid}`. The skill isn't part of this repository: without it, run the command from `xcodebuild` on, with the ID of your own simulator in place of `{udid}`.

```bash
../.claude/skills/xcode-garden/garden.py run --project Tethys --purpose "iPhone tests" -- xcodebuild test -project Tethys.xcodeproj -scheme iPhone -destination 'platform=iOS Simulator,id={udid}' -only-testing:iPhoneTests -derivedDataPath DerivedData.noindex/Tests
```

Leave out `-only-testing` to also run the UI tests. The Mac's unit tests need a signed build, because the app keeps its key in the Keychain:

```bash
xcodebuild test -project Tethys.xcodeproj -scheme Mac -destination 'platform=macOS,arch=arm64' -derivedDataPath DerivedData.noindex/Tests
```

`MacE2ETests` drive the real Mac app on Farcaster as a throwaway account. Their runner isn't in this repository, and they have never passed; see the [README](../README.md#whats-untested).

## The recovery helper

`Shared/Recovery/authorize.js` is a bundled, offline copy of the signing code for the recovery phrase, run in a JavaScriptCore context with no network. [`recovery/build.sh`](../recovery/build.sh) at the top of the repository rebuilds it from pinned versions, and gives identical bytes.
