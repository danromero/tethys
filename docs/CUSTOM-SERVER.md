# Tethys custom server

Instructions for a coding agent. Set up an HTTPS server that Tethys can use, verify it, and give the user its base URL.

Tethys is a Farcaster client for Mac, iPhone, and Chrome. It builds the feed and signs every message on the user's device. The server answers reads and forwards signed messages. The proxy below is the `server` folder of the Tethys source, beside this guide.

Most people want the default setup: your own proxy to Neynar. The user controls the Worker and its URL. Reads and posts still go through Neynar and use that account's credits.

## What a server can see

A server sees which accounts someone reads and every signed message they post. It never receives their recovery phrase or posting key. It can still return false or missing data, so only connect to a server you trust.

## Rules

- Never ask for the user's Farcaster recovery phrase. The server doesn't need it.
- Don't put a Neynar API key in chat, in a repository, or in source code. Have the user enter it as a secret.
- Ask before creating anything that costs money.

## Steps

1. Ask the user whether they already have a compatible server.
   - If they do, go to [Verify](#verify).
   - If they don't, go to [Deploy your own proxy to Neynar](#deploy-your-own-proxy-to-neynar).
2. [Verify](#verify) the server.
3. Give the user the base URL. In Tethys, they choose Advanced, paste it, and continue. Tethys runs the same three connectivity checks before saving it.
4. Have the user post a test cast and delete it. Reads can't prove that writing works.

## Deploy your own proxy to Neynar

This Cloudflare Worker forwards only the routes Tethys uses to the user's Neynar account.

You need:

- Node.js 22 or later, plus `git`, `curl`, `jq`, and `openssl`
- A Cloudflare account
- A Neynar API key from https://dev.neynar.com that can use Neynar's Snapchain node

Tethys can't send an API key or header to a custom server. Anyone with the URL can spend the account's credits, so the base URL includes a random path segment. Tell the user to treat the full URL like a password, and show them [If the URL leaks](#if-the-url-leaks).

The proxy is the `server` folder of the Tethys source: one short `worker.js`, its `wrangler.jsonc`, tests, and a `check.sh` that verifies a deployed server. Read `worker.js` before deploying so you can tell the user what it does.

```bash
cd server
```

Run everything below from that `server` folder. Use Wrangler 4.156.1, the version pinned in its `package.json`.

Sign in to Cloudflare. If `whoami` lists more than one account, ask the user which to use, then run `export CLOUDFLARE_ACCOUNT_ID=<account id>`.

```bash
npx wrangler@4.156.1 login
npx wrangler@4.156.1 whoami
```

Check that the Worker name is free:

```bash
npx wrangler@4.156.1 deployments list --name tethys-server
```

An error saying the Worker doesn't exist means the name is free. If it lists deployments, ask the user whether to replace that Worker. If they don't want to, change `name` in `wrangler.jsonc` and use that name in the URL below.

Deploy, then set the path segment. The Worker answers 503 until both secrets exist. Keep the printed value, because Cloudflare won't show it again.

```bash
npx wrangler@4.156.1 deploy
PATH_SECRET=$(openssl rand -hex 24)
printf %s "$PATH_SECRET" | npx wrangler@4.156.1 secret put PATH_SECRET
echo "$PATH_SECRET"
```

The user types the Neynar key at this prompt. If you can't show them the prompt, have them run it in their own terminal.

```bash
npx wrangler@4.156.1 secret put NEYNAR_API_KEY
```

The base URL is the `workers.dev` address printed by `deploy`, plus the path segment: `https://tethys-server.<workers-subdomain>.workers.dev/<PATH_SECRET>`.

A new address or secret can take a few seconds to apply, so retry a 404 before debugging it.

### If the URL leaks

Keep the full URL out of logs, screenshots, issues, and shared chats. The Worker has no rate limit or spending cap, so anyone with the URL can spend the account's credits until the path changes.

If it may have been exposed, make a new path:

```bash
PATH_SECRET=$(openssl rand -hex 24)
printf %s "$PATH_SECRET" | npx wrangler@4.156.1 secret put PATH_SECRET
echo "$PATH_SECRET"
```

The old URL stops working and the Neynar key stays the same. In Tethys, open Settings, then Connection, choose Advanced, and paste the new URL.

If the Neynar key itself was exposed, replace it at https://dev.neynar.com, then run `npx wrangler@4.156.1 secret put NEYNAR_API_KEY`.

### Turn off or remove the proxy

First switch Tethys to another connection in Settings.

- To turn it off and keep the Worker, run `npx wrangler@4.156.1 secret delete PATH_SECRET`. It answers 503 until a new path is set.
- To remove it, run `npx wrangler@4.156.1 delete` from the `server` folder.

Neither changes the Neynar key. Delete the key at https://dev.neynar.com if nothing else uses it.

## Verify

Run these in one shell. Each `get` must exit 0 and print `true`. It requires HTTP 200 and tests the JSON.

```bash
BASE='https://your-server.example/your-path'
get() { curl -sS -m 40 -w '{"http":%{http_code}}' "$BASE$1" | jq -se ".[1].http == 200 and (.[0] | $2)"; }
```

### Connectivity checks

These are the three reads Tethys runs before saving a URL. They show the server is reachable, answers both kinds of route, and reports the signer nonce that sign-in needs. An empty array passes, and so does a `currentUserNonce` of 0.

```bash
get '/v2/farcaster/feed/following/?fid=1&limit=1&with_recasts=false' '.casts | type == "array"'
get '/v1/userDataByFid?fid=1&user_data_type=USER_DATA_TYPE_USERNAME' '.messages | type == "array"'
get '/v1/signersByFid?fid=1&pageSize=1' '(.currentUserNonce | type == "number") and (.signers | type == "array")'
```

### Compatibility checks

These cover more of what sign-in and the follow list depend on. A server can pass the connectivity checks and still fail here.

```bash
get '/v1/signersByFid?fid=1&pageSize=1' '(.currentUserNonce | type == "number") and (.signers[0].key | startswith("0x"))'
get '/v1/onChainIdRegistryEventByAddress?address=0x7071cfba18280fd0bc1142d98f8e67fb094d9544' '.fid == 1'
get '/v1/linksByFid?fid=1&link_type=follow&pageSize=1' '.messages[0].data.linkBody.targetFid | type == "number"'
get '/v2/farcaster/user/bulk/?fids=1' '.users[0].fid == 1'
```

An unsupported route must print `404`:

```bash
curl -sS -m 15 -o /dev/null -w '%{http_code}\n' "$BASE/v1/notARoute"
```

For a server with a secret path, a wrong path must also print `404`:

```bash
curl -sS -m 15 -o /dev/null -w '%{http_code}\n' "${BASE%/*}/wrong-path/v1/userDataByFid?fid=1&user_data_type=USER_DATA_TYPE_USERNAME"
```

These reads don't cover pagination, `castById`, or `submitMessage`. The test cast in [Steps](#steps) covers the last two.

From the `server` folder, `./check.sh "$BASE"` runs these checks and more in one go. It uses about 500 Neynar credits and posts nothing. Every line should say `ok`.

## Troubleshooting

Run `curl -i "$BASE/v1/signersByFid?fid=1&pageSize=1"` to see the real status and body.

| Tethys says | Usual cause | Next check |
| --- | --- | --- |
| That server can't build a feed | Wrong URL or path segment, or no feed routes (404) | Compare the URL with the saved path segment, then run the first connectivity check |
| That server doesn't answer Snapchain's routes | No node routes, a wrong response shape, or a node older than Snapchain 0.11.9 with no `currentUserNonce` | Run the second and third connectivity checks |
| That server requires a key (401 or 403) | Neynar rejected the key, or the key can't use Snapchain | If feed routes work and `/v1` routes don't, the key lacks Snapchain access. If both fail, set the correct key with `secret put NEYNAR_API_KEY` |
| HTTP 402 | Neynar credits are used up | Check usage at https://dev.neynar.com |
| HTTP 503 | With the body `Server not configured`, a secret is missing | Run `npx wrangler@4.156.1 secret list` and look for `PATH_SECRET` and `NEYNAR_API_KEY` |
| HTTP 500 or higher | The upstream service failed | Retry, then check the Worker with `npx wrangler@4.156.1 tail`, which prints the secret path, so don't share its output |
| Too many requests (429) | Neynar or the server is limiting requests | Wait a minute and retry |
| Couldn't reach that server | DNS, TLS, or no answer within 15 seconds | Run `curl -v -m 15 "$BASE/v1/notARoute"` |

After setup, a node 401, 402, or 403 appears in Tethys as a network problem. Run the checks above to find the real status.

## Server contract

Use this section to build or debug a server that isn't the proxy above.

### Base URL

- HTTPS only, with no username, password, query, or fragment.
- A path is allowed. Trailing slashes are removed.
- Tethys adds `/v2/farcaster` for feed routes and `/v1` for node routes.
- Tethys sends no API key, login, or cookies, and it doesn't follow redirects.

### Feed routes

These follow Neynar's API. Any status other than 200 counts as a failed read.

**`GET /v2/farcaster/feed/following/`** with `fid`, `with_recasts=false`, `limit` (10 or 100), and optional `cursor`. Newest cast first. The trailing slash is part of the path.

```json
{
  "casts": [{
    "hash": "0xabc",
    "text": "@alice hello",
    "timestamp": "2026-11-08T12:00:00.000Z",
    "parent_hash": null,
    "author": { "fid": 3, "username": "dwr" },
    "mentioned_profiles": [{ "username": "alice" }],
    "mentioned_profiles_ranges": [{ "start": 0, "end": 6 }],
    "embeds": [
      { "url": "https://example.com", "metadata": { "content_type": "text/html" } },
      { "cast": { "text": "quoted", "author": { "fid": 2, "username": "bob" } } }
    ]
  }],
  "next": { "cursor": "opaque" }
}
```

- `hash`, `timestamp`, and `author.fid` are required. A cast missing any of them is skipped.
- `timestamp` is ISO 8601. `hash` may omit `0x`.
- Casts with a non-empty `parent_hash` are replies and are left out.
- Omit `next.cursor` or set it to null on the last page. An empty string doesn't end the feed.
- If a mention is already in `text`, its range covers it, and Tethys leaves it alone.
- If a mention isn't written into `text`, give it an empty range (`start` equal to `end`) at its UTF-8 byte offset, and Tethys inserts it.

Tethys shows this cast as `café @alice, hi`. The offset is 6 because `é` takes two bytes.

```json
{
  "text": "café , hi",
  "mentioned_profiles": [{ "username": "alice" }],
  "mentioned_profiles_ranges": [{ "start": 6, "end": 6 }]
}
```

**`GET /v2/farcaster/user/bulk/`** with `fids`, up to 100 comma-separated. Tethys makes up to 5 of these calls at once.

```json
{ "users": [{ "fid": 3, "username": "dwr" }] }
```

### Node routes

These follow Snapchain's HTTP API, with camelCase keys. Signing in needs Snapchain 0.11.9 or later: 0.11.8 added `MESSAGE_TYPE_KEY_ADD`, and 0.11.9 added `currentUserNonce`.

| Route | Query | Fields Tethys reads |
| --- | --- | --- |
| `GET /v1/linksByFid` | `fid`, `link_type=follow`, `pageSize=1000`, optional `pageToken` | `messages[].data.type` (`MESSAGE_TYPE_LINK_ADD`), `messages[].data.linkBody.type` (`follow`), `messages[].data.linkBody.targetFid`, `nextPageToken` |
| `GET /v1/userDataByFid` | `fid`, `user_data_type=USER_DATA_TYPE_USERNAME` | `messages[].data.userDataBody.type`, `messages[].data.userDataBody.value` |
| `GET /v1/signersByFid` | `fid`, `pageSize` (1 or 1000) | See [Signers](#signers) |
| `GET /v1/onChainIdRegistryEventByAddress` | `address` (lowercase `0x` hex) | `fid`, `idRegisterEventBody.to` |
| `GET /v1/castById` | `fid`, `hash` (`0x` hex) | `hash`, `data.fid` |
| `POST /v1/submitMessage` | None. The body is a signed protobuf message, sent as `application/octet-stream` | `hash`, `data.fid` |

- In `linksByFid`, a missing, null, or empty `nextPageToken` ends the list.
- `onChainIdRegistryEventByAddress` answers an unknown address with 404, or with 400 and a body containing `NotFound`.
- `castById` answers a cast that doesn't exist with 404, or with Snapchain's 400 and `status: NotFound` in `error_detail`. Tethys uses this to confirm a deletion.
- `submitMessage` answers 200 with the message's `hash` and `data.fid`.
- Node errors use `{ "message": "..." }` with a real status, or Snapchain's `{ "error": "...", "error_detail": "status: NotFound, message: \"...\"" }`.
- A rejected duplicate uses 409, or a message containing `duplicate` or `already exists`.
- A node 401, 402, or 403 shows in Tethys as a network problem.

### Signers

```json
{
  "signers": [
    {
      "fid": 3,
      "key": "0x1111111111111111111111111111111111111111111111111111111111111111",
      "expiresAt": 1796613810,
      "scopes": ["MESSAGE_TYPE_CAST_ADD", "MESSAGE_TYPE_CAST_REMOVE"]
    },
    {
      "fid": 3,
      "key": "0x2222222222222222222222222222222222222222222222222222222222222222"
    }
  ],
  "currentUserNonce": 2
}
```

- `currentUserNonce` is a required number, and 0 if the account has never added a key this way. Tethys signs a new key with this value plus 1.
- `signers` is required, even when empty.
- `expiresAt` is in Unix seconds. Without it, the key doesn't expire.
- `scopes` lists Snapchain `MessageType` names as strings. Without it, the key can make any kind of message. If it's present without `MESSAGE_TYPE_CAST_REMOVE`, Tethys treats the key as unable to delete.

### Signed messages

`submitMessage` receives a `Message` as defined in Snapchain's [`message.proto`](https://github.com/farcasterxyz/snapchain/blob/main/proto/definitions/message.proto). Tethys sends `MESSAGE_TYPE_CAST_ADD`, `MESSAGE_TYPE_CAST_REMOVE`, and `MESSAGE_TYPE_KEY_ADD`, and on Sign Out a `MESSAGE_TYPE_KEY_REMOVE` in which the posting key removes itself. Tethys doesn't wait for that last answer, so a node without it only means the key stays until it expires. Forward the bytes unchanged, because the hash and signature cover them.

### Timeouts

| Request | Seconds |
| --- | --- |
| Feed routes and `linksByFid` | 15 |
| Other node reads | 10 |
| `onChainIdRegistryEventByAddress` | 45 |
| `castById` | 3 to 5 |
| `submitMessage` | 6 for a cast, 10 for a deletion, 20 for a new key |
