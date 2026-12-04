/**
 * The figures of the user manual and the README, taken from the real app
 * against the synthetic Hacker News. Run with `npm run screenshots`; the
 * images land in docs/manual/images/.
 *
 * Every figure is also a check: if a screen loses a control the manual
 * points at, the callout finds nothing to mark and the run fails.
 */
import { devices, type Page } from '@playwright/test';

import { STORIES } from '../fixtures/hn.ts';
import { addVirtualAuthenticator } from '../support/authenticator.ts';
import { figure } from '../support/screenshots.ts';
import { type App, expect, newPerson, prepare, test } from '../support/test.ts';

const ana = () => ({ ...newPerson('Ana Popescu') });

/** Lets Flutter finish its transitions before a screenshot. */
const settle = (page: Page, ms = 500) => page.waitForTimeout(ms);

async function openDiscussion(app: App, title: string) {
  await app.page.getByRole('group', { name: title }).getByRole('button', { name: /open the discussion/ }).click();
  await expect(app.heading('Discussion pulse')).toBeVisible();
  await settle(app.page);
}

test.describe('Manual figures', () => {
  test('signing in and creating an account', async ({ app, page }) => {
    await app.open('/');
    await expect(app.heading('Sign in')).toBeVisible();
    await settle(page);
    await figure(page, 'sign-in', [
      { on: page.getByRole('textbox', { name: 'Email' }), n: 1 },
      { on: page.getByRole('textbox', { name: 'Password' }), n: 2 },
      { on: app.button('Sign in'), n: 3 },
      { on: app.button('Sign in with a passkey'), n: 4 },
      { on: app.button('Create an account'), n: 5, side: 'right' },
    ]);

    await app.button('Create an account').click();
    const person = ana();
    await app.type('Name', person.name);
    await app.type('Email', person.email.replace(/^[^@]+/, 'ana.popescu'));
    await app.type('Password', person.password);
    await page.mouse.click(5, 5);
    await settle(page);
    await figure(page, 'register', [
      { on: page.getByRole('textbox', { name: 'Name' }), n: 1 },
      { on: page.getByRole('textbox', { name: 'Email' }), n: 2 },
      { on: page.getByRole('textbox', { name: 'Password' }), n: 3 },
      { on: app.button('Create account'), n: 4 },
    ]);
  });

  test('the front page', async ({ app, page }) => {
    await app.register(ana());
    await settle(page);
    const first = page.getByRole('group', { name: STORIES[0].title });
    await figure(page, 'front-page', [
      { on: app.button('Filter stories'), n: 1, side: 'left' },
      { on: app.button('Sort stories'), n: 2, side: 'right' },
      { on: first, n: 3 },
      { on: first.getByRole('button', { name: /open the discussion/ }), n: 4, side: 'bottom' },
      { on: first.getByRole('button', { name: 'Add to favourites' }), n: 5, side: 'left' },
      { on: app.tab('Favourites'), n: 6, side: 'right' },
    ]);
    await figure(page, 'front-page-plain');

    await app.button('Filter stories').click();
    await app.type('Title, author or site', 'show hn');
    await settle(page);
    await figure(page, 'front-page-filter', [
      { on: page.getByRole('textbox', { name: 'Title, author or site' }), n: 1 },
      { on: app.text('Hacker News · 2 of 20 stories'), n: 2, side: 'right' },
      { on: app.button('Close filter'), n: 3, side: 'bottom' },
    ]);
    await app.button('Close filter').click();

    await app.button('Sort stories').click();
    await settle(page);
    await figure(page, 'front-page-sort', [{ on: page.getByRole('menu'), n: 1 }]);
    await page.getByRole('menuitemcheckbox', { name: 'Most comments' }).click();
    await settle(page);
  });

  test('a discussion and its pulse', async ({ app, page }) => {
    await app.register(ana());
    await page.setViewportSize({ width: 1280, height: 1000 });
    await openDiscussion(app, STORIES[0].title);
    await figure(page, 'discussion', [
      { on: app.button('Back'), n: 1, side: 'bottom' },
      { on: app.button('Read the article'), n: 2, side: 'bottom' },
      { on: app.button('Open on Hacker News'), n: 3, side: 'bottom' },
      { on: app.button('Add to calendar'), n: 4, side: 'bottom' },
      { on: app.button('Add to favourites'), n: 5, side: 'left' },
      { on: app.heading('Discussion pulse'), n: 6 },
    ]);

    // The pulse on its own, in a taller window so it fits whole, cropped
    // to the column it sits in.
    await page.setViewportSize({ width: 1280, height: 1500 });
    await settle(page);
    const heading = (await app.heading('Discussion pulse').boundingBox())!;
    await page.mouse.move(640, 700);
    await page.mouse.wheel(0, heading.y - 110);
    await settle(page);
    const top = (await app.heading('Discussion pulse').boundingBox())!.y - 24;
    const bottom = (await app.text(/^Liveliest threads/).boundingBox())!.y + 300;
    await figure(
      page,
      'discussion-pulse',
      [
        { on: page.getByText(/^38 comments$/), n: 1 },
        { on: app.text(/^Comments per hour over the first 24 hours/), n: 2 },
        { on: app.text('Most active'), n: 3 },
        { on: app.text('Liveliest threads'), n: 4 },
      ],
      { clip: { x: 220, y: top, width: 840, height: bottom - top } },
    );

    await page.setViewportSize({ width: 1280, height: 900 });
    const hide = page.getByRole('button', { name: /^Hide \d+ repl/ }).first();
    await page.mouse.move(640, 450);
    await page.mouse.wheel(0, -100_000);
    for (let i = 0; i < 30 && (await hide.count()) === 0; i++) {
      await page.mouse.wheel(0, 300);
      await page.waitForTimeout(100);
    }
    // Bring the first collapsible thread to the upper part of the window.
    await page.mouse.wheel(0, (await hide.boundingBox())!.y - 260);
    await settle(page);
    await figure(page, 'discussion-comments', [{ on: hide, n: 1, side: 'right' }]);
  });

  test('favourites and the calendar', async ({ app, page }) => {
    await app.register(ana());
    // One story for each kind of day.
    await app.addFavourites(STORIES[0].title, STORIES[2].title, STORIES[5].title, STORIES[11].title);
    await app.tab('Favourites').click();
    await expect(app.text('Saved to favourites')).toBeHidden({ timeout: 10_000 });
    await settle(page);
    const first = page.getByRole('group', { name: STORIES[11].title });
    await figure(page, 'favourites', [
      { on: first.getByRole('button', { name: 'Remove from favourites' }), n: 1, side: 'left' },
      { on: page.getByRole('button', { name: `Add "${STORIES[11].title}" to the calendar` }), n: 2, side: 'right' },
      { on: app.button('Add all to calendar'), n: 3, side: 'right' },
      { on: app.button('More'), n: 4, side: 'left' },
    ]);

    await app.button('Add all to calendar').click();
    await expect(app.heading('Add to calendar')).toBeVisible();
    await settle(page);
    await figure(page, 'calendar-sheet', [
      { on: page.getByRole('table'), n: 1, side: 'left' },
      { on: app.text(/^Sat 28 Nov/), n: 2, side: 'left' },
      { on: app.button('Download calendar file'), n: 3, side: 'left' },
    ]);

    const download = page.waitForEvent('download');
    await app.button('Download calendar file').click();
    await download;
    await expect(app.text('Calendar file ready')).toBeVisible();
    await settle(page);
    await figure(page, 'calendar-done', [{ on: app.button('Done'), n: 1, side: 'right' }]);
    await app.button('Done').click();
    await settle(page);
    await figure(page, 'favourites-in-calendar', [
      { on: app.text(/in your calendar/), n: 1, side: 'right' },
    ]);

    await first.getByRole('button', { name: 'Remove from favourites' }).click();
    await expect(app.button('Undo')).toBeVisible();
    await settle(page, 300);
    await figure(page, 'favourites-undo', [{ on: app.button('Undo'), n: 1, side: 'left' }]);
  });

  test('the account, passkeys and signing out', async ({ app, page }) => {
    await addVirtualAuthenticator(page);
    // A readable address for the one figure that shows it (the database is
    // new on every run, so it is free).
    await app.register({ ...ana(), email: 'ana.popescu@example.com' });
    await app.tab('Account').click();
    await expect(app.text('You have no passkey yet.')).toBeVisible();
    await page.setViewportSize({ width: 1280, height: 1100 });
    await settle(page);
    await figure(page, 'account', [
      { on: app.button('Add a passkey'), n: 1, side: 'right' },
      { on: page.getByRole('radio', { name: 'Same as the device' }), n: 2 },
      { on: app.button('Sign out'), n: 3, side: 'right' },
      { on: app.button('Sign out on all devices'), n: 4, side: 'right' },
    ]);

    await app.button('Add a passkey').click();
    await expect(app.text('Name this passkey')).toBeVisible();
    await app.type('Passkey name', 'Laptop');
    await settle(page);
    await figure(page, 'passkey-name', [
      { on: page.getByRole('textbox', { name: 'Passkey name' }), n: 1 },
      { on: app.button('Continue'), n: 2, side: 'right' },
    ]);
    await app.button('Continue').click();
    await expect(app.button('Remove passkey Laptop')).toBeVisible();
    await settle(page, 300);
    await figure(page, 'account-passkey', [
      { on: page.getByRole('group', { name: /^Laptop Added/ }), n: 1 },
      { on: app.button('Remove passkey Laptop'), n: 2, side: 'right' },
    ]);

    await app.button('Sign out on all devices').click();
    await expect(app.button('Sign out everywhere')).toBeVisible();
    await settle(page);
    await figure(page, 'sign-out-everywhere', [{ on: app.button('Sign out everywhere'), n: 1, side: 'right' }]);
  });
});

test.describe('README figures', () => {
  test('phone screens', async ({ browser }) => {
    const context = await browser.newContext({ ...devices['Pixel 7'], timezoneId: 'Europe/Bucharest', locale: 'en-GB' });
    const app = await prepare(await context.newPage());
    await app.register(ana());
    await settle(app.page);
    await figure(app.page, 'phone-front-page');
    await app.addFavourites(STORIES[0].title, STORIES[2].title, STORIES[5].title);
    await app.tab('Favourites').click();
    await expect(app.text('Saved to favourites')).toBeHidden({ timeout: 10_000 });
    await settle(app.page);
    await figure(app.page, 'phone-favourites');
    await app.tab('Front page').click();
    await openDiscussion(app, STORIES[0].title);
    await figure(app.page, 'phone-discussion');
    await context.close();
  });

  test('dark appearance', async ({ app, page }) => {
    await app.register(ana());
    await app.tab('Account').click();
    await page.getByRole('radio', { name: 'Dark' }).click();
    await app.tab('Front page').click();
    await settle(page);
    await figure(page, 'front-page-dark');
  });
});
