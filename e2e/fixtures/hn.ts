/**
 * A synthetic Hacker News, served in place of hn.algolia.com.
 *
 * Every title, author and comment here is invented; links point to
 * example.com-style domains. The data is fixed, so screenshots and
 * assertions do not change from one run to the next.
 *
 * "Now" for the app is Friday 4 December 2026, 10:00 in Bucharest. Stories
 * are spread over the week before, so every kind of reading slot shows up:
 * even days (Tue, Thu) 12:00–18:00, odd days (Mon, Wed, Fri) 14:00–20:00,
 * weekend 08:00–12:00.
 */
import type { Page, Route } from '@playwright/test';

export const NOW = new Date('2026-12-04T10:00:00+02:00');

export interface Story {
  id: number;
  title: string;
  url: string | null;
  author: string;
  /** Local Bucharest time, ISO with offset. */
  published: string;
  points: number;
  comments: number;
  text?: string;
}

/** The front page, in rank order. */
export const STORIES: Story[] = [
  { id: 46100001, title: 'Show HN: Ledgerline – plain-text accounting that renders to a calendar', url: 'https://github.com/example/ledgerline', author: 'mirela_c', published: '2026-12-04T08:12:00+02:00', points: 412, comments: 38 },
  { id: 46100002, title: 'The long afterlife of the RSS reader', url: 'https://blog.example.com/rss-afterlife', author: 'tgrant', published: '2026-12-03T19:40:00+02:00', points: 389, comments: 21 },
  { id: 46100003, title: 'We replaced our build system with 2,000 lines of Make', url: 'https://engineering.example.org/make-again', author: 'ovidiu', published: '2026-12-03T11:05:00+02:00', points: 301, comments: 24 },
  { id: 46100004, title: 'Ask HN: How do you keep a reading list you actually finish?', url: null, author: 'quietlamp', published: '2026-12-02T16:30:00+02:00', points: 276, comments: 17, text: '<p>I save dozens of articles a week and read maybe two. Bookmarks, read-later apps, browser tabs: nothing sticks.<p>What has worked for you?' },
  { id: 46100005, title: 'Why passkeys took ten years to arrive', url: 'https://research.example.net/passkeys-decade', author: 'adrianb', published: '2026-12-02T09:15:00+02:00', points: 254, comments: 16 },
  { id: 46100006, title: 'A field guide to clock skew in distributed systems', url: 'https://notes.example.com/clock-skew', author: 'h_lindqvist', published: '2026-12-01T21:50:00+02:00', points: 231, comments: 14 },
  { id: 46100007, title: 'SQLite as an application file format, ten years on', url: 'https://www.example.org/sqlite-file-format', author: 'pdumitru', published: '2026-12-01T13:20:00+02:00', points: 219, comments: 12 },
  { id: 46100008, title: 'The surprising economics of night trains', url: 'https://magazine.example.com/night-trains', author: 'railfan42', published: '2026-11-30T18:45:00+02:00', points: 198, comments: 11 },
  { id: 46100009, title: 'Show HN: I built a tide clock out of an e-ink display', url: 'https://github.com/example/tide-ink', author: 'saltmarsh', published: '2026-11-30T07:30:00+02:00', points: 187, comments: 9 },
  { id: 46100010, title: 'Reading old manuals: what 1980s documentation got right', url: 'https://archive.example.net/old-manuals', author: 'kbennett', published: '2026-11-29T15:10:00+02:00', points: 176, comments: 8 },
  { id: 46100011, title: 'Postgres 19 adds temporal tables', url: 'https://www.example.com/pg19-temporal', author: 'dbnerd', published: '2026-11-29T10:00:00+02:00', points: 165, comments: 8 },
  { id: 46100012, title: 'Typography for engineers: a short course', url: 'https://type.example.org/course', author: 'serifsans', published: '2026-11-28T20:25:00+02:00', points: 154, comments: 7 },
  { id: 46100013, title: 'How we cut our cloud bill by moving one cron job', url: 'https://blog.example.net/one-cron-job', author: 'frugalops', published: '2026-11-28T09:40:00+02:00', points: 149, comments: 7 },
  { id: 46100014, title: 'The hidden cost of feature flags', url: 'https://engineering.example.com/flag-debt', author: 'lmoreau', published: '2026-12-04T07:05:00+02:00', points: 141, comments: 6 },
  { id: 46100015, title: 'Rust in the kernel: a year of shipping drivers', url: 'https://lwn.example.org/rust-drivers', author: 'kernelcat', published: '2026-12-03T22:15:00+02:00', points: 133, comments: 6 },
  { id: 46100016, title: 'Launch HN: Quillstack (YC W27) – contracts that diff like code', url: 'https://quillstack.example.com', author: 'quillstack', published: '2026-12-03T15:00:00+02:00', points: 127, comments: 5 },
  { id: 46100017, title: 'An illustrated guide to B-trees', url: 'https://cs.example.edu/btrees', author: 'nodesplit', published: '2026-12-02T12:45:00+02:00', points: 118, comments: 5 },
  { id: 46100018, title: 'The case for boring technology, revisited', url: 'https://essays.example.com/boring-revisited', author: 'gsteele', published: '2026-12-01T08:30:00+02:00', points: 112, comments: 4 },
  { id: 46100019, title: 'Writing a GPU driver for a 30-year-old graphics card', url: 'https://retro.example.org/vga-driver', author: 'pixelpusher', published: '2026-11-30T21:05:00+02:00', points: 104, comments: 4 },
  { id: 46100020, title: 'What I learned running a bookshop for a year', url: 'https://www.example.net/bookshop-year', author: 'paperback', published: '2026-11-29T18:20:00+02:00', points: 97, comments: 3 },
];

/** Page 2 of the front page, reached by scrolling. */
export const MORE_STORIES: Story[] = [
  { id: 46100021, title: 'A minimal HTTP server in 300 lines of C', url: 'https://github.com/example/tinyhttpd', author: 'cstruct', published: '2026-12-03T09:00:00+02:00', points: 88, comments: 3 },
  { id: 46100022, title: 'Notes on running a mailing list for 15 years', url: 'https://lists.example.com/fifteen-years', author: 'listmom', published: '2026-12-02T20:10:00+02:00', points: 81, comments: 2 },
  { id: 46100023, title: 'The mathematics of shuffling a deck of cards', url: 'https://math.example.edu/riffle', author: 'stochastic', published: '2026-12-01T17:35:00+02:00', points: 76, comments: 2 },
  { id: 46100024, title: 'Show HN: A keyboard-only file manager for the terminal', url: 'https://github.com/example/kfm', author: 'hjkl', published: '2026-11-30T12:00:00+02:00', points: 70, comments: 1 },
];

export const ALL_STORIES = [...STORIES, ...MORE_STORIES];

function hit(story: Story, rank: number) {
  const date = new Date(story.published);
  return {
    objectID: String(story.id),
    story_id: story.id,
    title: story.title,
    url: story.url,
    author: story.author,
    created_at: date.toISOString(),
    created_at_i: Math.floor(date.getTime() / 1000),
    points: story.points,
    num_comments: story.comments,
    story_text: story.text ?? null,
    _tags: ['story', `author_${story.author}`, `story_${story.id}`, 'front_page'],
    _rank: rank,
  };
}

export function searchResponse(page: number) {
  const stories = page === 0 ? STORIES : page === 1 ? MORE_STORIES : [];
  return {
    hits: stories.map((s, i) => hit(s, page * STORIES.length + i + 1)),
    nbHits: ALL_STORIES.length,
    page,
    nbPages: 2,
    hitsPerPage: STORIES.length,
    query: '',
    params: `tags=front_page&page=${page}`,
  };
}

// --------------------------------------------------------------- comments

/** A deterministic pseudo-random generator, so trees are the same each run. */
function rng(seed: number) {
  let state = seed >>> 0;
  return () => {
    state = (state * 1664525 + 1013904223) >>> 0;
    return state / 2 ** 32;
  };
}

const PEOPLE = [
  'mirela_c', 'tgrant', 'ovidiu', 'quietlamp', 'adrianb', 'h_lindqvist', 'pdumitru', 'railfan42',
  'saltmarsh', 'kbennett', 'dbnerd', 'serifsans', 'frugalops', 'lmoreau', 'kernelcat', 'nodesplit',
];

const SAYINGS = [
  '<p>This matches my experience almost exactly. The hard part was never the tooling, it was deciding what to drop.',
  '<p>I tried something similar last year. It worked until the third person joined the project.',
  '<p>Counterpoint: the old approach was slow, but everybody understood it. That is worth more than it sounds.',
  '<p>Does anyone have numbers on this? The article claims a lot without a single benchmark.',
  '<p>The interesting bit is buried in the last section: <i>most of the gains came from deleting code</i>.',
  '<p>Previous discussion: <a href="https://news.ycombinator.com/item?id=46000001" rel="nofollow">https://news.ycombinator.com/item?id=46000001</a>',
  '<p>For anyone wondering how this works in practice:<p><pre><code>  $ ledger --period "this week" calendar\n  Mon  14:00  read: night trains\n</code></pre>',
  '<p>I am the author, happy to answer questions. The short version: we kept the data model and changed everything else.',
  '<p>Small nit: the chart in the second section has the axes swapped.',
  '<p>We did the exact opposite and it also worked. I suspect team size matters more than the technique.',
  '<p>This is the kind of post I come here for. Thanks for writing it up properly.',
  '<p>Honest question: what happens when the network partitions in the middle of step three?',
];

interface Comment {
  id: number;
  created_at: string;
  created_at_i: number;
  type: 'comment';
  author: string | null;
  text: string | null;
  parent_id: number;
  story_id: number;
  children: Comment[];
}

/** Builds a comment tree of exactly `total` comments for `story`. */
function commentTree(story: Story, total: number): Comment[] {
  const random = rng(story.id);
  const start = new Date(story.published).getTime();
  // Comments arrive between 12 minutes after posting and "now" (at most
  // 20 hours later), never in the future.
  const span = Math.min(20 * 60, (NOW.getTime() - start) / 60_000 - 15);
  let nextId = story.id * 100;
  const roots: Comment[] = [];
  const all: Comment[] = [];
  for (let i = 0; i < total; i++) {
    // Most activity in the first hours, a long tail afterwards.
    const minutes = Math.round(12 + (span - 12) * random() ** 2.2);
    const at = new Date(start + minutes * 60_000);
    const parent = all.length > 0 && random() < 0.55 ? all[Math.floor(random() * all.length)] : null;
    const comment: Comment = {
      id: nextId++,
      created_at: at.toISOString(),
      created_at_i: Math.floor(at.getTime() / 1000),
      type: 'comment',
      author: i % 9 === 4 ? story.author : PEOPLE[Math.floor(random() * PEOPLE.length)],
      text: SAYINGS[Math.floor(random() * SAYINGS.length)],
      parent_id: parent?.id ?? story.id,
      story_id: story.id,
      children: [],
    };
    (parent ? parent.children : roots).push(comment);
    all.push(comment);
  }
  return roots;
}

/** Comments with hostile markup, to prove they render as inert text. */
const HOSTILE: Comment[] = [
  {
    id: 4610000199,
    created_at: '2026-12-04T07:30:00.000Z',
    created_at_i: Math.floor(Date.parse('2026-12-04T07:30:00Z') / 1000),
    type: 'comment',
    author: 'mallory',
    text: '<p>Click <a href="javascript:alert(document.cookie)">here</a> for the slides.<script>alert("xss")</script><img src=x onerror="alert(1)">',
    parent_id: 46100001,
    story_id: 46100001,
    children: [],
  },
];

export function itemResponse(id: number) {
  const story = ALL_STORIES.find((s) => s.id === id);
  if (!story) return null;
  const date = new Date(story.published);
  const children = commentTree(story, story.id === 46100001 ? story.comments - HOSTILE.length : story.comments);
  if (story.id === 46100001) children.push(...HOSTILE);
  return {
    id: story.id,
    created_at: date.toISOString(),
    created_at_i: Math.floor(date.getTime() / 1000),
    type: 'story',
    author: story.author,
    title: story.title,
    url: story.url,
    text: story.text ?? null,
    points: story.points,
    parent_id: null,
    story_id: story.id,
    children,
    options: [],
  };
}

// ------------------------------------------------------------------ route

/**
 * Serves the synthetic API on `page` and answers any other outside request
 * with a small placeholder page (for links opened in a new tab). Returns the
 * list of every outside URL requested, for assertions.
 */
export async function mockHackerNews(page: Page): Promise<string[]> {
  const requested: string[] = [];
  await page.context().route(
    (url) => url.hostname !== 'localhost',
    async (route: Route) => {
      const url = new URL(route.request().url());
      requested.push(url.toString());
      if (url.hostname === 'hn.algolia.com') {
        const search = url.pathname.match(/^\/api\/v1\/search$/);
        const item = url.pathname.match(/^\/api\/v1\/items\/(\d+)$/);
        if (search && url.searchParams.get('tags') === 'front_page') {
          return route.fulfill({ json: searchResponse(Number(url.searchParams.get('page') ?? 0)) });
        }
        if (item) {
          const body = itemResponse(Number(item[1]));
          return body ? route.fulfill({ json: body }) : route.fulfill({ status: 404, json: { error: 'Not found' } });
        }
        return route.fulfill({ status: 400, json: { error: 'unexpected request' } });
      }
      return route.fulfill({
        contentType: 'text/html',
        body: `<!doctype html><title>${url.hostname}</title><h1>${url.hostname}</h1><p>${url.pathname}</p>`,
      });
    },
  );
  return requested;
}
