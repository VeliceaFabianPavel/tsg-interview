import { STORIES } from '../fixtures/hn.ts';
import { expect, newPerson, test } from '../support/test.ts';

test.describe('Security', () => {
  test('the page is served with a strict Content Security Policy and hardening headers', async ({ request }) => {
    const response = await request.get('/');
    expect(response.status()).toBe(200);
    const headers = response.headers();
    const csp = headers['content-security-policy'];
    expect(csp).toContain("default-src 'self'");
    // No inline or third-party scripts; WebAssembly for the Flutter engine.
    expect(csp).toContain("script-src 'self' 'wasm-unsafe-eval'");
    expect(csp).not.toMatch(/script-src[^;]*'unsafe-inline'/);
    expect(csp).toContain('connect-src \'self\' https://hn.algolia.com');
    expect(csp).toContain("frame-ancestors 'none'");
    expect(csp).toContain("object-src 'none'");
    expect(headers).toMatchObject({
      'x-content-type-options': 'nosniff',
      'x-frame-options': 'DENY',
      'referrer-policy': 'no-referrer',
      'cross-origin-opener-policy': 'same-origin',
    });
    expect(headers['permissions-policy']).toContain('camera=()');
  });

  test('a whole session runs without a CSP violation and talks only to its own server and Hacker News', async ({ app, page }) => {
    const problems: string[] = [];
    page.on('console', (m) => {
      if (m.type() === 'error' && /Content Security Policy|Refused to/.test(m.text())) problems.push(m.text());
    });
    page.on('pageerror', (e) => problems.push(e.message));

    await app.register(newPerson());
    await app.addFavourites(STORIES[0].title);
    await page.getByRole('group', { name: STORIES[0].title }).getByRole('button', { name: /open the discussion/ }).click();
    await expect(app.heading('Discussion pulse')).toBeVisible();
    await app.button('Back').click();
    await app.tab('Favourites').click();
    await app.tab('Account').click();
    await expect(app.button('Add a passkey')).toBeVisible();

    expect(problems).toEqual([]);
    expect(app.outsideRequests.length).toBeGreaterThan(0);
    for (const url of app.outsideRequests) expect(new URL(url).origin).toBe('https://hn.algolia.com');
  });

  test('the API refuses other websites and requests without the client header', async ({ request }) => {
    const credentials = { email: 'nobody@example.com', password: 'river stone lamp 42' };
    const foreign = await request.post('/api/v1/auth/login', {
      headers: { origin: 'https://evil.example', 'x-dispatch-client': 'web' },
      data: credentials,
    });
    expect(foreign.status()).toBe(403);
    expect(foreign.headers()['access-control-allow-origin']).toBeUndefined();

    // A plain HTML form cannot set this header, so it cannot post here.
    const bare = await request.post('/api/v1/auth/login', { data: credentials });
    expect(bare.status()).toBe(400);
    expect((await bare.json()).error.code).toBe('client_header_missing');
  });

  test('API answers cannot be framed or run as a page', async ({ request }) => {
    const response = await request.get('/api/v1/health');
    expect(response.headers()['content-security-policy']).toBe("default-src 'none'; frame-ancestors 'none'");
    expect(response.headers()['cache-control']).toContain('no-store');
  });

  test('repeated wrong passwords lock the account for a while', async ({ app }) => {
    const person = newPerson();
    await app.register(person);
    await app.signOut();
    // Five failures are free; the sixth locks the address for 30 seconds.
    for (let i = 0; i < 6; i++) {
      await app.signIn({ email: person.email, password: 'not the password' });
      await expect(app.text('The email address or password is not correct.')).toBeVisible();
    }
    // While locked, even the right password is refused.
    await app.signIn(person);
    await expect(app.text(/Too many unsuccessful attempts. Try again in/)).toBeVisible();
    await expect(app.heading('Sign in')).toBeVisible();
  });
});
