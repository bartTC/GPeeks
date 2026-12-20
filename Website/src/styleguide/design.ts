import { createSatteriMarkdownProcessor } from '@astrojs/markdown-satteri';
import design from '../../DESIGN.md?raw';
import { tableBox } from '../markdown.mjs';

type Entry = { name: string; summary: string; rules: string };
type Group = { title: string; entries: Entry[] };

// Render the trusted project guide with the site's Markdown engine. Only headings
// inside Components define the catalogue. Code samples are ordinary Markdown.
export async function catalogue(componentNames: string[]) {
  const section = design.split(/^## Components\s*$/m)[1]?.split(/^## /m)[0];
  if (!section) throw new Error('Missing Components section in DESIGN.md');
  const markdown = await createSatteriMarkdownProcessor({ syntaxHighlight: false, hastPlugins: [tableBox] });
  const { code } = await markdown.render(section);
  const groups: Group[] = [];
  const remaining = new Set(componentNames);
  const names = new Map(componentNames.map(name => [name.toLowerCase(), name]));
  // Markdown anchors are lower case. Keep the existing case-sensitive preview URLs.
  const html = code.replace(/href="#([^"]+)"/g, (_, slug) => `href="#${names.get(slug) ?? slug}"`);
  for (const item of html.split(/(?=<h[34] )/)) {
    const heading = item.match(/^<h([34]) [^>]*>([^<]+)<\/h[34]>/);
    if (!heading) continue;
    const [, level, name] = heading;
    if (level === '3') {
      groups.push({ title: name, entries: [] });
      continue;
    }
    const group = groups.at(-1);
    if (!group) throw new Error(`Missing group for ${name} in DESIGN.md`);
    if (!remaining.delete(name)) throw new Error(`Unknown or duplicate component in DESIGN.md: ${name}`);
    const body = item.slice(heading[0].length).trim();
    const summary = body.match(/^<p>.+?<\/p>/s)?.[0];
    const rules = body.slice(summary?.length).trim();
    if (!summary || !rules) throw new Error(`Add a summary and design rules for ${name} in DESIGN.md`);
    group.entries.push({ name, summary, rules });
  }
  if (remaining.size) throw new Error(`Missing from DESIGN.md: ${[...remaining].join(', ')}`);
  for (const group of groups) {
    if (!group.entries.length) throw new Error(`Empty group in DESIGN.md: ${group.title}`);
  }
  return groups;
}
