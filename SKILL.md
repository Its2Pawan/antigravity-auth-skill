---
name: antigravity-auth
description: "Antigravity/Google OAuth 2.0 Authorization Code + PKCE (S256) auth + code generation system for CLI/desktop sign-in. Use jab Antigravity auth, Google OAuth PKCE login, login/status/logout CLI, token storage (0600 file store), access-token refresh/rotation, loopback ya headless/manual callback, Antigravity/Gemini codegen se Muse tokens bachana, agy CLI headless, Gemini API ya Vertex code generation, ya is auth module ko kisi repo/project me integrate karna ho."
version: 1.1.0
---

# Antigravity Auth

Clean-room, zero-dependency OAuth 2.0 Authorization Code + PKCE (S256) module
for Antigravity-style CLI sign-in (Google account by default). Node.js >= 18,
ESM, TypeScript declarations included. Source package:
`antigravity-auth-system` v1.0.0 (`~/workspace/your_files/antigravity-auth-system/`).

> Clean-room: public OAuth/PKCE standards (RFC 6749, 7636, 8252) se scratch
> likha gaya hai — kisi GPL project ka code copy nahi. Apna OAuth client
> register karo, apna client ID use karo; koi client ID/secret/token bundled nahi hai.

## Kab use karein

- CLI/desktop app me Google (ya koi OAuth provider) sign-in lagana ho.
- `login | status | logout` flow, loopback redirect (`127.0.0.1`, ephemeral port)
  ya headless/manual mode (code ya full redirect URL paste) chahiye ho.
- Token storage, auto-refresh, refresh-token rotation, ya revoke handle karna ho.
- Is module ko kisi existing repo me integrate/vendor karna ho.
- Mat use karo: server-side confidential web login jahan session cookies hi
  kaafi hain, ya jahan provider ka official SDK mandatory ho.

## Quick start

```js
import { OAuthClient, AuthSession, FileTokenStore, startLoopbackListener }
  from 'antigravity-auth-system';

const listener = await startLoopbackListener();
const client = new OAuthClient({
  clientId: process.env.ANTIGRAVITY_CLIENT_ID, // apna OAuth client
  redirectUri: listener.redirectUri,
  scopes: ['openid', 'email', 'profile'],
});
const session = new AuthSession({
  client,
  store: new FileTokenStore('./.auth'),
});

console.log('Open:', session.startLogin());
await session.completeLogin(await listener.waitForCallback());
console.log(await session.status());          // secrets expose nahi hote
const token = await session.getAccessToken(); // auto-refresh
await session.logout();
```

Headless/manual: OAuth client par registered fixed `redirectUri` use karo,
`session.startLogin()` print karo, phir pasted code/redirect URL
`session.completeLogin(input)` ko do.

Google Cloud Console (ya provider) me OAuth 2.0 client banao, loopback/manual
redirect URI add karo, sirf zaroori scopes maango. Dusre provider ke liye
`authorizationEndpoint` / `tokenEndpoint` / `revokeEndpoint` override karo
(defaults: `GOOGLE_DEFAULTS`).

## CLI

```bash
export ANTIGRAVITY_CLIENT_ID="your-client-id"
node src/cli.js login     # loopback flow (bin: antigravity-auth)
node src/cli.js status
node src/cli.js logout
# Headless: ANTIGRAVITY_REDIRECT_URI="https://your.app/callback" node src/cli.js login
```

Optional env: `ANTIGRAVITY_CLIENT_SECRET` (sirf confidential clients —
public/native app me secret kabhi ship mat karo), `ANTIGRAVITY_AUTH_DIR`.

## API summary

- `OAuthClient(config)` — `startFlow()`, `parseCallback(input, pending)`,
  `exchangeCode(code, pending)`, `refresh(refreshToken)`, `revoke(token)`.
  Config: `clientId`, `redirectUri`, `scopes?`, endpoints?, `fetch?`, `now?`,
  `extraAuthParams?`.
- `AuthSession({ client, store?, slot?, refreshMarginMs? })` —
  `startLogin(): string`, `completeLogin(input)`, `status()` (no secrets),
  `getAccessToken()` (60s margin par auto-refresh, concurrent dedupe),
  `logout({ revoke? })` (best-effort remote revoke, local clear hamesha, idempotent).
- `FileTokenStore(dir)` / `MemoryTokenStore` — pluggable `TokenStore`
  (`get/set/delete(slot?)`), multi-account slots. Production desktop me
  OS-keychain adapter prefer karo.
- `startLoopbackListener({ path?, timeoutMs? })` →
  `{ redirectUri, waitForCallback(), close() }`.
- PKCE helpers: `createPkce()`, `generateCodeVerifier()`,
  `codeChallengeS256(verifier)`, `generateState()`.
- Errors: `AuthError` (`code`, `status`, `retryable`), `ReauthRequiredError`
  (`invalid_grant` par storage clear + re-login), `redact(value)` secret
  redaction ke liye. Transient 5xx/network par tokens retry ke liye bache rehte hain.

## Security rules

- **No secrets in chat/repo:** tokens, client secrets, `.auth/` kabhi commit
  mat karo (`.gitignore` check karo); chat me secret/token paste mat maango —
  env vars ya secure entry use karo.
- **PKCE S256 mandatory:** plain method kabhi nahi; har flow fresh verifier.
- **`state` CSRF protection:** timing-safe compare, 10-minute flow TTL,
  single-use pending flow — callback par state mismatch = reject.
- **0600 storage:** `FileTokenStore` dir `0700`, file `0600`, atomic
  tmp+rename; corrupt file = logged out. Permissions loose mat karo.
- HTTPS-only endpoints; loopback HTTP sirf explicitly enabled test mode me.
- `status()`/logs me token values kabhi print mat karo — `redact()` use karo.
- Refresh token = bearer credential: leak ho to turant revoke + re-login.
- Sirf minimum scopes maango; apna hi OAuth client ID use karo, kisi aur
  app ka client ID/secret reuse mat karo.

## Code system (tokens bachao)

Code-heavy kaam Antigravity/Gemini ko route karo, Muse spec + judge +
verify kare. Detail: `references/code-system.md`.

- Route 1: `agy -p 'task' --output-format json` headless (plan quota).
- Route 2: Gemini API key (`GEMINI_API_KEY`, `generateContent`).
- Route 3: Vertex AI OAuth (`cloud-platform` scope, dedicated project).
- Internal `cloudcode-pa`/`v1internal` API token se use mat karo —
  unofficial hai, Terms risk hai. Current identity token
  (`openid email profile`) codegen ke liye kaafi nahi.
- Workflow: intake -> context pack (secret scan) -> generate ->
  staging verify (syntax/lint/tests) -> judge -> apply. Generated code
  verification pass hue bina apply nahi.

## References

- `references/code-system.md` — codegen routes, workflow, gates, fallback
- `references/security.md` — PKCE, storage, scopes, redaction
- `references/integration.md` — repo integration, env vars, API examples
- `references/cli.md` — login/status/logout, headless mode
- Source package: `~/workspace/your_files/antigravity-auth-system/`
  (`README.md`, `NOTICE.md` clean-room provenance, `LICENSE` MIT)
- Entry/types: `src/index.js`, `src/index.d.ts`
- Core files: `src/oauth.js`, `src/session.js`, `src/storage.js`,
  `src/loopback.js`, `src/pkce.js`, `src/errors.js`, `src/cli.js`
- Example: `examples/basic.mjs` · Tests: `npm test` (11 tests, `node:test`, no network)
- Standards: RFC 6749 (OAuth 2.0), RFC 7636 (PKCE), RFC 8252 (native/loopback)

Built by Pawan Kumar (Its2Pawan) — Vibe Coder.
