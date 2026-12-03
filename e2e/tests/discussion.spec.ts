import { itemResponse, NOW, STORIES } from '../fixtures/hn.ts';
import { expect, newPerson, test } from '../support/test.ts';

const [ledgerline] = STORIES;
const askHn = STORIES[3];

interface Node {
  author: string | null;
  children: Node[];
}

/** The pulse figures, worked out here independently of the app. */
function expectedPulse(id: number) {
  const item = itemResponse(id)!;
  const authors = new Set<string>();
  let comments = 0;
  let depth = 0;
  const walk = (nodes: Node[], level: number) => {
    for (const node of nodes) {
      comments += 1;
      if (node.author) authors.add(node.author);
      depth = Math.max(depth, level);
      walk(node.children, level + 1);
    }
  };
  walk(item.children as Node[], 1);
  const hours = (NOW.getTime() - item.created_at_i * 1000) / 3_600_000;
  return { comments, people: authors.size, depth, pointsPerHour: Math.round(item.points / hours) };
}

test.describe('Discussion', () => {
  test.beforeEach(async ({ app }) => {
    await app.register(newPerson());
  });

  test('shows the item from /items/:id with its discussion pulse', async ({ app, page }) => {
    await page.getByRole('group', { name: ledgerline.title }).getByRole('button', { name: '38 comments, open the discussion' }).click();
    await expect(app.heading('Discussion')).toBeVisible();
    await expect(app.heading('Discussion pulse')).toBeVisible();
    expect(app.outsideRequests).toContain(`https://hn.algolia.com/api/v1/items/${ledgerline.id}`);

    const pulse = expectedPulse(ledgerline.id);
    expect(pulse.comments).toBe(38);
    for (const figure of [
      `${pulse.comments} comments`,
      `${pulse.people} people`,
      `${pulse.depth} levels deep`,
      `${pulse.pointsPerHour} points per hour`,
    ]) {
      await expect(app.text(figure)).toBeVisible();
    }
    await expect(app.text('mirela_c, who posted the story, wrote 5 comments.')).toBeVisible();
  });

  test('threads can be collapsed and expanded', async ({ app, page }) => {
    await page.getByRole('group', { name: ledgerline.title }).getByRole('button', { name: '38 comments, open the discussion' }).click();
    const hide = page.getByRole('button', { name: /^Hide \d+ repl(y|ies)$/ }).first();
    const viewport = page.viewportSize()!;
    await page.mouse.move(viewport.width / 2, viewport.height / 2);
    for (let i = 0; i < 20 && (await hide.count()) === 0; i++) await page.mouse.wheel(0, 400);

    const label = (await hide.getAttribute('aria-label')) ?? (await hide.textContent())!;
    const count = label.replace(/^Hide /, '');
    await hide.click();
    const show = page.getByRole('button', { name: `Show ${count}` }).first();
    await expect(show).toBeVisible();
    await show.click();
    await expect(page.getByRole('button', { name: `Hide ${count}` }).first()).toBeVisible();
  });

  test('hostile markup in a comment stays inert text', async ({ app, page }) => {
    await page.getByRole('group', { name: ledgerline.title }).getByRole('button', { name: '38 comments, open the discussion' }).click();
    const mallory = app.text(/mallory · \d+ min ago/);
    const viewport = page.viewportSize()!;
    await page.mouse.move(viewport.width / 2, viewport.height / 2);
    for (let i = 0; i < 40 && (await mallory.count()) === 0; i++) {
      await page.mouse.wheel(0, 600);
      await page.waitForTimeout(80);
    }
    await expect(app.text(/Click here for the slides\./)).toBeVisible();

    // The javascript: link is shown as plain text, the <script> and the
    // <img onerror> are dropped, and nothing ran.
    await expect(page.locator('a[href^="javascript:" i]')).toHaveCount(0);
    await expect(page.getByRole('link', { name: 'here' })).toHaveCount(0);
    await expect(page.getByText(/alert\(/)).toHaveCount(0);
    await expect(page.locator('img[src="x"]')).toHaveCount(0);
    expect(app.dialogs).toEqual([]);
  });

  test('the article and the Hacker News page open in the browser', async ({ app, page }) => {
    await page.getByRole('group', { name: ledgerline.title }).getByRole('button', { name: '38 comments, open the discussion' }).click();

    let popup = page.context().waitForEvent('page');
    await app.button('Read the article').click();
    await expect(await popup).toHaveURL(ledgerline.url!);

    popup = page.context().waitForEvent('page');
    await app.button('Open on Hacker News').click();
    await expect(await popup).toHaveURL(`https://news.ycombinator.com/item?id=${ledgerline.id}`);
  });

  test('an Ask HN post shows its text', async ({ app, page }) => {
    await page.getByRole('group', { name: askHn.title }).getByRole('button', { name: '17 comments, open the discussion' }).click();
    await expect(app.text(/I save dozens of articles a week and read maybe two\./)).toBeVisible();
    await expect(app.text(/What has worked for you\?/)).toBeVisible();
    await expect(app.button('Read the article')).toHaveCount(0);
  });
});
