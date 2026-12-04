import { mkdir } from 'node:fs/promises';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

import type { Locator, Page } from '@playwright/test';

/** Where the manual keeps its figures (also used by the README). */
export const IMAGES = resolve(dirname(fileURLToPath(import.meta.url)), '../../docs/manual/images');

/** Where the numbered badge sits, relative to the element it marks. */
export type Side = 'left' | 'right' | 'top' | 'bottom' | 'inside';

export interface Callout {
  /** The element to mark. */
  on: Locator;
  /** The number the manual's steps refer to. */
  n: number;
  side?: Side;
}

/**
 * Saves a screenshot of the page with numbered callouts drawn over it.
 *
 * Flutter paints on a canvas, so the callouts are an overlay laid on top
 * of it for the moment of the screenshot, placed from the boxes of the
 * accessibility nodes Flutter exposes. The colour is the app's own accent.
 */
export async function figure(
  page: Page,
  name: string,
  callouts: Callout[] = [],
  options: { clip?: { x: number; y: number; width: number; height: number } } = {},
) {
  // No hover highlight on whatever the pointer happens to rest on.
  await page.mouse.move(1, 1);
  await page.waitForTimeout(150);
  const marks = [];
  for (const c of callouts) {
    const box = await c.on.boundingBox();
    if (!box) throw new Error(`Callout ${c.n} of "${name}" has nothing to mark`);
    marks.push({ ...box, n: c.n, side: c.side ?? 'left' });
  }
  await page.evaluate((items) => {
    const layer = document.createElement('div');
    layer.id = 'manual-callouts';
    layer.style.cssText = 'position:fixed;inset:0;pointer-events:none;z-index:2147483647';
    for (const m of items) {
      const ring = document.createElement('div');
      ring.style.cssText =
        `position:absolute;left:${m.x - 3}px;top:${m.y - 3}px;width:${m.width + 6}px;` +
        `height:${m.height + 6}px;border:2px solid #B23A0A;border-radius:6px`;
      const badge = document.createElement('div');
      badge.textContent = String(m.n);
      const size = 22;
      const cx = m.x + m.width / 2 - size / 2;
      const cy = m.y + m.height / 2 - size / 2;
      const [left, top] = {
        left: [m.x - size - 8, cy],
        right: [m.x + m.width + 8, cy],
        top: [cx, m.y - size - 8],
        bottom: [cx, m.y + m.height + 8],
        inside: [m.x + 4, m.y + 4],
      }[m.side as string] as [number, number];
      badge.style.cssText =
        `position:absolute;left:${Math.max(2, left)}px;top:${Math.max(2, top)}px;width:${size}px;height:${size}px;` +
        'border-radius:50%;background:#B23A0A;color:#fff;text-align:center;' +
        'font:600 13px/22px system-ui,-apple-system,"Segoe UI",sans-serif;box-shadow:0 0 0 2px #fff';
      layer.append(ring, badge);
    }
    document.body.append(layer);
  }, marks);
  await mkdir(IMAGES, { recursive: true });
  await page.screenshot({ path: `${IMAGES}/${name}.png`, animations: 'disabled', clip: options.clip });
  await page.evaluate(() => document.getElementById('manual-callouts')?.remove());
}
