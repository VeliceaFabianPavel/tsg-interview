import { STORIES } from '../fixtures/hn.ts';
import { expect, newPerson, test } from '../support/test.ts';

/**
 * The same screens adapt to the window: a navigation bar at the bottom on
 * a phone, a side rail with the content in a readable column on a wide
 * screen. Runs in the "desktop" and "phone" projects.
 */
test('navigation sits where the hand or the eye expects it', async ({ app, page, isMobile }) => {
  await app.register(newPerson());
  const viewport = page.viewportSize()!;
  const tabs = await app.tab('Favourites').boundingBox();
  const tile = (await page.getByRole('group', { name: STORIES[0].title }).boundingBox())!;

  if (isMobile) {
    // Bottom navigation bar, the list as wide as the screen.
    expect(tabs!.y).toBeGreaterThan(viewport.height - 100);
    expect(tile.width).toBeGreaterThan(viewport.width - 40);
  } else {
    // Side navigation, the list in a column of at most 760 px.
    expect(tabs!.x).toBeLessThan(240);
    expect(tile.width).toBeLessThanOrEqual(760);
  }
});

test('nothing overflows the window', async ({ app, page }) => {
  await app.register(newPerson());
  for (const tab of ['Front page', 'Favourites', 'Account'] as const) {
    await app.tab(tab).click();
    await page.waitForTimeout(300);
    // Flutter draws on a canvas the size of the window, so look at what it
    // lays out: every control and text block it exposes must fit across.
    const widest = await page.evaluate(() =>
      Math.max(...[...document.querySelectorAll('flt-semantics')].map((e) => e.getBoundingClientRect().right)),
    );
    expect(widest, tab).toBeLessThanOrEqual(page.viewportSize()!.width + 1);
  }
});
