# Tethys

A Farcaster client for iPhone, Mac, and Chrome. It shows the people you follow, newest first, and posts and deletes your casts. Replies, reactions, notifications, profiles, and following people are left out on purpose.

Tethys is released as source code only. There's no App Store listing, download, or hosted server: you build your own copy, and bring a [Neynar](https://dev.neynar.com) API key or your own Neynar-compatible server. The apps build the feed and sign every message on your device.

## Build it

Clone this repository, then give your coding agent [BUILD.md](BUILD.md):

```bash
git clone https://github.com/danromero/tethys.git
```

The guide sets your team and bundle ID, builds for iPhone, Mac, or Chrome, and walks you through signing in. To run your own server instead of using a Neynar key directly, give it [docs/CUSTOM-SERVER.md](docs/CUSTOM-SERVER.md) first.

## What's here

| Folder | What |
| --- | --- |
| [`apple`](apple) | The iPhone and Mac apps, in SwiftUI, with their tests |
| [`chrome`](chrome) | The Chrome extension, which puts the feed in x.com's sidebar |
| [`server`](server) | An optional proxy to Neynar, as a Cloudflare Worker |
| [`recovery`](recovery) | Rebuilds the offline signing helper the apps and the extension share |
| [`docs`](docs) | The custom server guide and the contract any server has to meet |

## Your keys

You sign in with your Farcaster recovery phrase. It's used once, on your device, to add a new posting key to your account, and isn't saved. The posting key can post and delete casts, and expires 30 days after its last use. Sign Out removes it.

- **iPhone and Mac** keep the posting key in the Keychain, under the bundle ID you build with.
- **Chrome** keeps it non-extractable in the extension's IndexedDB, which x.com can't read. That's weaker than the Keychain: anything that can read your Chrome profile should be assumed able to use it.
- **Your Neynar key or server** sees which accounts you read and every signed message you post. It never sees your recovery phrase or posting key, but it can return false or missing data.
- **Pictures** load straight from where they're hosted, so those sites can see your IP address.

## What's untested

Known gaps, listed rather than fixed. If you hit one, it's a fair bug report.

- **This guide, beyond the Simulator.** BUILD.md has been followed once from a clean clone with a real Neynar key, in the iPhone Simulator: connecting, signing in, posting, and deleting all worked. Its steps for a real iPhone, the Mac, and Chrome haven't been followed through signing in.
- **Signing with your own team.** The apps under the Tethys name have only been built for the Simulator and unsigned for the Mac. A real iPhone, a signed Mac build, and the free personal team are untried.
- **iPhone:** Post to Farcaster from Shortcuts, switching accounts, the notice when the posting key has expired, and Sign Out removing the key from Farcaster.
- **Mac:** the end-to-end tests in `apple/MacE2ETests` have never passed, and the runner that sets up their throwaway account isn't in this repository. The Mac's unit tests need a signed build and haven't been run under the Tethys name.
- **Chrome on the real x.com.** It's tested against a local copy of x.com's page and security policy, not x.com itself. Its composer sits in a frame inside x.com, which x.com could overlay to trick a click.

## License

MIT. See [LICENSE](LICENSE).
