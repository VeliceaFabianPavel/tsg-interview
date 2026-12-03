import { expect, newPerson, prepare, test } from '../support/test.ts';

test.describe('Accounts', () => {
  test('register, sign out, and sign back in with the password', async ({ app }) => {
    const ana = newPerson('Ana Popescu');
    await app.register(ana);

    await app.tab('Account').click();
    await expect(app.text(ana.email)).toBeVisible();
    await expect(app.text('Ana Popescu')).toBeVisible();

    await app.signOut();
    await app.signIn(ana);
    await expect(app.heading('Front page')).toBeVisible();
  });

  test('the forms say what to fix', async ({ app }) => {
    await app.open('/');
    await app.button('Create an account').click();
    await app.type('Name', 'Ion');
    await app.type('Email', 'not-an-email');
    await app.type('Password', 'short');
    await app.button('Create account').click();
    await expect(app.text('Enter a valid email address.')).toBeVisible();
    await expect(app.text('Use at least 12 characters.')).toBeVisible();

    // A wrong password gets the same answer as an unknown address.
    const ion = newPerson('Ion Marin');
    await app.type('Email', ion.email);
    await app.type('Password', ion.password);
    await app.button('Create account').click();
    await expect(app.heading('Front page')).toBeVisible();
    await app.signOut();
    await app.signIn({ email: ion.email, password: 'not the right password' });
    await expect(app.text('The email address or password is not correct.')).toBeVisible();
    await app.signIn({ email: `nobody.${ion.email}`, password: ion.password });
    await expect(app.text('The email address or password is not correct.')).toBeVisible();
  });

  test('a reload keeps you signed in, and no token is readable by scripts', async ({ app, page }) => {
    await app.register(newPerson());
    await page.reload();
    await expect(app.heading('Front page')).toBeVisible();

    // The refresh token is an HttpOnly cookie; the access token lives in
    // memory only. Nothing a script could steal is in the page's storage.
    const exposed = await page.evaluate(() => [
      document.cookie,
      JSON.stringify({ ...localStorage }),
      JSON.stringify({ ...sessionStorage }),
    ]);
    expect(exposed[0]).toBe('');
    for (const store of exposed) expect(store).not.toContain('dsp_');

    const cookies = await page.context().cookies();
    const refresh = cookies.find((c) => c.name === 'dispatch_rt');
    expect(refresh).toMatchObject({ httpOnly: true, secure: true, sameSite: 'Strict', path: '/api/v1/auth' });
  });

  test('sign out on all devices ends the other sessions too', async ({ app, browser }) => {
    const ana = newPerson();
    await app.register(ana);

    // The same person on a second device.
    const other = await browser.newContext();
    const second = await prepare(await other.newPage());
    await second.open('/');
    await second.signIn(ana);
    await expect(second.heading('Front page')).toBeVisible();

    await app.tab('Account').click();
    await app.button('Sign out on all devices').click();
    await app.button('Sign out everywhere').click();
    await expect(app.heading('Sign in')).toBeVisible();

    await second.page.reload();
    await expect(second.heading('Sign in')).toBeVisible();
    await expect(second.text('Your session has ended. Please sign in again.')).toBeVisible();
    await other.close();
  });
});
