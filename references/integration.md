# Antigravity Auth — Integration Reference

How to integrate the Antigravity Auth System (OAuth 2.0 Authorization Code +
PKCE S256, Google-account / Antigravity-style CLI sign-in) into any repo.

Source of truth for everything below:
`~/workspace/your_files/antigravity-auth-system/` — `README.md`,
`src/index.js`, `src/index.d.ts`, `examples/basic.mjs`.

Facts about the module:

- Zero dependencies, Node.js >= 18, ESM, TypeScript declarations included.
- Clean-room implementation from public OAuth 2.0 / PKCE standards
  (RFC 6749, RFC 7636, RFC 8252 loopback flow). No code copied from
  antigem/antigem (GPLv3) — see the module's `NOTICE.md`.
- **No client IDs, secrets, or tokens are bundled.** You must register your
  own OAuth client and use your own client ID.
- Defaults to Google's endpoints; other providers work by overriding the
  endpoint options.
- HTTPS-only endpoints (loopback HTTP allowed only when explicitly enabled
  for tests).

Public exports (`src/index.js`):

```js
import {
  OAuthClient, GOOGLE_DEFAULTS,          // from './oauth.js'
  AuthSession,                           // from './session.js'
  MemoryTokenStore, FileTokenStore,      // from './storage.js'
  startLoopbackListener,                 // from './loopback.js'
  createPkce, generateCodeVerifier,      // from './pkce.js'
  codeChallengeS256, generateState,
  AuthError, ReauthRequiredError, redact // from './errors.js'
} from 'antigravity-auth-system';
```

---

## 1. Integration steps (any repo)

### Step 1 — Add the module to your repo

The module is standalone with zero dependencies. Pick whichever fits the
target repo:

- **Vendor it:** copy the `antigravity-auth-system` folder into your repo
  (keep `LICENSE` and `NOTICE.md` with it), then import by relative path —
  this is exactly how `examples/basic.mjs` does it:

  ```js
  import { OAuthClient, AuthSession, FileTokenStore, startLoopbackListener }
    from '../src/index.js'; // adjust to your relative path
  ```

- **As a package:** if the module is installed/linked as a package, import by
  name (the README quick-start form):

  ```js
  import { OAuthClient, AuthSession, FileTokenStore, startLoopbackListener }
    from 'antigravity-auth-system';
  ```

Requirements: Node.js >= 18, ESM (`"type": "module"` or `.mjs` files).
TypeScript consumers get types from `src/index.d.ts` automatically.

### Step 2 — Register your own OAuth client

1. Create an OAuth 2.0 client in Google Cloud Console (or your provider).
2. Add your redirect URI:
   - Desktop/CLI loopback flow: the listener binds `127.0.0.1` on an
     ephemeral port, so register the loopback redirect your provider
     expects for native/CLI apps.
   - Manual/headless mode: register the fixed `redirectUri` you will use
     (e.g. `https://your.app/callback`).
3. Request only the scopes you need. The README example uses
   `['openid', 'email', 'profile']`; `GOOGLE_DEFAULTS.scopes` holds the
   built-in default scope list.

Never reuse someone else's client ID, and never ship a client secret in a
public/native app (see `ANTIGRAVITY_CLIENT_SECRET` below).

### Step 3 — Configure environment variables

See the env var table in §2. At minimum set `ANTIGRAVITY_CLIENT_ID`.
The library itself does not read env vars for you in the programmatic API —
your code reads them and passes values into `OAuthClient` (as
`examples/basic.mjs` does with `process.env.ANTIGRAVITY_CLIENT_ID`). The
bundled CLI (`src/cli.js`) reads them directly.

### Step 4 — Keep secrets and tokens out of git

Add to your repo's `.gitignore` (mirroring the module's own guidance):

```gitignore
.auth/
.env
```

Never commit tokens, client secrets, or `.auth/` directories.

### Step 5 — Wire up a session

Create one `AuthSession` per account slot (see §5 for multi-account).
A small factory keeps construction in one place:

```js
import { OAuthClient, AuthSession, FileTokenStore, startLoopbackListener }
  from 'antigravity-auth-system';

// Loopback (desktop/CLI) variant: listener first, because the client's
// redirectUri comes from the listener.
export async function createLoopbackSession() {
  const listener = await startLoopbackListener();
  const client = new OAuthClient({
    clientId: process.env.ANTIGRAVITY_CLIENT_ID, // your own OAuth client
    redirectUri: listener.redirectUri,
    scopes: ['openid', 'email', 'profile'],
  });
  const session = new AuthSession({
    client,
    store: new FileTokenStore('./.auth'),
  });
  return { listener, session };
}
```

### Step 6 — Verify

- In the module repo: `npm test` (11 tests, `node:test`, no network).
- In your repo: run login → status → an authenticated call → logout
  (§3), and confirm `status()` output contains no token values.

---

## 2. Environment variables

Exact names as they appear in the source (`README.md` + `examples/basic.mjs`).
No other `ANTIGRAVITY_*` variables exist in the source — do not invent more.

| Variable | Required | Used by | Meaning |
|---|---|---|---|
| `ANTIGRAVITY_CLIENT_ID` | Yes | Your code (`examples/basic.mjs`) and the CLI | Your own OAuth client ID. Passed to `new OAuthClient({ clientId: ... })`. |
| `ANTIGRAVITY_CLIENT_SECRET` | No | CLI (README: "Optional env") | Confidential clients only. **Never ship a secret in a public/native app.** Programmatically this is the `clientSecret` option on `OAuthClient`. |
| `ANTIGRAVITY_REDIRECT_URI` | No | CLI headless login | Fixed redirect URI for manual/headless mode, e.g. `https://your.app/callback`. Programmatically this is the `redirectUri` option on `OAuthClient`. |
| `ANTIGRAVITY_AUTH_DIR` | No | CLI (README: "Optional env") | Directory for stored auth tokens. Programmatically this is the directory you pass to `new FileTokenStore(dir)` (example uses `'./.auth'`). |

CLI usage from the README:

```bash
export ANTIGRAVITY_CLIENT_ID="your-client-id"
node src/cli.js login     # loopback flow
node src/cli.js status
node src/cli.js logout
# Headless: ANTIGRAVITY_REDIRECT_URI="https://your.app/callback" node src/cli.js login
```

---

## 3. API usage

### 3.1 Login — loopback flow (desktop/CLI)

This is the README quick start / `examples/basic.mjs` flow. Order matters:
start the listener first (it provides `redirectUri`), build the client and
session, print the authorization URL from `startLogin()`, then hand the
callback to `completeLogin()`.

```js
import { OAuthClient, AuthSession, FileTokenStore, startLoopbackListener }
  from 'antigravity-auth-system';

const listener = await startLoopbackListener();
const client = new OAuthClient({
  clientId: process.env.ANTIGRAVITY_CLIENT_ID, // your own OAuth client
  redirectUri: listener.redirectUri,
  scopes: ['openid', 'email', 'profile'],
});
const session = new AuthSession({
  client,
  store: new FileTokenStore('./.auth'),
});

console.log('Open:', session.startLogin());
await session.completeLogin(await listener.waitForCallback());
console.log(await session.status());          // no secrets
const token = await session.getAccessToken(); // auto-refreshes
await session.logout();
```

Notes:

- `startLoopbackListener(opts?)` accepts `{ path?, timeoutMs? }` and
  resolves to `{ redirectUri, waitForCallback(), close() }`.
  `waitForCallback()` resolves with the callback input string you pass to
  `completeLogin()`.
- The pending flow is protected by PKCE S256 + `state` CSRF check
  (timing-safe compare), has a **10-minute TTL**, and is **single-use**.
  Call `completeLogin()` on the same `AuthSession` instance that called
  `startLogin()`, within that window.

### 3.2 Login — manual/headless mode

Use a fixed `redirectUri` registered on your OAuth client, print
`session.startLogin()`, then pass the pasted authorization code **or** the
full redirect URL to `session.completeLogin(input)`:

```js
import { OAuthClient, AuthSession, FileTokenStore } from 'antigravity-auth-system';

const client = new OAuthClient({
  clientId: process.env.ANTIGRAVITY_CLIENT_ID,
  redirectUri: process.env.ANTIGRAVITY_REDIRECT_URI, // e.g. https://your.app/callback
  scopes: ['openid', 'email', 'profile'],
});
const session = new AuthSession({ client, store: new FileTokenStore('./.auth') });

console.log('Open this URL and sign in:\n', session.startLogin());
// ... read a line from stdin / your UI: authorization code or full redirect URL
await session.completeLogin(pastedInput);
console.log(await session.status());
```

### 3.3 Status

```js
const status = await session.status();
console.log(status); // safe to log/display — never exposes token values
```

Use `status()` for "am I logged in?" UI/CLI output. Never print raw tokens;
if you must log something token-shaped, run it through `redact(value)` first.

### 3.4 Getting an access token (auto-refresh)

```js
const token = await session.getAccessToken(); // auto-refreshes when needed

const res = await fetch('https://your-api.example.com/me', {
  headers: { Authorization: `Bearer ${token}` },
});
```

Refresh behaviour built into the session:

- Automatic refresh with a 60-second safety margin before expiry
  (tunable via the `refreshMarginMs` session option).
- Concurrent refreshes are deduped (parallel `getAccessToken()` calls share
  one refresh).
- Refresh-token rotation is supported (a rotated refresh token replaces the
  stored one).
- `invalid_grant` on refresh → storage is cleared and
  `ReauthRequiredError` is thrown (user must log in again).
- Transient 5xx/network errors keep the stored tokens so a later retry can
  succeed.

### 3.5 Logout

```js
await session.logout();
```

- Best-effort remote revoke + local storage clear.
- Local clear **always** succeeds, even if the remote revoke fails.
- Idempotent — calling it when already logged out is fine.
- `logout({ revoke: false })` skips the remote revoke and only clears
  local storage (option exists in the type declarations).

### 3.6 `OAuthClient` options (full surface)

From `src/index.d.ts` (`OAuthConfig`):

```ts
interface OAuthConfig {
  clientId: string;                 // required — your own OAuth client
  clientSecret?: string;            // confidential clients only
  redirectUri: string;              // required — loopback or fixed URI
  scopes?: string[];                // e.g. ['openid', 'email', 'profile']
  authorizationEndpoint?: string;   // override for non-Google providers
  tokenEndpoint?: string;           // override for non-Google providers
  revokeEndpoint?: string;          // override for non-Google providers
  fetch?: typeof fetch;             // injectable fetch (tests/custom agents)
  now?: () => number;               // injectable clock (tests)
  allowInsecureLoopback?: boolean;  // loopback HTTP — tests only
  extraAuthParams?: Record<string, string>; // extra authorization URL params
}
```

Lower-level client methods (normally you only need `AuthSession`):
`startFlow()`, `parseCallback(input, pending, opts?)`,
`exchangeCode(code, pending)`, `refresh(refreshToken)`, `revoke(token)`.
`GOOGLE_DEFAULTS` exposes the default
`{ authorizationEndpoint, tokenEndpoint, revokeEndpoint, scopes }`.

### 3.7 `AuthSession` options

From `src/index.d.ts`:

```ts
new AuthSession({
  client,              // OAuthClient — required
  store,               // TokenStore — optional (see §4)
  slot,                // string — multi-account slot name (see §5)
  refreshMarginMs,     // number — refresh safety margin (default behaviour: 60s)
  now,                 // () => number — injectable clock (tests)
})
```

Methods: `startLogin(): string`,
`completeLogin(input: string): Promise<object>`,
`status(): Promise<object>`, `getAccessToken(): Promise<string>`,
`logout(opts?: { revoke?: boolean }): Promise<object>`.

### 3.8 PKCE helpers (if you build your own flow)

```js
import { createPkce, generateCodeVerifier, codeChallengeS256, generateState }
  from 'antigravity-auth-system';

const { codeVerifier, codeChallenge, method } = createPkce(); // method: 'S256'
```

---

## 4. Storage adapters

Token storage is pluggable via the `TokenStore` interface:

```ts
interface TokenSet {
  accessToken: string;
  refreshToken: string | null;
  idToken: string | null;
  tokenType: string;
  scope: string;
  expiresAt: number;
  obtainedAt: number;
}

interface TokenStore {
  get(slot?: string): Promise<TokenSet | null>;
  set(tokens: TokenSet, slot?: string): Promise<void>;
  delete(slot?: string): Promise<void>;
}
```

### Built-in adapters

| Adapter | Constructor | Use when |
|---|---|---|
| `FileTokenStore` | `new FileTokenStore('./.auth')` | CLIs / desktop tools — the safe default. Directory `0700`, token file `0600`, atomic tmp+rename writes, corrupt file = treated as logged out. |
| `MemoryTokenStore` | `new MemoryTokenStore()` | Tests, ephemeral processes, or when tokens must never touch disk. Tokens vanish on process exit. |

```js
import { MemoryTokenStore, FileTokenStore } from 'antigravity-auth-system';

const fileStore = new FileTokenStore('./.auth'); // or process.env.ANTIGRAVITY_AUTH_DIR
const memoryStore = new MemoryTokenStore();
```

`store` is optional in `AuthSession` options; pass one explicitly so you
control where tokens live.

### Custom adapter (e.g. OS keychain)

Implement the three `TokenStore` methods against your backend. Per the
README security notes, prefer an OS keychain adapter in production desktop
apps; the file store is the safe default for CLIs.

```js
class KeychainTokenStore {
  async get(slot = 'default') { /* return TokenSet | null */ }
  async set(tokens, slot = 'default') { /* persist TokenSet */ }
  async delete(slot = 'default') { /* remove entry */ }
}

const session = new AuthSession({ client, store: new KeychainTokenStore() });
```

Whatever the backend: tokens are bearer credentials — anyone holding the
refresh token can act as the account until it is revoked. Store them with
the same care as passwords, and never commit them.

---

## 5. Multi-account slots

Both the store methods and `AuthSession` accept a `slot` name, so one store
can hold several accounts. Create one session per slot:

```js
const store = new FileTokenStore('./.auth');

const personal = new AuthSession({ client, store, slot: 'personal' });
const work = new AuthSession({ client, store, slot: 'work' });

await personal.logout(); // clears only the 'personal' slot
```

---

## 6. Error handling

Error types exported by the module:

```ts
class AuthError extends Error {
  code: string;
  status: number | null;   // HTTP status when the failure came from the provider
  retryable: boolean;      // true for transient failures worth retrying
}
class ReauthRequiredError extends AuthError {} // stored grant is dead — log in again
```

Recommended handling around token use:

```js
import { AuthError, ReauthRequiredError } from 'antigravity-auth-system';

try {
  const token = await session.getAccessToken();
  // ... use token
} catch (err) {
  if (err instanceof ReauthRequiredError) {
    // invalid_grant: storage already cleared by the session.
    // Send the user through login again (§3.1 / §3.2).
    console.error('Session expired — please log in again.');
  } else if (err instanceof AuthError && err.retryable) {
    // Transient 5xx/network failure: tokens are kept for retry.
    // Back off and retry later; do NOT force a re-login.
    console.error(`Temporary auth failure (${err.code}), retry later.`);
  } else if (err instanceof AuthError) {
    console.error(`Auth failed: ${err.code} (status ${err.status})`);
  } else {
    throw err;
  }
}
```

Rules of thumb, matching the module's built-in behaviour:

- **`ReauthRequiredError`** → the refresh token was rejected
  (`invalid_grant`), storage has already been cleared; the only fix is a
  fresh `startLogin()` / `completeLogin()` round.
- **`AuthError` with `retryable: true`** → transient provider/network
  problem; stored tokens are preserved, retry with backoff.
- **Login-flow errors** (bad/expired `state`, flow older than the 10-minute
  TTL, replayed callback) → discard the attempt and call `startLogin()`
  again for a fresh authorization URL; pending flows are single-use.
- **Logout never throws for local clear** — it always succeeds locally and
  is idempotent, so no try/catch is needed around it for cleanup paths.
- **Logging:** never log token values. `status()` is secret-free by design;
  use `redact(value)` for anything else that might contain a secret.

---

## 7. Security checklist for integrators

- [ ] Your own OAuth client registered; no borrowed client IDs.
- [ ] `ANTIGRAVITY_CLIENT_SECRET` unset for public/native apps
      (confidential clients only, server-side).
- [ ] Only the scopes you need are requested.
- [ ] `.auth/` and `.env` are gitignored; no tokens/secrets committed.
- [ ] Production desktop app: OS keychain `TokenStore` adapter preferred
      over the file store.
- [ ] `allowInsecureLoopback` left off outside tests; endpoints stay HTTPS.
- [ ] `ReauthRequiredError` routes the user back to login;
      retryable errors back off instead of forcing re-login.
- [ ] Nothing token-shaped is logged (`status()` / `redact()` only).
