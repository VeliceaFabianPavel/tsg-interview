import { test as base, expect, type Locator, type Page } from '@playwright/test';

import { mockHackerNews, NOW } from '../fixtures/hn.ts';

export { expect };

export interface Person {
  name: string;
  email: string;
  password: string;
}

let counter = 0;

/** A new person with a unique email address. */
export function newPerson(name = 'Ana Popescu'): Person {
  counter += 1;
  const slug = name.toLowerCase().split(' ')[0];
  return {
    name,
    email: `${slug}.${Date.now().toString(36)}${counter}${Math.random().toString(36).slice(2, 6)}@example.com`,
    password: 'river stone lamp 42',
  };
}

/**
 * Drives the Flutter web app through its accessibility tree (Flutter
 * exposes it to the browser; main.dart turns it on for the web), the way a
 * screen reader would: by role and accessible name, never by pixel.
 */
export class App {
  constructor(readonly page: Page) {}

  /** Every request the page made to another origin. */
  outsideRequests: string[] = [];

  /** Messages of browser dialogs (alert, confirm ...) the page opened. */
  dialogs: string[] = [];

  async open(path = '/') {
    await this.page.goto(path);
    await this.page.locator('flt-semantics-host, flutter-view').first().waitFor({ state: 'attached' });
  }

  /**
   * Types into a text field. Flutter moves focus to its own editing
   * element when a field is tapped, so the text is typed with the keyboard
   * rather than set with `fill()`.
   */
  async type(field: string | Locator, value: string) {
    const target = typeof field === 'string' ? this.page.getByRole('textbox', { name: field }) : field;
    await target.click();
    await this.page.waitForTimeout(150);
    await this.page.keyboard.press('ControlOrMeta+A');
    await this.page.keyboard.type(value, { delay: 4 });
    await this.page.waitForTimeout(150);
  }

  button(name: string | RegExp) {
    return this.page.getByRole('button', { name, exact: typeof name === 'string' });
  }

  heading(name: string | RegExp) {
    return this.page.getByRole('heading', { name });
  }

  /**
   * Visible text. Flutter repeats snackbars and errors in hidden live
   * regions for screen readers (`flt-announcement-*`); those are skipped.
   */
  text(value: string | RegExp) {
    const page = this.page;
    // Plain text inside a section is often merged into the section's
    // accessible name, hence the label as well.
    return page
      .getByText(value)
      .or(page.getByLabel(value))
      .and(page.locator(':not(flt-announcement-polite):not(flt-announcement-assertive)'))
      .first();
  }

  tab(name: 'Front page' | 'Favourites' | 'Account') {
    return this.page.getByRole('tab', { name });
  }

  /** The tile of a story on the front page or favourites page. */
  story(title: string) {
    return this.page.getByRole('group').or(this.page.getByRole('button')).filter({ hasText: title }).first();
  }

  async register(person: Person) {
    await this.open('/');
    await this.button('Create an account').click();
    await this.type('Name', person.name);
    await this.type('Email', person.email);
    await this.type('Password', person.password);
    await this.button('Create account').click();
    await expect(this.heading('Front page')).toBeVisible();
  }

  async signIn(person: Pick<Person, 'email' | 'password'>) {
    await this.type('Email', person.email);
    await this.type('Password', person.password);
    await this.button('Sign in').click();
  }

  async signOut() {
    await this.tab('Account').click();
    await this.button('Sign out').click();
    await expect(this.heading('Sign in')).toBeVisible();
  }

  /** Saves the stories with these titles from the front page. */
  async addFavourites(...titles: string[]) {
    for (const title of titles) {
      const tile = this.page.getByRole('group', { name: title });
      await tile.scrollIntoViewIfNeeded();
      await tile.getByRole('button', { name: 'Add to favourites' }).click();
      await expect(tile.getByRole('button', { name: 'Remove from favourites' })).toBeVisible();
    }
  }
}

/**
 * Prepares a page for the app: a fixed time (Friday 4 December 2026,
 * 10:00 in Bucharest), the synthetic Hacker News, and a record of any
 * browser dialog.
 */
export async function prepare(page: Page): Promise<App> {
  await page.clock.setFixedTime(NOW);
  const app = new App(page);
  app.outsideRequests = await mockHackerNews(page);
  page.on('dialog', async (dialog) => {
    app.dialogs.push(dialog.message());
    await dialog.dismiss();
  });
  return app;
}

type Fixtures = { app: App };

/** `test` with a prepared [App]. */
export const test = base.extend<Fixtures>({
  app: async ({ page }, use) => {
    await use(await prepare(page));
  },
});
