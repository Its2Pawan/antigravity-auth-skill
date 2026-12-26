# Security Reference — Antigravity Auth (OAuth 2.0 + PKCE)

Clean-room implementation of OAuth 2.0 Authorization Code + PKCE sign-in for an
Antigravity-style CLI, based on RFC 6749 / RFC 7636 / RFC 8252 and public
provider documentation. Source modules: `src/oauth.js`, `src/pkce.js`,
`src/storage.js`, `NOTICE.md` (in `antigravity-auth-system`).

## 1. PKCE — S256 only (RFC 7636)

- Always use `code_challenge_method=S256`. Never use `plain`.
- `code_verifier`: cryptographically random bytes (`node:crypto.randomBytes`),
  64 bytes by default (allowed range 32–96 bytes), base64url-encoded
  (`generateCodeVerifier` in `pkce.js`).
- `code_challenge = base64url(SHA-256(code_verifier))` (`codeChallengeS256`).
  Only the challenge goes in the authorization URL; the verifier is sent once,
  directly to the token endpoint during code exchange.
- Keep the pending flow (`{ state, codeVerifier, createdAt }`) **in memory
  only**. Never log, persist, or transmit the `code_verifier` anywhere else.
- A verifier is single-use and short-lived: the pending flow expires after
  10 minutes by default (`flow_expired`); start a fresh flow instead of
  reusing an old verifier/state pair.
- PKCE is what protects a public (installed/CLI) client against authorization
  code interception — it replaces the client secret for this client type
  (see §7).

## 2. State — CSRF protection

- `state` is 32 random bytes, base64url-encoded (`generateState`), generated
  fresh for every flow and sent in the authorization request.
- On callback, compare the returned `state` with the pending one using a
  constant-time comparison (`safeEqual` → `crypto.timingSafeEqual`, with a
  length and non-empty check). Mismatch → reject with `state_mismatch`;
  never exchange the code.
- If the provider returns an `error` parameter (e.g. user denied consent),
  surface `authorization_denied` and abort — do not fall through to exchange.
- Prefer the full redirect URL (or loopback callback, §3) so `state` can be
  verified. A bare pasted code carries no `state` to check, so treat manual
  paste as a fallback path only, and still enforce the pending-flow TTL.

## 3. Loopback redirect — 127.0.0.1 (RFC 8252)

- For CLI/installed apps, receive the callback on a loopback redirect:
  `http://127.0.0.1:<port>/...`. Bind the temporary listener to
  `127.0.0.1` **only** — never `0.0.0.0` or a LAN interface.
- Prefer the literal `127.0.0.1` over the hostname `localhost`: it avoids
  DNS resolution surprises and name-based rebinding tricks.
- Use an ephemeral/random free port where the provider allows loopback port
  flexibility, handle exactly one callback request, then close the listener
  immediately (with a timeout so it never lingers).
- Validate `state` (§2) on the loopback callback before exchanging the code,
  and return a minimal static page — never echo the code or tokens into the
  browser response.
- Endpoint validation (`assertEndpoint` in `oauth.js`): authorization, token,
  and revoke endpoints must be `https:`. Plain `http:` is accepted only when
  `allowInsecureLoopback` is explicitly enabled **and** the host is loopback
  (`127.0.0.1`, `localhost`, or `::1`) — that exception exists for local
  testing/mock providers, not for real provider traffic.

## 4. Token storage — 0700 / 0600

`FileTokenStore` (`storage.js`) rules:

- Storage directory mode `0700`, token file mode `0600` — owner read/write
  only. Permissions are re-applied with `chmod` after creation/rename, so a
  pre-existing loose-permission directory or file gets tightened.
- Writes are atomic: write to a randomly suffixed temp file
  (`<slot>.json.<random>.tmp`, mode `0600`), then `rename` over the target.
  A crash mid-write never leaves a truncated token file.
- One JSON file per slot; slot names are restricted to
  `^[A-Za-z0-9_-]{1,64}$`, which blocks path traversal (`../`) through a
  crafted slot name.
- Missing or corrupt token file = logged out (`get` returns `null`), never a
  crash and never a partially trusted token.
- `MemoryTokenStore` keeps tokens in process memory only — prefer it for
  short-lived runs/tests where persistence is not needed.
- Never commit token files to git (gitignore the store directory), never put
  tokens in env files that get shared, and never copy them into logs,
  issues, or chat. Where available, an OS keychain/secret service is a
  stronger store than a file; the 0700/0600 file store is the portable
  baseline.

## 5. Refresh tokens and rotation

- The authorization request uses `access_type=offline` + `prompt=consent` so
  the provider issues a refresh token.
- Rotation contract: a refresh response **may** contain a new
  `refresh_token`, or none at all (`oauth.js` returns
  `refreshToken: data.refresh_token ?? null`).
  - If a new refresh token is returned, replace the stored one immediately
    and atomically (§4) — the old one may already be invalidated.
  - If `null` is returned, **keep the existing stored refresh token**;
    never overwrite it with `null` or you will silently log the user out.
- Serialize refreshes (single-flight): concurrent refreshes with the same
  rotating token can invalidate each other and trigger `invalid_grant`.
  One in-flight refresh at a time; other callers wait for its result.
- Track `expiresAt` from `expires_in` and refresh proactively shortly before
  expiry (small clock-skew margin), not after a failed API call.
- On logout, best-effort `revoke()` the token at the provider, then delete
  the local store regardless of whether revocation succeeded — local logout
  must always succeed.

## 6. `invalid_grant` — terminal, re-authenticate

- `invalid_grant` from the token endpoint means the grant is expired,
  revoked, already redeemed, or the refresh token was rotated away.
  `oauth.js` maps it to `ReauthRequiredError` ("Grant expired or revoked,
  sign in again").
- Do **not** retry `invalid_grant` in a loop — it will not recover. Clear
  the stored tokens for that slot and send the user through a fresh
  sign-in flow (§1–§3).
- Distinguish it from transient failures: network errors and HTTP 5xx are
  `retryable` (back off and retry); `invalid_grant` and other 4xx provider
  errors are terminal for that grant.
- Common causes to check before blaming the user: refresh-token rotation
  race (§5), token revoked in the provider account, consent withdrawn, or
  a long-unused refresh token expiring.

## 7. Redaction — secrets never reach logs

- Provider error strings and network error messages pass through `redact()`
  before being put in an `AuthError` message (`oauth.js`); error **codes**
  and HTTP status are safe to log, raw payloads are not.
- Never log or print: authorization `code`, `code_verifier`, `state`,
  `access_token`, `refresh_token`, `id_token`, `client_secret`, the
  `Authorization` header, or a full callback URL (it contains code + state).
- When debugging, log shape only: endpoint host, error code, HTTP status,
  token expiry time — never token values, not even truncated prefixes.
- The same rule applies to error reports, screenshots, and pasted terminal
  output shared for support.

## 8. No embedded client secret

- This is a **public client**: PKCE (§1) provides the code-interception
  protection, so no `client_secret` is shipped, embedded, or required.
- `clientId` comes from **your own** OAuth registration (the constructor
  throws without one) — never reuse another app's client ID.
- If a confidential-client variant is ever used, the secret comes only from
  an environment variable or secret store at runtime — never from source
  code, a committed config file, or a built binary. Anything embedded in a
  distributed CLI can be extracted; treat an embedded secret as public.
- If a secret is ever exposed, rotate/revoke it at the provider; removing it
  from git history alone does not un-leak it.

## 9. Least-privilege scopes and endpoints

- Default scopes are `openid email profile` — request only what the app
  needs, and add scopes deliberately, not preemptively.
- Default endpoints are Google's (`accounts.google.com` authorization,
  `oauth2.googleapis.com` token/revoke), all HTTPS and validated per §3.
  Custom endpoints must pass the same HTTPS check.

## 10. GPL clean-room note

- `antigem/antigem` (the inspected Antigravity sign-in reference) is licensed
  **GNU GPLv3**. Its code was **not copied**: no antigem source, strings,
  client IDs, secrets, or tokens are included in this implementation, and
  its files were not run or built.
- This module is an original clean-room reimplementation of the same
  *concept* (OAuth 2.0 Authorization Code + PKCE for an Antigravity-style
  CLI), written from RFC 6749 / RFC 7636 / RFC 8252 and public provider
  documentation. Concepts and public specs are fine to implement; copying
  GPLv3 code would make the combined work subject to GPLv3 (keep the
  license, preserve copyright notices, publish complete corresponding
  source, license derivatives under GPLv3).
- Keep it that way: when extending this code, work from the RFCs/provider
  docs, not from antigem source. If GPL code is ever wanted directly,
  confirm the target repo and that GPLv3 terms are acceptable first.
- This note is project documentation, not legal advice (see `NOTICE.md`).
