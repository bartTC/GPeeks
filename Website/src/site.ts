// What every page of the site needs to know and no page should write out itself.

// The source of GPeeks, and where its problems are reported.
export const sourceURL = 'https://github.com/bartTC/GPeeks';
export const issuesURL = `${sourceURL}/issues`;

// Where GPeeks is downloaded: the newest release on GitHub.
export const downloadURL = `${sourceURL}/releases/latest`;

// The pages of the site, as the header and the footer list them; a path is without the base.
export const pages = [
  { title: 'Features', path: '/features/' },
  { title: 'Concepts', path: '/concepts/' },
  { title: 'Skill', path: '/skill/' },
  { title: 'Documentation', path: '/docs/' },
];

// The oldest macOS GPeeks runs on, as a page says it.
export const requirement = 'macOS 14 or later';
