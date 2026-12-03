import type { CDPSession, Page } from '@playwright/test';

import { expect, newPerson, test } from '../support/test.ts';

/**
 * A virtual authenticator in Chromium (through the DevTools protocol):
 * a platform authenticator with biometrics, like Touch ID or Windows Hello,
 * that says yes automatically.
 */
async function addVirtualAuthenticator(page: Page): Promise<{ cdp: CDPSession; id: string }> {
  const cdp = await page.context().newCDPSession(page);
  await cdp.send('WebAuthn.enable');
  const { authenticatorId } = await cdp.send('WebAuthn.addVirtualAuthenticator', {
    options: {
      protocol: 'ctap2',
      transport: 'internal',
      hasResidentKey: true,
      hasUserVerification: true,
      isUserVerified: true,
      automaticPresenceSimulation: true,
    },
  });
  return { cdp, id: authenticatorId };
}

test.describe('Passkeys', () => {
  test('add a passkey, then sign in with it and no password', async ({ app, page }) => {
    const { cdp, id } = await addVirtualAuthenticator(page);
    const ana = newPerson();
    await app.register(ana);

    await app.tab('Account').click();
    await expect(app.text('You have no passkey yet.')).toBeVisible();
    await app.button('Add a passkey').click();
    await app.type('Passkey name', 'Work laptop');
    await app.button('Continue').click();
    await expect(app.text('Passkey added. You can now sign in with it.')).toBeVisible();
    await expect(app.text('Work laptop')).toBeVisible();

    // The authenticator now holds a discoverable credential for localhost.
    const { credentials } = await cdp.send('WebAuthn.getCredentials', { authenticatorId: id });
    expect(credentials).toHaveLength(1);
    expect(credentials[0]).toMatchObject({ isResidentCredential: true, rpId: 'localhost' });

    await app.signOut();
    await app.button('Sign in with a passkey').click();
    await expect(app.heading('Front page')).toBeVisible();

    await app.tab('Account').click();
    await expect(app.text(ana.email)).toBeVisible();
    await expect(app.text(/last used/)).toBeVisible();
  });

  test('a removed passkey no longer signs in', async ({ app, page }) => {
    await addVirtualAuthenticator(page);
    await app.register(newPerson());
    await app.tab('Account').click();
    await app.button('Add a passkey').click();
    await app.type('Passkey name', 'Old phone');
    await app.button('Continue').click();
    await expect(app.text('Old phone')).toBeVisible();

    await app.button('Remove passkey Old phone').click();
    await app.button('Remove').click();
    await expect(app.text('Passkey removed')).toBeVisible();
    await expect(app.text('You have no passkey yet.')).toBeVisible();

    await app.signOut();
    await app.button('Sign in with a passkey').click();
    await expect(app.text('This passkey could not be verified.')).toBeVisible();
    await expect(app.heading('Sign in')).toBeVisible();
  });
});
