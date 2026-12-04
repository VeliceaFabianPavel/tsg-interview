# Security

This document describes how Dispatch protects its users: what it defends
against, each control and where it is in the code, and the limits it knowingly
accepts. For what the server stores, from a user's point of view, see
[Privacy and security](docs/manual/help/privacy-and-security.html) in the
manual.

## Reporting a vulnerability

Please do not open a public issue. Report it privately with **Report a
vulnerability** on the repository's *Security* tab, with the steps to
reproduce it. You will get an answer within a week.

## What is protected, and from whom

Dispatch has two parts with very different exposure:

| Part | Holds | Main threats |
| --- | --- | --- |
| **Account server** (`server/`) | Accounts, password hashes, passkey public keys, sessions, an audit log | Credential stuffing and password guessing, stolen or replayed tokens, cross-site request forgery, phishing, injection through request bodies, abuse at volume |
| **App** (`app/`) | The session on the device, favourites, calendar exports | Hostile content from Hacker News (markup, links), token theft by script in the browser or by another app on the phone, links that launch something other than a web page |

Hacker News content is public and read-only. Favourites are not secret, but
they belong to one account and must not leak to another account on a shared
device.

## Passwords

- **Hashing.** Argon2id at OWASP's recommended cost (19 MiB of memory, 2
  passes, 1 lane), 16-byte random salt, 32-byte output, stored as a PHC string.
  The implementation is checked against reference vectors produced by
  libargon2. Hashing runs off the request isolate, so a burst of sign-ins does
  not stall the server.
  `server/lib/src/crypto/password_hasher.dart`
- **Rules.** NIST SP 800-63B: 12 to 128 characters, any characters, not the
  email address, not on a list of common long passwords. No composition rules.
  `server/lib/src/auth/credential_rules.dart`
- **The same answer for every failure.** A wrong password and an unknown email
  get the same message, and the unknown email is checked against a dummy hash
  so both take the same time.
  `server/lib/src/auth/account_service.dart`
- **Lock-out.** Five failures for one email address are free. After that the
  address is locked for 30 seconds, doubling with each further failure up to
  15 minutes. Unknown addresses lock in the same way, so a lock reveals
  nothing. The count is forgotten one hour after the last failure, and a
  successful sign-in clears it.
  `server/lib/src/auth/login_throttle.dart`
- **Rate limits per client address.** 20 sign-in attempts a minute, 20 new
  accounts an hour, 300 API calls a minute (token buckets). The first two can
  be changed with environment variables.
  `server/lib/src/http/rate_limiter.dart`

## Passkeys (WebAuthn)

The server implements the WebAuthn Level 3 registration (§7.1) and
authentication (§7.2) procedures itself, on top of a strict CBOR decoder and
COSE key parser. `server/lib/src/webauthn/`

- **Client data.** The ceremony type, the challenge (single use, valid for 5
  minutes, compared in constant time), the origin (allow-list) and no
  cross-origin iframe.
- **Authenticator data.** The RP ID hash, **user present and user verified**
  (a passkey is then two factors on its own), consistent backup flags, and no
  trailing bytes.
- **Keys.** ES256 on P-256 (a point not on the curve is refused) or RSA of
  2048 bits or more. Signatures must be strict DER, with no trailing or
  non-minimal encodings.
- **Sign-in.** The signature over `authenticatorData ‖ SHA-256(clientDataJSON)`,
  the user handle, and the signature counter (a counter that goes backwards
  means a cloned authenticator, and the passkey is refused).
- **Attestation.** The server asks for `"none"`. Attestation identifies the
  device model, a privacy cost with no benefit for a consumer app.
- **Phishing.** Passkeys are bound to `DISPATCH_RP_ID`. The browser and the
  operating system will not offer them to another site, and the native apps
  can use them only once the domain vouches for them
  (`/.well-known/assetlinks.json` and `apple-app-site-association`).
- **Ceremonies.** At most 10,000 can be pending at once, and expired ones are
  purged every 10 minutes.

## Sessions and tokens

- **Opaque tokens.** 256 random bits, prefixed `dsp_at_` (access) and
  `dsp_rt_` (refresh) so that secret scanners recognise them. The database
  keeps only their SHA-256 hashes: a copy of the database opens no sessions.
  `server/lib/src/crypto/tokens.dart`
- **Lifetimes.** Access tokens last 15 minutes. A session ends after 30 days
  without use, and after 90 days in any case.
- **Rotation and reuse detection.** Every refresh issues a new refresh token.
  If one that was already used comes back, the whole session ends, because
  the token was probably copied. The one exception is for browsers: when two
  tabs that share the cookie refresh within 20 seconds of each other, the
  slower one is told the session was renewed in the other tab (and then uses
  the newer cookie). The session is not ended.
  `server/lib/src/auth/session_service.dart`
- **Where tokens live.**
  - *Browser:* the access token is only in memory. The refresh token is only
    in a cookie: `HttpOnly; Secure; SameSite=Strict; Path=/api/v1/auth`.
    Script on the page can never read it, and an e2e test checks that.
  - *Android:* the refresh token is encrypted with AES-GCM under a key in the
    Android Keystore.
  - *iOS:* the refresh token is in the Keychain, `unlocked_this_device`
    (never in backups).

  A refresh token issued to a native app is refused when it arrives as a web
  cookie.
- **Sign out everywhere** ends every session of the account at once.

## Requests

- **Cross-site request forgery.** Three independent layers:
  1. Every API call must carry `X-Dispatch-Client: web|native`, which a
     browser cannot add to a cross-site request without a CORS preflight.
  2. The preflight is refused for any origin outside `DISPATCH_ORIGINS`.
  3. The cookie is `SameSite=Strict`.

  A request from another origin is refused with 403 before any handler runs.
  `server/lib/src/http/middleware.dart`
- **Bodies.** JSON only (415 otherwise), at most 64 KB (reading stops at the
  limit), UTF-8, an object. Unknown routes answer 404 in JSON.
  `server/lib/src/http/json.dart`
- **SQL.** Every query is a prepared statement with bound parameters.
  `server/lib/src/store/repositories.dart`
- **Client address.** `X-Forwarded-For` is read only with
  `DISPATCH_TRUST_PROXY=true`, and then only the hop the proxy added.
  `server/lib/src/http/client_ip.dart`

## Response headers

Every response carries:

```
Strict-Transport-Security: max-age=63072000; includeSubDomains
X-Content-Type-Options: nosniff
X-Frame-Options: DENY
Referrer-Policy: no-referrer
Cross-Origin-Opener-Policy: same-origin
Cross-Origin-Resource-Policy: same-origin
Permissions-Policy: publickey-credentials-create=(self), publickey-credentials-get=(self), camera=(), …
```

The web app is served with this Content Security Policy:

```
default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; style-src 'self' 'unsafe-inline';
img-src 'self' data: blob:; font-src 'self' data:; connect-src 'self' https://hn.algolia.com;
worker-src 'self' blob:; manifest-src 'self'; frame-ancestors 'none'; base-uri 'self';
form-action 'none'; object-src 'none'
```

No inline script and no `eval`. The app is built with `--csp` and
`--no-web-resources-cdn`, so every file, CanvasKit included, comes from the
server itself. API responses get `default-src 'none'; frame-ancestors
'none'` and `Cache-Control: no-store`. The e2e suite runs a whole session and
fails on any CSP violation or any request to a host other than the server and
hn.algolia.com.

## The app

- **Hacker News markup** is parsed by a small allow-list parser and shown as
  text spans. No HTML is ever rendered as HTML, and there is no WebView. The
  contents of `<script>` and `<style>` are dropped, and unknown tags are
  reduced to their text.
  `app/lib/core/security/hn_markup.dart`
- **Links** open only if they are absolute `http` or `https` addresses with
  a host and no user name or password. Anything else (`javascript:`,
  `intent:`, `file:`, …) is shown as plain text. Links open in the external
  browser (`LaunchMode.externalApplication`); on the web, in a new tab with
  `noopener`.
  `app/lib/core/security/safe_url.dart`, `app/lib/shared/open_link.dart`
- **Server address.** The app refuses a non-HTTPS API address, except on
  loopback and the Android emulator's host.
  `app/lib/core/config/app_config.dart`
- **Favourites and exports** are stored under keys that contain the account
  id, so two people signing in on the same device do not see each other's.
- **Android** disallows cleartext traffic and backups of app data.

## Logs

- **Access log.** One line per request: method, path, status and duration. No
  query strings, headers, bodies or addresses.
- **Audit log** (database). Records account creation, sign-ins, failed
  sign-ins, passkey changes and refresh-token reuse, with the client address.
  It never contains passwords or tokens, and a test checks that.

## Running the server safely

- **Container.** Runs as an unprivileged user (uid 10001). The data
  directory is `0700` and the database file `0600`.
- **Configuration** is checked at start-up. The server refuses to start (exit
  code 64) with a non-HTTPS origin outside localhost, an origin outside the
  RP ID's domain, or an RP ID that is not a domain.
- **TLS** belongs in front of the server (Caddy, nginx, a load balancer). See
  [Running the account server](docs/manual/admin/running-the-server.html).

## Accepted limits

These are known and deliberate, or left for later:

- **Registration says when an email address is already taken.** Sign-in
  reveals nothing, but the registration form must tell a person why it
  refused. Registrations are rate-limited per client address.
- **No email verification and no password reset.** Both need outgoing email,
  which is outside the brief. An account can add passkeys and sign out
  everywhere.
- **Throttle and rate-limit state is kept in memory**, so it is reset by a
  restart and is not shared between several server instances. Run one
  instance, or put the limits in the proxy as well.
- **The audit log is never purged.** That is the administrator's decision
  (retention rules differ).
- **Favourites are not encrypted on the device.** They are public Hacker News
  stories; the operating system's app sandbox is the protection.

## Tests that cover security

| What | Where |
| --- | --- |
| Lock-out, rate limits, same answer for unknown email | `server/test/auth_api_test.dart` |
| Token rotation, reuse, lifetimes, cookie flags, CORS, headers, body limits, audit log without secrets | `server/test/auth_api_test.dart` |
| Every WebAuthn check, with a software authenticator that can be told to misbehave | `server/test/passkey_api_test.dart` |
| Argon2 reference vectors, CBOR and DER strictness, points off the curve, configuration rules | `server/test/building_blocks_test.dart` |
| Link and markup safety | `app/test/core/safe_url_test.dart`, `app/test/core/hn_markup_test.dart` |
| CSP and headers in the browser, only expected hosts contacted, hostile comment stays inert, token not readable by script, lock-out in the UI | `e2e/tests/security.spec.ts`, `e2e/tests/discussion.spec.ts`, `e2e/tests/auth.spec.ts` |
