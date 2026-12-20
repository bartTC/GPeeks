import MarkdownIt from 'markdown-it';

interface GitHubRelease {
  tag_name: string;
  published_at: string;
  draft: boolean;
  prerelease: boolean;
  body: string | null;
  assets: { name: string; browser_download_url: string; size: number }[];
}

const markdown = new MarkdownIt({ html: false }).disable('image');
const date = new Intl.DateTimeFormat('en-GB', { dateStyle: 'long', timeZone: 'UTC' });

function parseRelease(release: GitHubRelease, repository: string) {
  const { tag_name: tag, published_at: published } = release;
  if (release.draft || release.prerelease || !published) return;
  const dmg = release.assets.find(asset => asset.name === 'GPeeks.dmg');
  if (!dmg?.browser_download_url.startsWith(`${repository}/releases/download/`)) return;

  // Tools/release.py puts GitHub-specific installation instructions before this heading.
  const notes = (release.body ?? '').replace(/^[\s\S]*?^## Changelog[ \t]*\r?$/im, '').trim();
  return {
    version: tag.replace(/^v/, ''),
    published,
    date: date.format(new Date(published)),
    href: dmg.browser_download_url,
    size: (dmg.size / 1e6).toFixed(1) + ' MB',
    notes: markdown.render(notes),
  };
}

export async function releases(repository: string) {
  const result = [];
  const path = new URL(repository).pathname;
  for (let page = 1; ; page++) {
    const response = await fetch(`https://api.github.com/repos${path}/releases?per_page=100&page=${page}`, {
      headers: { 'User-Agent': 'GPeeks-website' },
      signal: AbortSignal.timeout(10000),
    });
    if (!response.ok) throw new Error(`GitHub releases returned ${response.status}`);
    const batch: GitHubRelease[] = await response.json();
    for (const entry of batch) {
      const release = parseRelease(entry, repository);
      if (release) result.push(release);
    }
    if (batch.length < 100) break;
  }
  return result.sort((a, b) => b.published.localeCompare(a.published));
}
