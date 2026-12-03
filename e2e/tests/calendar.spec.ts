import { readFile } from 'node:fs/promises';

import { type Story, STORIES } from '../fixtures/hn.ts';
import { expect, newPerson, test } from '../support/test.ts';

/**
 * The reading-slot rule of the brief, checked in the file the user gets.
 * Bucharest is UTC+2 in December, so 14:00 local is 12:00Z.
 */
const SLOTS: { story: Story; shown: string; start: string; end: string }[] = [
  // Friday: an "odd" day, 14:00–20:00.
  { story: STORIES[0], shown: 'Fri 4 Dec, 14:00–20:00', start: '20261204T120000Z', end: '20261204T180000Z' },
  // Thursday: an "even" day, 12:00–18:00.
  { story: STORIES[2], shown: 'Thu 3 Dec, 12:00–18:00', start: '20261203T100000Z', end: '20261203T160000Z' },
  // Wednesday: odd.
  { story: STORIES[4], shown: 'Wed 2 Dec, 14:00–20:00', start: '20261202T120000Z', end: '20261202T180000Z' },
  // Tuesday, published at 21:50: the slot is still that Tuesday, 12:00–18:00.
  { story: STORIES[5], shown: 'Tue 1 Dec, 12:00–18:00', start: '20261201T100000Z', end: '20261201T160000Z' },
  // Monday, published at 07:30, before its window: odd.
  { story: STORIES[8], shown: 'Mon 30 Nov, 14:00–20:00', start: '20261130T120000Z', end: '20261130T180000Z' },
  // Sunday and Saturday: weekend, 08:00–12:00.
  { story: STORIES[9], shown: 'Sun 29 Nov, 08:00–12:00', start: '20261129T060000Z', end: '20261129T100000Z' },
  { story: STORIES[11], shown: 'Sat 28 Nov, 08:00–12:00', start: '20261128T060000Z', end: '20261128T100000Z' },
];

/** The events of an iCalendar file, by UID, with folded lines joined. */
function parseIcs(text: string) {
  const lines = text.replace(/\r\n[ \t]/g, '').split('\r\n');
  const events = new Map<string, Record<string, string>>();
  let current: Record<string, string> | null = null;
  for (const line of lines) {
    if (line === 'BEGIN:VEVENT') current = {};
    else if (line === 'END:VEVENT' && current) {
      events.set(current.UID, current);
      current = null;
    } else if (current) {
      const colon = line.indexOf(':');
      current[line.slice(0, colon)] = line.slice(colon + 1);
    }
  }
  return { lines, events };
}

test.describe('Calendar', () => {
  test('favourites go to the calendar in the reading slot of the day they were published', async ({ app, page }) => {
    await app.register(newPerson());
    await app.addFavourites(...SLOTS.map((s) => s.story.title));
    await app.tab('Favourites').click();

    // Each favourite shows its slot before anything is exported.
    for (const { story, shown } of SLOTS) {
      await expect(page.getByRole('group', { name: story.title })).toHaveAccessibleName(new RegExp(`${shown}$`));
    }

    await app.button('Add all to calendar').click();
    await expect(app.heading('Add to calendar')).toBeVisible();
    await expect(page.getByRole('row', { name: 'Monday, Wednesday and Friday 14:00–20:00' })).toBeVisible();
    await expect(page.getByRole('row', { name: 'Tuesday and Thursday 12:00–18:00' })).toBeVisible();
    await expect(page.getByRole('row', { name: 'Saturday and Sunday 08:00–12:00' })).toBeVisible();

    const download = page.waitForEvent('download');
    await app.button('Download calendar file').click();
    const file = await download;
    expect(file.suggestedFilename()).toBe('dispatch-favourites-20261204.ics');
    const { lines, events } = parseIcs(await readFile(await file.path(), 'utf8'));

    expect(lines[0]).toBe('BEGIN:VCALENDAR');
    expect(events.size).toBe(SLOTS.length);
    for (const { story, start, end } of SLOTS) {
      const event = events.get(`hn-story-${story.id}@dispatch`);
      expect(event, story.title).toBeDefined();
      expect(event!.DTSTART, story.title).toBe(start);
      expect(event!.DTEND, story.title).toBe(end);
      expect(event!.URL).toBe(story.url);
    }

    // Title, author, link and date travel with each event, escaped as
    // RFC 5545 requires (the comma in "2,000").
    const make = events.get(`hn-story-${STORIES[2].id}@dispatch`)!;
    expect(make.SUMMARY).toBe('We replaced our build system with 2\\,000 lines of Make');
    expect(make.DESCRIPTION).toContain('Author: ovidiu');
    expect(make.DESCRIPTION).toContain('Published: Thursday 3 December 2026\\, 11:05');
    expect(make.DESCRIPTION).toContain('Link: https://engineering.example.org/make-again');

    // A confirmation once the events are saved.
    await expect(page.getByRole('heading', { name: 'Calendar file ready' }).or(app.text('Calendar file ready'))).toBeVisible();
    await app.button('Done').click();
    await expect(page.getByRole('group', { name: STORIES[0].title })).toHaveAccessibleName(/in your calendar$/);
  });

  test('a single story can be added from its discussion page', async ({ app, page }) => {
    await app.register(newPerson());
    await page.getByRole('group', { name: STORIES[1].title }).getByRole('button', { name: /comments, open the discussion/ }).click();
    await app.button('Add to calendar').click();
    await expect(app.text('Thu 3 Dec 12:00–18:00 The long afterlife of the RSS reader')).toBeVisible();

    const download = page.waitForEvent('download');
    await app.button('Download calendar file').click();
    const { events } = parseIcs(await readFile(await (await download).path(), 'utf8'));
    expect([...events.keys()]).toEqual([`hn-story-${STORIES[1].id}@dispatch`]);
    expect(events.get(`hn-story-${STORIES[1].id}@dispatch`)!.DTSTART).toBe('20261203T100000Z');
  });
});
