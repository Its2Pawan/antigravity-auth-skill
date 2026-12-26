# Antigravity Auth — CLI Reference

Clean-room OAuth 2.0 Authorization Code + PKCE sign-in CLI.
Source: `src/cli.js` (bin name `antigravity-auth`, Node >= 18, ESM).

## Usage

```bash
antigravity-auth <login|status|logout>
# or, from a checkout:
node src/cli.js <login|status|logout>
```

- No argument defaults to `status`.
- There are **no flags / options** — the CLI reads only the first positional
  argument (`process.argv[2]`) plus environment variables. `--help`, `-h`,
  `--json`, etc. are not supported; any unknown command prints
  `Usage: antigravity-auth <login|status|logout>` to stderr and exits `2`.
- All configuration is via environment variables (see below).
- `status`, `logout`, and a completed `login` print pretty-printed JSON to
  stdout. Token values are never printed.

## Environment variables

| Variable | Required | Default | Purpose |
|---|---|---|---|
| `ANTIGRAVITY_CLIENT_ID` | Yes | — | Client ID from your own OAuth registration. Missing/empty → error on stderr, exit `2`, for every command. |
| `ANTIGRAVITY_CLIENT_SECRET` | No | unset | Only for confidential clients. Omit for public/PKCE-only clients; empty string is treated as unset. |
| `ANTIGRAVITY_AUTH_DIR` | No | `~/.antigravity-auth` | Directory for the file token store. |
| `ANTIGRAVITY_REDIRECT_URI` | No | loopback (login) / `http://127.0.0.1/callback` (status, logout) | Setting this switches `login` to manual/headless mode (see below). Must exactly match a redirect URI registered for your OAuth client. |

Copy `templates/env.example` to `.env` (or export the variables in your shell)
and fill in your own values. Never commit a filled-in `.env`, and never paste
real client secrets or tokens into chat, issues, or logs.

Example (placeholders only):

```bash
export ANTIGRAVITY_CLIENT_ID="your-client-id"
# export ANTIGRAVITY_CLIENT_SECRET="your-client-secret"   # confidential clients only
# export ANTIGRAVITY_AUTH_DIR="$HOME/.antigravity-auth"
antigravity-auth status
```

## Commands

### `login` — desktop / loopback mode (default)

```bash
antigravity-auth login
```

Used when `ANTIGRAVITY_REDIRECT_URI` is **not** set.

1. Starts a loopback listener bound to `127.0.0.1` on an ephemeral port,
   path `/callback` (redirect URI `http://127.0.0.1:<port>/callback`).
   Your OAuth registration must allow loopback redirect URIs.
2. Prints `Open this URL and sign in:` followed by the authorization URL.
   Open it in a browser and sign in.
3. The browser redirects to the loopback listener, which shows
   "Signed in — You can close this tab and return to the app.", captures the
   callback once, and closes.
4. The CLI exchanges the code (PKCE), stores tokens in
   `ANTIGRAVITY_AUTH_DIR`, and prints the status JSON.

The listener waits up to 5 minutes; on timeout login fails with
`login_timeout`. Requires a machine where the browser can reach
`127.0.0.1` on the same host as the CLI.

### `login` — manual / headless mode

```bash
export ANTIGRAVITY_REDIRECT_URI="https://your-registered-redirect.example/callback"
antigravity-auth login
```

Used when `ANTIGRAVITY_REDIRECT_URI` **is** set. For SSH sessions, containers,
CI, remote servers, or any host without a local browser.

1. Prints `Open this URL and sign in:` followed by the authorization URL.
   Open it in a browser on any device and sign in.
2. After sign-in the browser is redirected to your registered redirect URI
   (the page itself may fail to load — that is fine).
3. At the prompt `Paste authorization code or redirect URL:`, paste either:
   - the full redirect URL from the browser address bar, or
   - just the authorization `code` value.
4. The CLI exchanges the code (PKCE), stores tokens, and prints the status JSON.

Notes:

- The pending login (PKCE verifier + state) lives only in that CLI process
  and is single-use — complete the paste in the same run; if it fails,
  re-run `login` for a fresh URL/code.
- Authorization codes are short-lived; paste promptly.
- The redirect URI must match the registered one exactly, or the provider
  will reject the request before you ever get a code.

### `status`

```bash
antigravity-auth status
# same as running with no argument:
antigravity-auth
```

Reads the stored tokens and prints JSON. Never prints token values.

Signed out:

```json
{
  "signedIn": false,
  "slot": "default"
}
```

Signed in:

```json
{
  "signedIn": true,
  "slot": "default",
  "expiresAt": 1735689600000,
  "expired": false,
  "hasRefreshToken": true,
  "scope": "openid email profile"
}
```

- `expiresAt` — access-token expiry, epoch milliseconds (or `null`).
- `expired` — whether the access token is already past expiry. An expired
  access token with `hasRefreshToken: true` can still be refreshed by the
  library (`getAccessToken()`); the CLI itself does not refresh on `status`.
- `scope` — granted scope string, or `null`.

### `logout`

```bash
antigravity-auth logout
```

Deletes the stored tokens for the default slot and, if tokens were present,
revokes the refresh token (falling back to the access token) with the
provider. Prints:

```json
{
  "signedIn": false,
  "slot": "default"
}
```

Safe to run when already signed out.

## Exit codes & errors

| Situation | Behaviour |
|---|---|
| Success | Exit `0`, JSON (or login URL + JSON) on stdout. |
| `ANTIGRAVITY_CLIENT_ID` missing/empty | `Set ANTIGRAVITY_CLIENT_ID from your own OAuth registration.` on stderr, exit `2`. |
| Unknown command (including `--help`) | `Usage: antigravity-auth <login|status|logout>` on stderr, exit `2`. |
| Login timeout (loopback, 5 min), bad/expired code, state mismatch, provider error | Error thrown from the auth library; no tokens stored; re-run `login`. |

## Quick recipes

```bash
# Desktop sign-in, check, sign out
export ANTIGRAVITY_CLIENT_ID="your-client-id"
antigravity-auth login
antigravity-auth status
antigravity-auth logout

# Headless / SSH sign-in with a registered redirect URI
export ANTIGRAVITY_CLIENT_ID="your-client-id"
export ANTIGRAVITY_REDIRECT_URI="https://your-registered-redirect.example/callback"
antigravity-auth login        # open URL elsewhere, paste code or redirect URL back

# Separate token store (e.g. per project / per account)
ANTIGRAVITY_AUTH_DIR="$HOME/.antigravity-auth-work" antigravity-auth status
```
