# Security

Tethys handles Farcaster recovery phrases and posting keys, so security reports are very welcome.

## Report a problem

Please report it privately, through **Report a vulnerability** on this repository's Security tab, instead of opening a public issue. Say which app you built, from which commit, and how to reproduce the problem.

Tethys is released as source code, so fixes land on `main`. Build again to get them.

## What counts

- Anything that exposes a recovery phrase or posting key.
- Anything that lets someone post or delete as you.
- Anything that runs code on your device through a cast, an image, or a server's answer.
- Anything that lets x.com or another site read the Chrome extension's storage or get it to sign.
- Anything that lets someone spend a server's Neynar credits without its secret path.

The README's [Your keys](README.md#your-keys) section lists what a server and image hosts can already do. Those limits are known, but a way to go further than it describes is a real report.
