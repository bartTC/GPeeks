import { execFileSync } from "node:child_process";
import { posix } from "node:path";
import { getCollection, render } from "astro:content";
import readme from "../../README.md?raw";

// Join wrapped list items once so the index and each article use the same summary.
const section = readme.split(/^## Documentation$/m)[1]?.split(/^## /m)[0];
if (!section) throw new Error('README.md has no section "## Documentation"');
const lines: string[] = [];
for (const raw of section.split("\n")) {
  if (/^\s+\S/.test(raw) && lines.at(-1)?.startsWith("- "))
    lines[lines.length - 1] += " " + raw.trim();
  else lines.push(raw.trim());
}
const summaries = new Map<string, string>();
for (const line of lines) {
  const match = line.match(/^- \[[^\]]+\]\(([^)]+)\):\s+(.+)$/);
  if (match) summaries.set(match[1], match[2][0].toUpperCase() + match[2].slice(1));
}

// Resolve links against the live collection, including when Astro reuses cached
// Markdown. A path is relative to the source file, not to the website's /docs/.
// Replace only the path in a Markdown-generated anchor, leaving queries and
// fragments intact. GitHub and local editors still use the original file links.
function resolveLinks(html: string, source: string, targets: Map<string, string>) {
  const directory = posix.dirname(source);
  return html.replace(
    /<a href="(?!\/)([^"?#:]+)(?=["?#])/g,
    (match, file: string) => {
      const href = targets.get(posix.join(directory, file));
      return href ? `<a href="${href}` : match;
    },
  );
}

// When a file of the repository was last changed, from its history. A shallow clone, as a
// build server may make, knows only its last commit and would give every document that date,
// so there, and without git, the date is left out.
const git = (...args: string[]) =>
  execFileSync("git", args, { cwd: "..", encoding: "utf8" }).trim();
let history: boolean | undefined;
function lastChanged(source: string | undefined): string | undefined {
  try {
    history ??= git("rev-parse", "--is-shallow-repository") === "false";
    if (!history || !source) return undefined;
    return git("log", "-1", "--format=%cI", "--", source) || undefined;
  } catch {
    history = false;
    return undefined;
  }
}

// The first heading becomes the title. Keep the source path relative to the README
// so its links can be matched to the collection even when a file lives at the root.
export async function allDocs() {
  const entries = await getCollection("docs");
  // The skill folder has its own instructions and download on the MCP page.
  const targets = new Map([["../Contrib/Skills", "../../mcp/#skill"]]);
  for (const { filePath, id } of entries) {
    if (filePath) targets.set(filePath, `../${id}/`);
  }
  const docs = await Promise.all(
    entries.map(async (entry) => {
      const { filePath, rendered } = entry;
      const page = rendered && filePath
        ? { ...rendered, html: resolveLinks(rendered.html, filePath, targets) }
        : rendered;
      const { Content, headings, remarkPluginFrontmatter } =
        await render({ ...entry, rendered: page });
      const title: string = remarkPluginFrontmatter.title ?? entry.id;
      // The headings of the text for its contents: `##` and `###`, with the ids Astro gave them.
      const contents = headings.filter(
        (heading) => heading.depth === 2 || heading.depth === 3,
      );
      const source = filePath?.replace(/^\.\.\//, "");
      const description: string = summaries.get(source ?? "") ?? remarkPluginFrontmatter.description;
      const modified = lastChanged(source);
      return { id: entry.id, source, title, description, modified, Content, contents };
    }),
  );
  return docs.sort((a, b) => a.title.localeCompare(b.title));
}

export interface DocLink {
  title: string;
  href: string;
  // What the README says about it after its link, if anything.
  about?: string;
  // A file of the repository that is no page of this site.
  external: boolean;
}

export interface DocGroup {
  title: string;
  links: DocLink[];
}

// The documents in the groups and the order of the README: its section "Documentation" is the
// one list of them, and the site reads it instead of keeping a second one. A line that is no
// item of a list is the title of a group; an item names one document or two, with a link to
// each, and may go on over indented lines, as mdformat wraps it. A document the README does not
// list stops the build, so that none is forgotten there.
export async function docGroups(
  base: string,
  sourceURL: string,
): Promise<DocGroup[]> {
  const docs = await allDocs();
  const groups: DocGroup[] = [];
  const listed = new Set<string>();
  for (const line of lines) {
    if (!line) continue;
    if (!line.startsWith("- ")) {
      groups.push({ title: line.replace(/:$/, ""), links: [] });
      continue;
    }
    const group = groups.at(-1);
    if (!group)
      throw new Error(
        `README.md lists a document before the first group: ${line}`,
      );
    const links = [...line.matchAll(/\[([^\]]+)\]\(([^)]+)\)/g)];
    for (const [, text, target] of links) {
      const about = summaries.get(target);
      const doc = docs.find((doc) => doc.source === target);
      if (!doc) {
        if (target.startsWith("Documentation/") || target === "CONTRIBUTING.md")
          throw new Error(`README.md links to ${target}, which is not there`);
        group.links.push({
          title: text,
          href: `${sourceURL}/blob/main/${target}`,
          about,
          external: true,
        });
        continue;
      }
      listed.add(doc.id);
      group.links.push({
        title: doc.title,
        href: `${base}/docs/${doc.id}/`,
        about,
        external: false,
      });
    }
  }

  const missing = docs
    .filter((doc) => !listed.has(doc.id))
    .map((doc) => doc.source ?? doc.id);
  if (missing.length)
    throw new Error(
      `Not listed under "## Documentation" in README.md: ${missing.join(", ")}`,
    );
  return groups;
}
