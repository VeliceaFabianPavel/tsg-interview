import { STORIES } from '../fixtures/hn.ts';
import { expect, newPerson, prepare, test } from '../support/test.ts';

const [ledgerline, rss, make] = STORIES;

/** Matches an accessible name that starts with [text]. */
const startsWith = (text: string) => new RegExp(`^${text.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}`);

test.describe('Favourites', () => {
  test('saved stories appear on the favourites page and survive a reload', async ({ app, page }) => {
    await app.register(newPerson());
    await app.addFavourites(ledgerline.title, make.title);
    await expect(app.text('Saved to favourites')).toBeVisible();

    await app.tab('Favourites').click();
    await expect(app.heading('Favourites')).toBeVisible();
    await expect(app.text('2 stories · kept on this device')).toBeVisible();
    // Most recently saved first.
    const tiles = page.getByRole('group', { name: /^(Show HN: Ledgerline|We replaced)/ });
    await expect(tiles.nth(0)).toHaveAccessibleName(startsWith(make.title));
    await expect(tiles.nth(1)).toHaveAccessibleName(/^Show HN: Ledgerline/);

    await page.reload();
    await app.tab('Favourites').click();
    await expect(app.text('2 stories · kept on this device')).toBeVisible();
  });

  test('a favourite can be removed, and the removal undone', async ({ app, page }) => {
    await app.register(newPerson());
    await app.addFavourites(rss.title);
    await app.tab('Favourites').click();
    const tile = page.getByRole('group', { name: startsWith(rss.title) });
    await tile.getByRole('button', { name: 'Remove from favourites' }).click();
    await expect(app.text('Removed from favourites')).toBeVisible();
    await expect(app.text('No favourites yet')).toBeVisible();

    await app.button('Undo').click();
    await expect(tile).toBeVisible();
  });

  test('each account has its own favourites on a shared browser', async ({ app }) => {
    await app.register(newPerson('Ana Popescu'));
    await app.addFavourites(ledgerline.title);
    await app.signOut();

    await app.register(newPerson('Ion Marin'));
    await app.tab('Favourites').click();
    await expect(app.text('No favourites yet')).toBeVisible();
  });

  test('stories open in the browser from the favourites page too', async ({ app, page }) => {
    await app.register(newPerson());
    await app.addFavourites(make.title);
    await app.tab('Favourites').click();
    const popup = page.context().waitForEvent('page');
    await page.getByRole('group', { name: startsWith(make.title) }).click({ position: { x: 120, y: 12 } });
    await expect(await popup).toHaveURL(make.url!);
  });
});

test('favourites are not shared between browsers', async ({ app, browser }) => {
  const ana = newPerson();
  await app.register(ana);
  await app.addFavourites(ledgerline.title);

  // Favourites live on the device (as the brief asks), not on the server.
  const other = await browser.newContext();
  const second = await prepare(await other.newPage());
  await second.open('/');
  await second.signIn(ana);
  await second.tab('Favourites').click();
  await expect(second.text('No favourites yet')).toBeVisible();
  await other.close();
});
