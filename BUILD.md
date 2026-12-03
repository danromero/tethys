# Build Tethys

Instructions for a coding agent, starting from a clean clone. Build Tethys for the user's iPhone, Mac, or Chrome, and get them signed in.

Tethys is a Farcaster client. It builds the feed and signs every message on the device, and it has no server or API key of its own: the user brings a Neynar API key, or their own Neynar-compatible server. It isn't in the App Store or anywhere else as an app, so every copy is built from this source.

Ask the user which of the three they want before starting. Each part below stands alone.

## Rules

- **Never ask for the user's Farcaster recovery phrase,** or let them paste it into the chat. They type it into Tethys itself, which uses it once to add a posting key and doesn't keep it.
- **Never ask for the Neynar API key either.** The user pastes it into Tethys's connection screen. Don't write it into a file, the environment, a command, or this repository.
- **Ask before anything that costs money,** such as a Neynar plan or a Cloudflare one.
- **Don't change the code to make a build pass.** If a step fails, stop and tell the user what failed, with the error. [README.md](README.md#whats-untested) lists what has never been tried.

## What the user needs

| For | Needs |
| --- | --- |
| Everything | A Mac, `git` |
| iPhone or Mac | macOS 27 or later, Xcode 27.2 or later, signed in to an Apple account in Xcode (Settings, Apple Accounts). An iPhone needs iOS 27 or later |
| A real iPhone, or the Mac app | A team in that account: a paid Apple Developer membership, or the free personal team, whose iPhone builds stop opening after 7 days |
| Chrome | Node.js 22.18 or later, Chrome 137 or later |
| Signing in | A Farcaster account and its recovery phrase |
| Connecting | A Neynar API key from [dev.neynar.com](https://dev.neynar.com) that can use Neynar's Snapchain node, or their own server: follow [docs/CUSTOM-SERVER.md](docs/CUSTOM-SERVER.md) first |

Check the tools:

```bash
xcodebuild -version
node --version
```

## 1. Set the team and bundle ID (iPhone and Mac)

The Simulator needs neither, so skip this for a Simulator-only try.

1. Ask the user for their Apple team ID. It's 10 letters and digits, shown in Xcode under Settings, Apple Accounts, with the team selected, or at [developer.apple.com/account](https://developer.apple.com/account) under Membership details.
2. Choose a bundle ID with the user that nobody else uses, such as `com.theirname.tethys`. Not `com.example.tethys`: that's the placeholder.
3. Write both into the local signing file, which Git ignores:

```bash
cp apple/Signing.local.example.xcconfig apple/Signing.local.xcconfig
```

Then set `DEVELOPMENT_TEAM` and `TETHYS_BUNDLE_ID` in `apple/Signing.local.xcconfig`. Debug builds add `.dev` to the bundle ID.

Each bundle ID has its own Keychain items, so Tethys never sees another app's sign-in, and a reinstall under a new bundle ID signs in fresh.

## 2. iPhone

All commands run from the `apple` folder. Builds go in `apple/DerivedData.noindex`, which Git ignores.

### In the Simulator

Get the ID of a simulator on iOS 27 or later, and use it as `SIMULATOR_ID` below. With the xcode-garden skill (`.claude/skills/xcode-garden/`, not part of this repository), borrow one from its shared pool. This boots it and prints its ID:

```bash
../.claude/skills/xcode-garden/garden.py checkout --project Tethys --purpose "try the iPhone app"
```

Without the skill, pick one of your own:

```bash
xcrun simctl list devices available
```

Build, install, and open it:

```bash
xcodebuild build -project Tethys.xcodeproj -scheme iPhone -configuration Debug -destination 'platform=iOS Simulator,id=SIMULATOR_ID' -derivedDataPath DerivedData.noindex/Sim
```

```bash
open -a Simulator && xcrun simctl boot SIMULATOR_ID
```

```bash
xcrun simctl install SIMULATOR_ID DerivedData.noindex/Sim/Build/Products/Debug-iphonesimulator/Tethys.app
```

```bash
xcrun simctl launch SIMULATOR_ID com.example.tethys.dev
```

Use the bundle ID from step 1, plus `.dev`, if one was set. `boot` says the device is already booted if it was; that's fine.

Give a borrowed simulator back when the user is done with it, even after a failed step. This shuts it down, unless someone is waiting for it:

```bash
../.claude/skills/xcode-garden/garden.py release SIMULATOR_ID
```

### On the user's iPhone

1. The user connects the iPhone to the Mac with a cable, unlocks it, and taps Trust.
2. On the iPhone, the user turns on Developer Mode in Settings, Privacy & Security, and restarts when asked. The setting appears once the iPhone has been connected to Xcode.

Build a Release copy, which is called Tethys and uses the bundle ID from step 1 as it is:

```bash
xcodebuild build -project Tethys.xcodeproj -scheme iPhone -configuration Release -destination 'generic/platform=iOS' -derivedDataPath DerivedData.noindex/Device -allowProvisioningUpdates
```

Find the iPhone's identifier, then install:

```bash
xcrun devicectl list devices
```

```bash
xcrun devicectl device install app --device DEVICE_ID DerivedData.noindex/Device/Build/Products/Release-iphoneos/Tethys.app
```

With a free personal team, the user also trusts the developer once, in Settings, General, VPN & Device Management, before Tethys opens.

Opening `Tethys.xcodeproj` in Xcode, choosing the **iPhone** scheme and the iPhone, and pressing Run does the same in one step.

## 3. Mac

From the `apple` folder, with step 1 done:

```bash
xcodebuild build -project Tethys.xcodeproj -scheme Mac -configuration Release -destination 'platform=macOS,arch=arm64' -derivedDataPath DerivedData.noindex/Mac -allowProvisioningUpdates
```

```bash
ditto DerivedData.noindex/Mac/Build/Products/Release/Tethys.app /Applications/Tethys.app
```

```bash
open /Applications/Tethys.app
```

The Mac app keeps its posting key in the Keychain, which needs a signed build: an unsigned one can't sign in. `scripts/dev.sh` builds and opens the Debug copy, Tethys Dev, instead.

## 4. Chrome

From the `chrome` folder:

```bash
npm ci
```

```bash
npm run build
```

Then the user, in Chrome:

1. Opens `chrome://extensions` and turns on **Developer mode** at the top right.
2. Chooses **Load unpacked** and picks the `chrome/dist` folder.
3. Opens `x.com/home` in a window at least 1,010 pixels wide. Tethys appears under X's search.

Chrome ties an unpacked extension to its folder. Loading it from another folder starts over with empty storage.

## 5. Sign in

The same on all three. The user does this; it needs nothing from the agent.

1. **Continue** on the first screen.
2. Paste the Neynar API key, or choose **Advanced** and paste their server's URL. Tethys checks it with a few reads before saving it. On Chrome, allow the server's address when Chrome asks.
3. Type or paste the Farcaster recovery phrase, and choose **Import**. Tethys adds a new posting key to the account, which can post and delete casts and expires 30 days after its last use. This can take a minute.
4. Post a test cast, then delete it from its menu. Reads alone can't prove that posting works.

Settings has Sign Out, which removes the posting key from the device, and Connection, which changes the key or server.

## 6. Check the build

Run what applies. Each should end with no failures.

The iPhone tests borrow a simulator from the xcode-garden skill's pool, which fills in `{udid}`. Without the skill, run the command from `xcodebuild` on, with the ID of your own simulator in place of `{udid}`.

```bash
cd apple && ../.claude/skills/xcode-garden/garden.py run --project Tethys --purpose "iPhone tests" -- xcodebuild test -project Tethys.xcodeproj -scheme iPhone -destination 'platform=iOS Simulator,id={udid}' -only-testing:iPhoneTests -derivedDataPath DerivedData.noindex/Tests
```

```bash
cd chrome && npm ci && npm test && npm run build
```

```bash
cd server && npm ci && npm test
```

## When something fails

| Error | Usual cause | Next step |
| --- | --- | --- |
| Signing for "iPhone" requires a development team | Step 1 not done, or `Signing.local.xcconfig` misspelled | Check that file's two lines |
| Failed to register bundle identifier | Someone else has that bundle ID | Pick another in step 1 |
| No Account for Team | Xcode isn't signed in to the account that owns the team | Xcode, Settings, Apple Accounts |
| Untrusted Developer on the iPhone | A personal team's first install | Settings, General, VPN & Device Management |
| Invalid key | The Neynar key is wrong or was cut short | Paste it again |
| This key can't use Neynar's Snapchain node | The key's plan has no Snapchain access | Check the plan at [dev.neynar.com](https://dev.neynar.com) |
| That server can't build a feed | The server's URL or path is wrong | Run the checks in [docs/CUSTOM-SERVER.md](docs/CUSTOM-SERVER.md#verify) |
| Tethys doesn't appear on x.com | Not on `/home`, or the window is narrow | See [chrome/README.md](chrome/README.md) |
