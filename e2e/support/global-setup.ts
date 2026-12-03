import { existsSync, mkdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

/** Fails early, with a clear message, when the web app has not been built. */
export default function globalSetup() {
  const root = fileURLToPath(new URL('..', import.meta.url));
  mkdirSync(`${root}.tmp`, { recursive: true });
  if (!existsSync(`${root}../app/build/web/index.html`)) {
    throw new Error(
      'The web app is not built. Run, from the repository root:\n' +
        '  (cd app && flutter build web --release --csp --no-web-resources-cdn)\n' +
        'or simply: make e2e',
    );
  }
}
