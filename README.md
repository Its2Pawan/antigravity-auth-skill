# antigravity-auth-skill

Antigravity Google OAuth PKCE auth skill for AI agents by Pawan Kumar (Its2Pawan) — Vibe Coder

## Skill Overview

`antigravity-auth-skill` is an Antigravity skill that helps AI agents sign in with Google using the OAuth 2.0 Authorization Code flow with PKCE (Proof Key for Code Exchange).

It is designed to guide an agent through a secure, browser-based Google sign-in flow — generating a PKCE code verifier and challenge, opening the Google authorization page, handling the redirect/callback, and exchanging the authorization code for tokens — without hard-coding any credentials.

> Note: The skill files will be added to this repository separately. This README describes the skill's purpose and the intended installation and usage flow.

## Install

Clone this repository:

```bash
git clone https://github.com/Its2Pawan/antigravity-auth-skill.git
cd antigravity-auth-skill
```

Then add the skill to your Antigravity / AI agent setup following your agent's skill-loading instructions, pointing it at this repository (or at the skill folder once the skill files are added).

## Usage

1. Load the `antigravity-auth-skill` skill in your AI agent.
2. Ask the agent to authenticate with Google using the Antigravity auth skill.
3. Complete the Google sign-in and consent in the browser window that opens.
4. The agent completes the PKCE authorization-code exchange and uses the resulting access token for the authorized Google APIs.

Configure any required OAuth client settings (such as your own Google OAuth client ID and redirect URI) through your local environment or your agent's secure configuration — never by committing them to this repository.

## Security

- **Never commit secrets or tokens.** Do not add client secrets, access tokens, refresh tokens, authorization codes, PKCE code verifiers, or `.env` files to this repository.
- Use PKCE (S256) for the authorization code flow, and generate a fresh code verifier/challenge and `state` value for every sign-in attempt.
- Store tokens only in secure, local storage provided by your agent or operating system, and keep them out of logs, prompts, and version control.
- Request only the minimum Google OAuth scopes your task needs.
- Revoke access and rotate credentials immediately if a token or secret is ever exposed.

## Author

**Pawan Kumar (Its2Pawan)** — Vibe Coder

- GitHub: [@Its2Pawan](https://github.com/Its2Pawan)
