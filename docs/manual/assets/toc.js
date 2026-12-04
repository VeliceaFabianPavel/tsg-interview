/*
 * The table of contents of the manual: the order of the topics (which is
 * also the order of "Previous" and "Next"), their groups, and a one-line
 * summary of each, used by search when the pages cannot be fetched.
 *
 * To add a topic: write its page from an existing one, then add it here.
 */
window.MANUAL_TOC = [
  {
    group: 'Getting started',
    topics: [
      { path: 'index.html', title: 'About Dispatch', summary: 'What Dispatch does, and how this manual is organised.' },
      { path: 'getting-started/create-account.html', title: 'Creating an account', summary: 'Register with your name, email address and a password.' },
      { path: 'getting-started/sign-in.html', title: 'Signing in', summary: 'Sign in with your password or with a passkey.' },
    ],
  },
  {
    group: 'Reading Hacker News',
    topics: [
      { path: 'reading/front-page.html', title: 'Reading the front page', summary: 'The stories of the front page, how to open, filter and sort them.' },
      { path: 'reading/discussion.html', title: 'Reading a discussion', summary: 'The details of a story and its comments; folding long threads.' },
      { path: 'reading/discussion-pulse.html', title: 'Understanding the discussion pulse', summary: 'Figures and a chart that show how lively a discussion is.' },
    ],
  },
  {
    group: 'Favourites and calendar',
    topics: [
      { path: 'favourites/keeping-favourites.html', title: 'Keeping favourites', summary: 'Save stories for later, see them in one list, remove them.' },
      { path: 'favourites/reading-slots.html', title: 'How reading slots work', summary: 'When each favourite is placed in the calendar, and why.' },
      { path: 'favourites/adding-to-calendar.html', title: 'Adding favourites to your calendar', summary: 'Export favourites to the phone calendar or as a calendar file.' },
    ],
  },
  {
    group: 'Your account',
    topics: [
      { path: 'account/passkeys.html', title: 'Using passkeys', summary: 'Add a passkey, sign in with it, remove it.' },
      { path: 'account/signing-out.html', title: 'Signing out and sessions', summary: 'Sign out on this device or on all of them; when a session ends.' },
      { path: 'account/appearance.html', title: 'Choosing light or dark', summary: 'Follow the device, or always use the light or dark appearance.' },
    ],
  },
  {
    group: 'Help',
    topics: [
      { path: 'help/troubleshooting.html', title: 'Troubleshooting', summary: 'What to do when something does not work as expected.' },
      { path: 'help/privacy-and-security.html', title: 'Privacy and security', summary: 'What is stored where, and how your account is protected.' },
      { path: 'help/glossary.html', title: 'Glossary', summary: 'The words this manual uses.' },
    ],
  },
  {
    group: 'For administrators',
    topics: [
      { path: 'admin/running-the-server.html', title: 'Running the account server', summary: 'Install, configure and run the server that holds accounts.' },
      { path: 'admin/building-the-apps.html', title: 'Building the apps', summary: 'Build the web, Android and iOS apps and connect them to a server.' },
    ],
  },
];
