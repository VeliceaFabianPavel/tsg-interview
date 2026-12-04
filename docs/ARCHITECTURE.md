# Architecture

How Dispatch is put together, and why. The README covers what it does
and how to run it. [SECURITY.md](../SECURITY.md) covers how it is protected.

## The parts

```
                    ┌───────────────────────────────┐
                    │ hn.algolia.com                │
                    │  /api/v1/search?tags=front_page│
                    │  /api/v1/items/:id             │
                    └───────────────▲───────────────┘
                                    │ stories and comments (public, read-only)
                                    │
┌───────────────────────────────────┴───────────────────────────────┐
│ Flutter app  (app/)  ·  web, Android, iOS                          │
│                                                                    │
│  favourites ──► shared_preferences      calendar ──► device_calendar│
│                                                     (.ics on web)  │
└───────────────────────────────────┬───────────────────────────────┘
                                    │ accounts, passkeys, sessions
                                    ▼
                    ┌───────────────────────────────┐
                    │ Account server  (server/)     │
                    │  Dart · shelf · SQLite        │
                    │  also serves the web build    │
                    └───────────────────────────────┘
```

- **The app does everything the brief asks** on the device. It reads Hacker
  News straight from Algolia's API, keeps favourites with
  `shared_preferences`, and writes calendar events with `device_calendar`.
- **The account server exists only for accounts**: registration, passwords,
  passkeys and sessions. It never sees what a person reads or saves. For the
  web build it is also the origin, so passkeys, cookies and the Content
  Security Policy have a single home.
- **The end-to-end tests** (`e2e/`) drive the real web build served by the
  real server, with only the Hacker News API replaced by fixed data.

Both programs are written in Dart, so the language of the brief (Flutter)
covers the whole repository.

## The app

### Folders

```
app/lib/
├── main.dart                 start-up: preferences, config, ProviderScope
├── app/                      composition: the app widget, routes, theme
├── core/                     what every feature uses
│   ├── config/               API addresses (--dart-define), HTTPS rule
│   ├── network/              JSON over HTTP, typed errors, per-platform client
│   ├── security/             safe links, Hacker News markup parser
│   ├── time/                 clock, date and number formatting
│   └── providers.dart        the shared Riverpod providers
├── features/
│   ├── news/                 front page, story details
│   ├── discussion/           comment tree, discussion pulse (extra feature)
│   ├── favorites/            favourites list and store
│   ├── calendar/             reading slots, export to calendar or .ics
│   ├── auth/                 sign-in, registration, passkeys, account
│   └── settings/             light, dark or system appearance
└── shared/
    ├── open_link.dart        opens a link in the external browser
    └── widgets/              StoryTile, PageHeader, state views, markup text
```

### Layers inside a feature

Each feature has up to four layers. Imports point only downwards in this list:

| Layer | Holds | Knows Flutter? | Example |
| --- | --- | --- | --- |
| `presentation/` | Screens and widgets. They read providers and call controllers. | Yes | `front_page_screen.dart` |
| `application/` | Riverpod controllers: state and the use cases that change it. | Riverpod only | `FrontPageController`, `FavoritesController`, `CalendarExportService` |
| `data/` | Talks to the outside: HTTP, preferences, calendar, keystore. Implements domain interfaces. | Platform plugins | `HnNewsRepository`, `FavoritesStore`, `DeviceCalendarGateway` |
| `domain/` | Data models, rules and interfaces. Plain Dart, no I/O. | No | `Story`, `ReadingSlotPolicy`, `DiscussionPulse`, `CalendarGateway` |

That split is what the brief means by "separating logic from UI". Two
examples:

- **The reading-slot rule** is a pure function from a date to a time window
  (`calendar/domain/reading_slot.dart`). It is tested for every hour of a
  week and across daylight-saving changes, with no widget involved.
- **The discussion pulse** is computed from a `StoryDetail` by a plain Dart
  class (`discussion/domain/discussion_pulse.dart`), then drawn by
  `pulse_section.dart` and `activity_chart.dart`.

### Data models

| Model | What it is |
| --- | --- |
| `Story` | A front-page item: id, title, author, publication date, link, points, comments. Built from a search hit or an item. |
| `StoryPage` | One page of front-page results, and whether more follow. |
| `StoryDetail`, `Comment` | An item from `/items/:id` with its comment tree. |
| `Favorite` | A saved story, with a snapshot of its details and when it was saved. |
| `DayKind`, `TimeWindow`, `ReadingSlot` | The brief's even, odd and weekend days, and the window each one gets. |
| `CalendarEntry` | A ready-to-write event: title, start, end and notes (author, date, link). |
| `ExportedEvent` | Where a story's event was written, so a second export updates it instead of duplicating it. |
| `DiscussionPulse` | The figures, chart buckets, most active people and liveliest threads of a discussion. |
| `User`, `Account`, `PasskeyInfo` | The signed-in person, their account and their passkeys. |
| `AppException` | A sealed set of errors (network, HTTP status, bad response, cancelled, unexpected), each with a message fit for the screen. |

Every model is immutable. The JSON parsing lives in the data layer
(`hn_mapper.dart`, `auth_api.dart`), never in the models, and it tolerates
missing or odd fields from the API instead of crashing.

### Reused components

The brief encourages reusing the component that shows the list of stories.
`shared/widgets/story_tile.dart` is that component: the front page and the
favourites page both build their lists from `StoryTile`, with the same
layout, the same favourite button, and the same tap and open-in-browser
actions. The favourites page only adds a swipe-to-remove action and a mark
for stories that are already in the calendar.

Other shared pieces: `PageHeader` (title and subtitle of each page),
`StoryListPlaceholder`, `ErrorState` and `EmptyState` (`state_views.dart`), and
`HnMarkupText`, which renders parsed Hacker News markup as text spans.

### State and navigation

- **Riverpod 3** holds all state. Controllers are `Notifier`s or
  `AsyncNotifier`s. Widgets watch providers and never construct services
  themselves, so tests can replace any dependency.
- **go_router** defines the routes: `/sign-in`, `/register`,
  `/front`, `/favorites` and `/account` (the three tabs of a
  `StatefulShellRoute`), and `/story/:id`. A redirect sends signed-out
  people to `/sign-in`, and signed-in people away from it.
- **Authentication** is a small state machine: `AuthController` is loading
  while it restores a session, then holds `SignedOut` (with an optional
  notice) or `SignedIn`. Favourites and calendar
  exports are scoped to the signed-in account: their stores are built from
  the account id, and are rebuilt when it changes.

### Platform differences

Two things differ between the web and the phones. Both are behind an
interface, chosen with a conditional import, so the rest of the app does not
know:

| Interface | Android and iOS | Web |
| --- | --- | --- |
| `CalendarGateway` | `DeviceCalendarGateway`: asks for the calendar permission, lists writable calendars, writes or updates events with `device_calendar` | `IcsDownloadGateway`: builds an iCalendar file (`ics_writer.dart`) and downloads it; no permission needed |
| HTTP client factory | `dart:io` client | Browser `fetch` with credentials, so the HttpOnly refresh cookie travels |
| `RefreshTokenStore` | `SecureRefreshTokenStore`: `flutter_secure_storage` (Keystore, Keychain) | `CookieRefreshTokenStore`: the HttpOnly cookie holds the token; the app keeps only a flag that a session may exist |

### Calendar export, step by step

1. **Choosing.** On the favourites page, the person selects *Add all to
   calendar*, or *Add to calendar* under one story (*Add again* once it
   is there). A single story can also be added from its discussion page.
2. **Planning.** `CalendarExportService.plan` builds a `CalendarEntry` for
   each story. The publication instant is converted to the device's time zone
   (`LocalZone`, from the `timezone` database), and the date decides the day
   kind. The slot is then fixed on that day: 12:00–18:00, 14:00–20:00 or
   08:00–12:00.
3. **Permission.** The sheet checks the permission and asks for it if
   needed. If it is refused, the sheet explains how to allow it in the system
   settings.
4. **Saving.** The gateway writes each event. If the story was exported
   before, its stored `ExportedEvent` makes this an update of the same event.
5. **Confirmation.** The sheet says how many events were added or updated,
   and in which calendar or file. The favourites page then marks those
   stories as being in the calendar.

## The account server

### Folders

```
server/
├── bin/server.dart           reads the environment, starts, stops on SIGINT/SIGTERM
└── lib/
    ├── dispatch_server.dart  wires everything; DispatchServer.create(config)
    └── src/
        ├── config.dart       environment variables, validated at start-up
        ├── http/             middleware, JSON, errors, rate limiter, client IP
        ├── routes/           /api/v1 routes, web app, /.well-known files
        ├── auth/             account, session and passkey services; rules; throttle
        ├── webauthn/         CBOR, COSE keys, authenticator data, the verifier
        ├── crypto/           Argon2id, tokens, byte helpers
        └── store/            SQLite schema, records, repositories
```

### A request's path

```
request
  → accessLog            one line: method, path, status, duration
  → securityHeaders      HSTS, nosniff, CSP (pages) or default-src 'none' (API)…
  → handleErrors         ApiError → JSON; anything else → 500, reported, no details leaked
  → cors                 foreign Origin → 403; allow-listed → credentialed CORS
  → requireClientHeader  X-Dispatch-Client must be web or native
  → router
      /api/v1/…          ApiRoutes → services → repositories → SQLite
      /.well-known/…     assetlinks.json, apple-app-site-association
      /…                 the Flutter web build (deep links fall back to index.html)
```

The routes are thin. They read and check the JSON body, apply the rate
limit, call a service, and shape the response. All decisions are made in the
services:

| Service | Decides |
| --- | --- |
| `AccountService` | Registration, password sign-in, the same answer for unknown emails, lock-out |
| `SessionService` | Issuing, checking, rotating and revoking tokens; lifetimes; reuse detection |
| `PasskeyService` | Ceremonies (challenges), registration and sign-in, through `WebAuthnVerifier` |

### API

| Method and path | Purpose |
| --- | --- |
| `GET /api/v1/health` | Liveness check |
| `POST /api/v1/auth/register` | Create an account and sign it in |
| `POST /api/v1/auth/login` | Sign in with email and password |
| `POST /api/v1/auth/refresh` | Rotate the refresh token, get a new access token |
| `POST /api/v1/auth/logout` | End this session |
| `POST /api/v1/auth/logout-all` | End every session of the account |
| `POST /api/v1/auth/passkey/options` | Start a passkey sign-in (challenge) |
| `POST /api/v1/auth/passkey/verify` | Finish a passkey sign-in |
| `GET /api/v1/account` | The account and its passkeys |
| `POST /api/v1/passkeys/registration/options` | Start adding a passkey |
| `POST /api/v1/passkeys/registration/verify` | Finish adding a passkey |
| `DELETE /api/v1/passkeys/:id` | Remove a passkey |

Errors always have the same shape:
`{"error": {"code": "…", "message": "…"}}`. The message is written for
people, and the app shows it as it is.

### Database

SQLite in WAL mode, one file, foreign keys on, `STRICT` tables. The tables:

| Table | Rows |
| --- | --- |
| `users` | id, email (unique, lower-cased), display name, Argon2id PHC hash, WebAuthn user handle, created |
| `passkeys` | credential id, COSE public key, algorithm, sign count, transports, backup flags, name, created, last used |
| `sessions` | hashes of the current access and refresh tokens, the previous refresh hash (for reuse detection), client kind, sign-in method, expiries, last use, rotation, revocation |
| `ceremonies` | pending passkey challenges, five minutes each |
| `audit_log` | security events with user id, client address and detail |

Repositories (`store/repositories.dart`) hold all the SQL, as prepared
statements. Services never write SQL themselves.

### Time and testing

Every service takes a `now` function instead of reading the clock, and
`DispatchServer.create` accepts the database, the clock, the password cost and
the rate limits. The tests (`server/test/support/harness.dart`) run the whole
server in memory: SQLite `:memory:`, a clock they move by hand, and requests
handed straight to the shelf handler. Passkey tests use a software
authenticator (`soft_authenticator.dart`) that signs real P-256 assertions,
and can be told to misbehave in each way the verifier must catch.

## Tests

| Suite | Count | What it proves |
| --- | --- | --- |
| `server/test` | 96 | The API end to end in memory: accounts, lock-out, sessions, cookies, CORS, headers, every WebAuthn check, the building blocks |
| `app/test` | 86 | Reading slots for every hour of a week and across DST, the .ics writer, API mapping, favourites storage, the pulse, safe links and markup, session handling against a fake server, the story tile |
| `e2e/tests` (desktop) | 32 | The brief's features in Chromium, passkeys with a virtual authenticator, security headers and CSP, layout |
| `e2e/tests` (phone) | 14 | Front page, favourites and layout on a Pixel 7 viewport |
| `e2e/tests/docs.spec.ts` | 7 | Not tests as such: they capture every figure of the manual and the README |

The e2e suite fixes the browser's clock at Friday 4 December 2026, 10:00 in
Bucharest, and serves Hacker News from `e2e/fixtures/hn.ts`. The expected
calendar times are written out by hand in the spec, independently of the app's
code.
