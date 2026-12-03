import { STORIES } from '../fixtures/hn.ts';
import { expect, newPerson, test } from '../support/test.ts';

test.describe('Front page', () => {
  test.beforeEach(async ({ app }) => {
    await app.register(newPerson());
  });

  test('lists each story with title, author, date, comments and points', async ({ app }) => {
    const first = app.page.getByRole('group', { name: STORIES[0].title });
    await expect(first).toBeVisible();
    // Everything the brief asks for, in the order a reader sees it.
    await expect(first).toHaveAccessibleName(
      /^1 Show HN: Ledgerline .* github\.com 412 points by mirela_c Fri 4 Dec, 08:12$/,
    );
    await expect(first.getByRole('button', { name: '38 comments, open the discussion' })).toBeVisible();
    await expect(app.text('Hacker News · 20 stories · updated 10:00')).toBeVisible();
  });

  test('requests exactly the front-page endpoint of the brief', async ({ app }) => {
    await expect(app.page.getByRole('group', { name: STORIES[0].title })).toBeVisible();
    expect(app.outsideRequests[0]).toBe('https://hn.algolia.com/api/v1/search?tags=front_page');
  });

  test('filters by title, author or site', async ({ app, page }) => {
    await app.button('Filter stories').click();
    await app.type('Title, author or site', 'example.org');
    await expect(page.getByRole('group', { name: /We replaced our build system/ })).toBeVisible();
    await expect(page.getByRole('group', { name: /Ledgerline/ })).toHaveCount(0);

    await app.type('Title, author or site', 'saltmarsh');
    await expect(page.getByRole('group', { name: /tide clock/ })).toBeVisible();
    await expect(app.text('Hacker News · 1 of 20 stories')).toBeVisible();

    await app.type('Title, author or site', 'zeppelin');
    await expect(app.text('No matching stories')).toBeVisible();
  });

  test('sorts by comments, points or age', async ({ app, page }) => {
    await app.button('Sort stories').click();
    await page.getByRole('menuitemcheckbox', { name: 'Newest' }).click();
    const tiles = page.getByRole('group', { name: /^\d+ / });
    // Newest first: Ledgerline (Fri 08:12), then "feature flags" (Fri 07:05).
    await expect(tiles.nth(0)).toHaveAccessibleName(/Ledgerline/);
    await expect(tiles.nth(1)).toHaveAccessibleName(/feature flags/);
    // The front-page rank stays visible next to each story.
    await expect(tiles.nth(1)).toHaveAccessibleName(/^14 /);
  });

  test('loads the next page when scrolled to the end', async ({ app, page }) => {
    await expect(page.getByRole('group', { name: STORIES[0].title })).toBeVisible();
    for (let i = 0; i < 12 && (await page.getByRole('group', { name: /tinyhttpd|300 lines of C/ }).count()) === 0; i++) {
      await page.mouse.wheel(0, 2500);
      await page.waitForTimeout(250);
    }
    await expect(page.getByRole('group', { name: /A minimal HTTP server in 300 lines of C/ })).toBeVisible();
    expect(app.outsideRequests).toContain('https://hn.algolia.com/api/v1/search?tags=front_page&page=1');
  });

  test('opens the story in the browser, in a new tab', async ({ app, page }) => {
    const popup = page.context().waitForEvent('page');
    await page.getByRole('group', { name: STORIES[1].title }).click({ position: { x: 120, y: 12 } });
    const tab = await popup;
    await expect(tab).toHaveURL('https://blog.example.com/rss-afterlife');
    // The new tab cannot reach back into the app (rel=noopener).
    expect(await tab.evaluate(() => window.opener)).toBeNull();
  });

  test('a story without a link opens its Hacker News page', async ({ page }) => {
    const popup = page.context().waitForEvent('page');
    await page.getByRole('group', { name: /Ask HN: How do you keep a reading list/ }).click({ position: { x: 120, y: 12 } });
    await expect(await popup).toHaveURL('https://news.ycombinator.com/item?id=46100004');
  });
});
