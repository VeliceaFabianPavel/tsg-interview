# Dispatch

A Hacker News reader, written in Flutter, that sends the stories you want to
read to your calendar. Each story goes in at a time of day set by the
weekday it was published on. You can read the front page, keep favourites,
open stories in the browser and read the discussions. Each discussion comes
with a summary of how the conversation went. You sign in with a password or
with a passkey.

It runs on Android, iOS and the web. A small Dart server holds the accounts
and serves the web build.

![The front page in a desktop browser](docs/manual/images/front-page-plain.png)

<table>
  <tr>
    <td><img src="docs/manual/images/phone-front-page.png" alt="Front page on a phone" width="260"></td>
    <td><img src="docs/manual/images/phone-favourites.png" alt="Favourites on a phone" width="260"></td>
    <td><img src="docs/manual/images/phone-discussion.png" alt="A discussion on a phone" width="260"></td>
  </tr>
  <tr>
    <td>Front page</td>
    <td>Favourites, with their reading slots</td>
    <td>A discussion and its pulse</td>
  </tr>
</table>

All the screenshots in this README and in the manual are taken from the real
app by the end-to-end tests (see [Screenshots](#screenshots)).

## Contents

- [What it does](#what-it-does)
- [The brief, point by point](#the-brief-point-by-point)
- [Reading slots](#reading-slots)
- [The extra feature: the discussion pulse](#the-extra-feature-the-discussion-pulse)
- [Accounts and passkeys](#accounts-and-passkeys)
- [Getting started](#getting-started)
- [Running on Android and iOS](#running-on-android-and-ios)
- [Configuration](#configuration)
- [Project layout](#project-layout)
- [Architecture](#architecture)
- [Security](#security)
- [Testing](#testing)
- [Screenshots](#screenshots)
- [User manual](#user-manual)
- [Design](#design)
- [Third-party software](#third-party-software)

## What it does

**Front page.** The stories on the Hacker News front page, each with its
title, site, points, comments, author and publication date. Further pages
load as you scroll. The list can be filtered by title, author or site, and
sorted by rank, points, comments or age. Pull down (or reload) to refresh.

**Favourites.** Select the bookmark next to a story to keep it. Favourites
stay on the device, separately for each account. They keep the details the
story had when it was saved, so they still read well offline. Remove one with
the bin button, or by swiping it away. Both can be undone.

**Calendar.** *Add all to calendar* puts every favourite in the device's
calendar, in the reading slot of the day it was published. On the web, where
a page cannot reach a calendar, Dispatch downloads an `.ics` file instead.
Each event carries the story's title, author, link and publication date.
Exporting again updates the events already there instead of duplicating
them.

**Discussions.** Selecting a story opens its page: the post (text for Ask
HN), the discussion pulse, and the whole comment tree. Threads can be
collapsed. Links open in the external browser, from every page.

**Account.** Create an account with an email address and a password, then add
passkeys and sign in with your fingerprint, face or screen lock. You can sign
out on one device or on all of them, and choose light, dark or system
appearance.

![Favourites with the calendar sheet open](docs/manual/images/calendar-sheet.png)

## The brief, point by point

The brief (in Romanian) asked for a Flutter news app. Each requirement, where
it is implemented, and the test that checks it:

| Requirement | Implementation | Checked by |
| --- | --- | --- |
| A page with a list of stories from `https://hn.algolia.com/api/v1/search?tags=front_page` | `features/news/data/hn_news_repository.dart` requests exactly that endpoint (`&page=n` for the following pages); `front_page_screen.dart` shows the list | `front-page.spec.ts`: "requests exactly the front-page endpoint of the brief" |
| Show the title, publication date, author, number of comments and points | `shared/widgets/story_tile.dart` | `front-page.spec.ts`: "lists each story with title, author, date, comments and points"; `story_tile_test.dart` |
| Stories can be marked as favourites, with `shared_preferences` | `features/favorites/data/favorites_store.dart` (`SharedPreferencesWithCache`, one key per account) | `favorites_store_test.dart`; `favourites.spec.ts` (survive a reload, per account) |
| Favourites can be added to the device's calendar with `device_calendar` | `features/calendar/data/device_calendar_gateway.dart` (Android, iOS); `.ics` download on the web | `calendar.spec.ts` (reads the downloaded file back) |
| The event contains the story's title, author, link and publication date | `features/calendar/domain/calendar_entry.dart`: the event title is the story's title; the notes give the author, the publication date, the link and the discussion | `calendar.spec.ts` (`DESCRIPTION` of each event); `ics_writer_test.dart` |
| 12:00–18:00 on even days (Tuesday, Thursday), 14:00–20:00 on odd days (Monday, Wednesday, Friday), 08:00–12:00 at the weekend | `features/calendar/domain/reading_slot.dart` (`ReadingSlotPolicy`) | `reading_slot_policy_test.dart` (every hour of a week, DST changes); `calendar.spec.ts` (times worked out by hand in UTC) |
| A button to export the favourites to the calendar | *Add all to calendar* on the favourites page; *Add to calendar* per story and on the story's page | `calendar.spec.ts` |
| Ask for the permissions needed | `calendar_export_sheet.dart` checks, then requests calendar access; a refusal explains how to allow it in the settings. `READ_CALENDAR`/`WRITE_CALENDAR` (Android), `NSCalendars…UsageDescription` (iOS) | Not automated: the web build, which the e2e suite drives, needs no permission. The flow is described in [Adding favourites to your calendar](docs/manual/favourites/adding-to-calendar.html) |
| A confirmation message after saving | The sheet's result: how many events were added or updated, and where | `calendar.spec.ts` ("Calendar file ready", "in your calendar") |
| Favourites on a separate page, where they can be deleted | `features/favorites/presentation/favorites_screen.dart`: delete button and swipe, with undo | `favourites.spec.ts`: "a favourite can be removed, and the removal undone" |
| Details of each story from `http://hn.algolia.com/api/v1/items/:id` | `HnNewsRepository.storyDetail` (over HTTPS); `features/discussion/presentation/discussion_screen.dart` | `discussion.spec.ts`: "shows the item from /items/:id with its discussion pulse" |
| Open the story's URL in an external browser, from the front page and from the favourites page | `shared/open_link.dart` (`LaunchMode.externalApplication`; new tab with `noopener` on the web) | `front-page.spec.ts`, `favourites.spec.ts`, `discussion.spec.ts` (popups) |
| A modern, user-friendly design | See [Design](#design) | `layout.spec.ts` (desktop and phone) |
| Reusable components for the list of stories | `StoryTile` builds both the front page and the favourites page | Both specs drive the same tile |
| Logic separated from the UI | `domain` / `data` / `application` / `presentation` in each feature | [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) |
| Data models | `Story`, `StoryPage`, `StoryDetail`, `Comment`, `Favorite`, `ReadingSlot`, `CalendarEntry`, `DiscussionPulse`, `Account`, … | `hn_mapper_test.dart`, `reading_slot_policy_test.dart`, `discussion_pulse_test.dart`, `favorites_store_test.dart` |
| Anything extra is welcome | Accounts with passkeys, the discussion pulse, filter and sort, light and dark appearance, the web build, the user manual | Everything above |

## Reading slots

The brief gives each kind of day its own time window. "Even" and "odd" count
the weekdays from Monday as 1:

| Published on | Kind | Event |
| --- | --- | --- |
| Monday | odd | 14:00–20:00 |
| Tuesday | even | 12:00–18:00 |
| Wednesday | odd | 14:00–20:00 |
| Thursday | even | 12:00–18:00 |
| Friday | odd | 14:00–20:00 |
| Saturday, Sunday | weekend | 08:00–12:00 |

The details that the brief leaves open:

- **Which day.** The event goes on the day the story was published. That is
  the date the brief asks the event to carry, and it is what decides the slot.
  So a story from last Saturday morning lands last Saturday, 08:00–12:00.
- **Which time zone.** The device's. The publication instant (UTC from the
  API) is converted with the IANA time-zone database, then the date decides
  the slot. A story published at 23:30 UTC on a Monday is a Tuesday story in
  Bucharest. The sheet names the zone it used.
- **Daylight saving.** The windows are wall-clock times, so 12:00 stays 12:00
  on the days the clocks change. The tests cover 29 March and 25 October
  2026 in Europe/Bucharest.

The rule is one pure function: `ReadingSlotPolicy.slotFor(DateTime)` in
`app/lib/features/calendar/domain/reading_slot.dart`. The manual explains it
for users in [How reading slots work](docs/manual/favourites/reading-slots.html).

![Favourites marked as being in the calendar, with their slots](docs/manual/images/favourites-in-calendar.png)

## The extra feature: the discussion pulse

A Hacker News story is often worth reading for its comments rather than the
article. Before you give a discussion a slot in your calendar, the pulse
tells you what kind of conversation it is. It is worked out on the device
from the comment tree that `/items/:id` returns. Nothing is sent anywhere.

<img src="docs/manual/images/discussion-pulse.png" alt="The discussion pulse" width="560">

1. **Four figures:** comments, people taking part, how many levels deep the
   replies go, and points per hour since posting.
2. **Comments per hour** for the first 24 hours, with a sentence that reads
   the chart for you: how long the first comment took, the busiest hour, and
   how much of the first day's talk came in the first six hours.
3. **Most active:** the five people who wrote most, with the poster marked.
4. **Liveliest threads:** the three top-level comments with the biggest
   sub-threads, with their first words.

A thousand shallow comments in an hour reads as a flame war. Forty comments
six levels deep over a day read as a real exchange. The pulse shows which kind
you are looking at without scrolling. The logic is `DiscussionPulse` in
`app/lib/features/discussion/domain/discussion_pulse.dart`, tested in
`discussion_pulse_test.dart`. The e2e test recomputes every figure
independently from the fixture data and compares.

## Accounts and passkeys

Dispatch has accounts, so favourites and calendar exports belong to a person.
Two people sharing a tablet or a browser never see each other's lists. A
person can sign in with:

- **A password** (12 characters or more, not a common one), hashed with
  Argon2id on the server.
- **A passkey**, added from the account page. After that, *Sign in with a
  passkey* needs no email and no password: the device asks for a
  fingerprint, face or screen lock. Passkeys work in the browser, and in the
  Android and iOS apps once the server's domain is linked to them (see
  [Passkeys on Android and iOS](docs/manual/admin/building-the-apps.html#passkeys)).

![The account page with a passkey](docs/manual/images/account-passkey.png)

The server implements WebAuthn itself (no third-party auth service), and
every check in the specification has a test with a software authenticator
that misbehaves on purpose. See [SECURITY.md](SECURITY.md).

## Getting started

### Requirements

| Tool | Version | For |
| --- | --- | --- |
| Flutter (includes Dart) | 3.50 or later (Dart 3.14) | The app and the server |
| SQLite 3 library | any recent | The server (`libsqlite3-dev` on Debian and Ubuntu; included in macOS) |
| Node.js | 22 or later | The end-to-end tests only |
| Android SDK or Xcode | current | The phone apps only |

### Run it in the browser

```sh
git clone https://github.com/VeliceaFabianPavel/tsg-interview.git
cd tsg-interview
make get     # dependencies of the app, the server and the e2e tests
make serve   # builds the web app and starts the server
```

Open <http://localhost:8787>, create an account, and the front page appears.
Passkeys work on `localhost` without HTTPS, so you can try them straight
away.

Without `make`:

```sh
cd app
flutter pub get
flutter build web --release --csp --no-web-resources-cdn
cd ../server
dart pub get
DISPATCH_WEB_ROOT=../app/build/web dart run bin/server.dart
```

`make help` lists every task:

```
make get          Install the dependencies of the app, the server and the e2e tests
make analyze      Static analysis of the app and the server
make test         Unit and widget tests of the server and the app
make web          Build the web app for the account server to serve
make serve        Build the web app and run it with the account server on http://localhost:8787
make e2e          Build the web app, then run the Playwright tests (desktop and phone)
make screenshots  Build the web app, then capture the figures of the manual and README
make manual       Open the user manual on http://localhost:8000
make docker       Build the account server's container image
```

## Running on Android and iOS

Start the account server on your computer (`cd server && dart run
bin/server.dart`), then:

```sh
cd app
flutter run                     # Android emulator: reaches the server at 10.0.2.2:8787
flutter run --dart-define=DISPATCH_API_URL=http://localhost:8787/api/v1/   # iOS simulator
```

On a phone, the calendar export writes straight into a calendar on the
device. The first export asks for calendar access, and the sheet lets you
choose which calendar receives the events.

For a release build, point the app at your server over HTTPS:

```sh
flutter build appbundle --release --dart-define=DISPATCH_API_URL=https://dispatch.example.com/api/v1/
flutter build ipa       --release --dart-define=DISPATCH_API_URL=https://dispatch.example.com/api/v1/
```

The app refuses a plain-HTTP server address except for `localhost`,
`127.0.0.1`, `::1` and the emulator's `10.0.2.2`. Passkeys inside the phone
apps need the server on a real domain with the app linked to it. The manual's
[Building the apps](docs/manual/admin/building-the-apps.html) gives the
steps for both platforms.

## Configuration

**The app** takes two build-time values:

| `--dart-define` | Default | Meaning |
| --- | --- | --- |
| `DISPATCH_API_URL` | The page's own origin + `/api/v1/` on the web; `http://10.0.2.2:8787/api/v1/` on phones | The account server |
| `HN_API_URL` | `https://hn.algolia.com/api/v1/` | The Hacker News API |

**The server** reads environment variables, checks them all at start-up, and
refuses to start with a clear message if one is wrong:

| Variable | Default | Meaning |
| --- | --- | --- |
| `DISPATCH_HOST` / `DISPATCH_PORT` | `127.0.0.1` / `8787` | Where to listen |
| `DISPATCH_DB` | `data/dispatch.db` | The SQLite database file |
| `DISPATCH_RP_ID` | `localhost` | The domain passkeys are bound to |
| `DISPATCH_ORIGINS` | `http://localhost:<port>` | Web origins allowed to use the API and passkeys (HTTPS outside localhost) |
| `DISPATCH_WEB_ROOT` | none | The Flutter web build to serve |
| `DISPATCH_TRUST_PROXY` | `false` | Read the client address from `X-Forwarded-For` (only behind a proxy) |
| `DISPATCH_SIGN_IN_PER_MINUTE` | `20` | Sign-in attempts per client address per minute |
| `DISPATCH_REGISTRATIONS_PER_HOUR` | `20` | New accounts per client address per hour |
| `DISPATCH_ANDROID_PACKAGE`, `DISPATCH_ANDROID_CERT_SHA256`, `DISPATCH_APPLE_APP_ID` | none | Link the phone apps to the domain for passkeys |

All of them, with Docker, HTTPS behind a reverse proxy, backups and logs, are
in [Running the account server](docs/manual/admin/running-the-server.html).

## Project layout

```
.
├── app/                    Flutter app (Android, iOS, web)
│   ├── lib/
│   │   ├── app/            app widget, routes, theme
│   │   ├── core/           config, networking, security, time
│   │   ├── features/       news · discussion · favorites · calendar · auth · settings
│   │   └── shared/         StoryTile and other reused widgets, open_link
│   └── test/               unit and widget tests (86)
├── server/                 account server: Dart, shelf, SQLite
│   ├── bin/server.dart     entry point
│   ├── lib/src/            config · http · routes · auth · webauthn · crypto · store
│   ├── test/               API and building-block tests (96)
│   └── Dockerfile
├── e2e/                    Playwright tests and screenshot capture
│   ├── fixtures/hn.ts      synthetic Hacker News (front page, items)
│   ├── support/            app driver, virtual authenticator, figure callouts
│   └── tests/              *.spec.ts
├── docs/
│   ├── manual/             the user manual (static HTML) and its figures
│   └── ARCHITECTURE.md
├── SECURITY.md
├── Makefile
└── .github/workflows/ci.yml
```

## Architecture

Every feature of the app is split the same way, and imports only point down:

```
presentation/   screens and widgets          front_page_screen.dart, favorites_screen.dart …
application/    Riverpod controllers         FrontPageController, FavoritesController, CalendarExportService
data/           HTTP, preferences, calendar  HnNewsRepository, FavoritesStore, DeviceCalendarGateway
domain/         models, rules, interfaces    Story, ReadingSlotPolicy, DiscussionPulse, CalendarGateway
```

- The **domain** layer is plain Dart: the reading-slot rule, the calendar
  entries and the pulse are tested without a widget or a plugin.
- The **data** layer hides the platform. `CalendarGateway` has a
  `device_calendar` implementation for phones and an `.ics` one for the web,
  chosen by a conditional import. The export flow does not know which one it
  has.
- **State** lives in Riverpod providers. **Navigation** uses go_router: three
  tabs (front page, favourites, account), a story page, and the sign-in
  screens, with a redirect that keeps signed-out people on the sign-in page.

The server follows the same idea: thin routes, services that decide
(`AccountService`, `SessionService`, `PasskeyService`), repositories that hold
all the SQL, and a middleware pipeline for logging, security headers, errors,
CORS and the client header.

[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) has the diagrams, every model,
the calendar export step by step, the API and the database schema.

## Security

The short version (the full one is [SECURITY.md](SECURITY.md)):

- **Passwords:** Argon2id (19 MiB, 2 passes), NIST-style rules, the same
  answer and timing for unknown emails, lock-out with doubling delays, and
  per-address rate limits.
- **Passkeys:** a complete WebAuthn verifier with user verification
  required, a strict CBOR and DER parser, origin allow-list, and clone
  detection.
- **Sessions:** opaque 256-bit tokens stored only as hashes, 15-minute access
  tokens, rotating refresh tokens with reuse detection, an HttpOnly
  `SameSite=Strict` cookie on the web, and the Keystore or Keychain on phones.
- **The web app** runs under a strict Content Security Policy (no inline
  script, no CDN), talks only to its server and hn.algolia.com, and cannot be
  framed.
- **Hostile content:** Hacker News markup goes through an allow-list parser
  and is shown as text, and only `http`/`https` links can be opened.
- **Containers and data:** a non-root container, a `0600` database file,
  and logs with nothing personal in them.

The e2e suite checks the headers and the CSP in a real browser. It also
checks that the page contacts no other host, that a hostile comment stays
inert, and that no token is readable by script.

## Testing

| Suite | Tests | Command |
| --- | --- | --- |
| Server: the API in memory, sessions, passkeys, building blocks | 96 | `make test-server` |
| App: rules, parsing, storage, session handling, widgets | 86 | `make test-app` |
| End to end in Chromium: desktop | 32 | `make e2e` |
| End to end in Chromium: phone (Pixel 7) | 14 | `make e2e` |
| Figures for the manual and README | 7 | `make screenshots` |

Notes on the end-to-end tests:

- **Real stack.** The tests run the release web build, served by the real
  account server with a fresh database each run.
- **Fixed data.** Only the Hacker News API is replaced, by fixed synthetic
  data (`e2e/fixtures/hn.ts`), so runs are repeatable and work offline. The
  browser's clock is fixed at Friday 4 December 2026, 10:00, in the
  Europe/Bucharest time zone, so the calendar times can be checked exactly.
- **Accessibility.** The app is driven through its accessibility tree, by
  role and accessible name, the way a screen reader sees it. A screen that
  is hard to test this way is also hard to use with a screen reader, and
  several labels were fixed because of it.
- **Passkeys** are tested with Chromium's virtual authenticator (CDP
  WebAuthn), so the whole ceremony runs as it would with a real device.
- **CI.** `.github/workflows/ci.yml` runs formatting, analysis, both unit
  suites and the e2e suite on every push.

```sh
make analyze
make test
make e2e                      # builds the web app first
cd e2e && npx playwright show-report
```

## Screenshots

`make screenshots` captures every figure in `docs/manual/images/` from the
running app: desktop at twice the pixel density, phones on a Pixel 7, and the
dark appearance. The numbered callouts in the manual's figures are drawn by
`e2e/support/screenshots.ts` around the real elements they point to. If a
label in the app changes, the figure fails instead of pointing at the wrong
thing.

| | |
| --- | --- |
| ![Dark appearance](docs/manual/images/front-page-dark.png) | ![A discussion](docs/manual/images/discussion.png) |
| Dark appearance | A discussion, with the pulse and the comments |
| ![Signing in](docs/manual/images/sign-in.png) | ![The calendar confirmation on the web](docs/manual/images/calendar-done.png) |
| Signing in with a password or a passkey | The confirmation after exporting (web) |

## User manual

[`docs/manual`](docs/manual/index.html) is a help portal for the people who use
Dispatch and for whoever runs it. It is plain HTML with no build step:

- **Getting started:** creating an account, signing in.
- **Reading Hacker News:** the front page, discussions, the discussion pulse.
- **Favourites and calendar:** keeping favourites, how reading slots work,
  adding favourites to the calendar.
- **Your account:** passkeys, signing out and sessions, light or dark.
- **Help:** troubleshooting, privacy and security, glossary.
- **For administrators:** running the account server, building the apps.

Each topic gives numbered steps with the result to expect, and figures with
numbered callouts. The portal also has search, an "On this page" list and
previous/next links, and it prints cleanly. Open
`docs/manual/index.html` in a browser, or run `make manual` for search over
every page. It can be published as it is, for example with GitHub Pages.

## Design

- **Calm and editorial.** A warm paper background, near-black ink and one
  burnt-orange accent for actions and the favourite mark. IBM Plex Serif for
  titles, Plex Sans for text, tabular figures for numbers. No gradients and
  no tag chips.
- **Adaptive.** Side navigation on wide windows and a bottom bar on phones.
  Lists are kept to a readable width, and nothing overflows the window on a
  desktop or a phone (`layout.spec.ts`).
- **Light, dark or system.** Both palettes are designed, not inverted.
- **Accessible.** Every control has a label and every list item is one node
  for screen readers. Errors say what happened and what to do next.

## Third-party software

- IBM Plex fonts, under the SIL Open Font License (`app/assets/fonts`,
  `docs/manual/assets/fonts/OFL.txt`).
- Flutter packages: `flutter_riverpod`, `go_router`, `http`,
  `shared_preferences`, `device_calendar`, `timezone`, `flutter_timezone`,
  `url_launcher`, `flutter_secure_storage`, `passkeys`, `intl`. Server
  packages: `shelf`, `shelf_router`, `shelf_static`, `sqlite3`,
  `pointycastle`, `crypto`. The test runner is Playwright.
- Story data comes from the [Hacker News Search API](https://hn.algolia.com/api)
  by Algolia.
