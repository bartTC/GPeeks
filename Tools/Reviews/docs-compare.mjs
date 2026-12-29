/**
 * An article as it was committed beside the working copy, section by section.
 *
 *   just repo compare docs Documentation/garmin-edge.md
 *   just repo compare docs Documentation/garmin-edge.md --report r.json --review review.md
 *   just repo compare docs Documentation/garmin-edge.md --out ~/docs-review
 *
 * Writes <name>.html to the folder given with --out and prints its path. Without
 * --out the page goes to gpeeks-docs-review in the temporary folder of the
 * system, which the system empties by itself. The page is for reading a rewrite
 * against what it replaces: each section of the committed article stands left of
 * the same section now.
 *
 * --report  the JSON a rewrite leaves behind (Tools/Reviews/docs-rewrite.md):
 *           a note for each section, open facts, and what was derived, skipped
 *           or checked. Shown above the sections.
 * --review  the review report the rewrite answered, in Markdown. Folded in.
 */
import { spawnSync } from 'node:child_process';
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');

function fail(message) {
  console.error(message);
  process.exit(1);
}

const args = process.argv.slice(2);
const options = { out: path.join(os.tmpdir(), 'gpeeks-docs-review') };
let article;
for (let i = 0; i < args.length; i++) {
  const arg = args[i];
  if (arg === '--report' || arg === '--review' || arg === '--out') {
    if (i + 1 >= args.length) fail(arg + ' needs a path');
    options[arg.slice(2)] = args[++i].replace(/^~(?=\/|$)/, os.homedir());
  } else if (arg.startsWith('--')) fail('Unknown option ' + arg);
  else if (article) fail('One article at a time: ' + article + ' and ' + arg);
  else article = arg;
}
if (!article) fail('Usage: just repo compare docs <article> [--report file.json] [--review file.md] [--out folder]');

const file = path.relative(root, path.resolve(article));
if (file.startsWith('..')) fail(article + ' is outside the repository');
if (!existsSync(path.join(root, file))) fail('No such file: ' + file);

// Astro's Markdown packages are the only ones installed here; the page needs no more
// than tables and inline HTML, which markdown-it has by itself.
const MarkdownIt = createRequire(path.join(root, 'Website', 'package.json'))('markdown-it');
const markdown = new MarkdownIt({ html: true });

const committed = spawnSync('git', ['show', 'HEAD:' + file], { cwd: root, encoding: 'utf8' });
const before = committed.status === 0 ? committed.stdout : '';
const after = readFileSync(path.join(root, file), 'utf8');
const report = options.report ? JSON.parse(readFileSync(options.report, 'utf8')) : {};
const review = options.review ? readFileSync(options.review, 'utf8') : '';

/** The text cut at its level-two to level-four headings; the first part has no title. */
function sections(text) {
  const parts = [{ title: '', lines: [] }];
  let fenced = false;
  for (const line of text.split('\n')) {
    if (/^\s*(```|~~~)/.test(line)) fenced = !fenced;
    const heading = fenced ? null : /^#{2,4} (.*)$/.exec(line);
    if (heading) parts.push({ title: heading[1], lines: [line] });
    else parts.at(-1).lines.push(line);
  }
  return parts;
}

const words = (text) => (text.replace(/[|-]{2,}/g, ' ').match(/\S+/g) ?? []).length;
const escape = (text) => String(text).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
const inline = (text) => markdown.renderInline(String(text));

// The order of the article as it is now. A section that is gone stands where it was:
// after the section that preceded it in the committed article.
const old = sections(before);
const now = sections(after);
const pairs = [];
const used = new Set();
let next = 0;
for (const section of now) {
  const index = old.findIndex((other, i) => !used.has(i) && other.title === section.title);
  if (index < 0) {
    pairs.push([null, section]);
    continue;
  }
  for (let i = next; i < index; i++) {
    if (!used.has(i) && !now.some((other) => other.title === old[i].title)) {
      pairs.push([old[i], null]);
      used.add(i);
    }
  }
  used.add(index);
  next = Math.max(next, index + 1);
  pairs.push([old[index], section]);
}
old.forEach((section, i) => {
  if (!used.has(i)) pairs.push([section, null]);
});

const notes = report.notes ?? {};
const column = (section, side, missing) =>
  '<div class="col ' + side + '"><div class="meta">' + (side === 'old' ? 'Before' : 'After') +
  (section ? ' · ' + words(section.lines.join('\n')) + ' words' : '') + '</div>' +
  (section ? markdown.render(section.lines.join('\n')) : '<p class="none">' + missing + '</p>') + '</div>';
const rows = pairs
  .map(([was, is]) => {
    const title = (is ?? was).title;
    const note = notes[title];
    return '<section>' +
      (note ? '<p class="why"><span class="tag">' + (title ? escape(title) : 'Introduction') + '</span> ' + inline(note) + '</p>' : '') +
      '<div class="pair">' + column(was, 'old', 'No such section before.') + column(is, 'new', 'This section is gone.') + '</div></section>';
  })
  .join('\n');

const items = (list) => '<ul>' + list.map((item) => '<li>' + inline(item) + '</li>').join('') + '</ul>';
const box = (title, list) => (list?.length ? '<div class="box open"><h2>' + title + '</h2>' + items(list) + '</div>' : '');
const fold = (title, list) => (list?.length ? '<details><summary>' + title + ' (' + list.length + ')</summary>' + items(list) + '</details>' : '');

const name = path.basename(file, path.extname(file));
const title = /^# (.*)$/m.exec(after)?.[1] ?? name;
const today = new Date().toLocaleDateString('en-GB', { day: 'numeric', month: 'long', year: 'numeric' });
const style = String.raw`
:root { color-scheme: light dark; --bg:#f6f5f2; --card:#fff; --ink:#1c1b19; --dim:#6b6861; --line:#dedbd3; --old:#b4532a; --new:#2f6f4f; --why:#efece4; --code:#f0eee8; }
@media (prefers-color-scheme: dark) { :root { --bg:#191817; --card:#222120; --ink:#ecebe7; --dim:#a19d94; --line:#3a3835; --old:#e08a63; --new:#7fc49d; --why:#2a2927; --code:#2e2d2a; } }
* { box-sizing: border-box; }
body { margin:0; background:var(--bg); color:var(--ink); font:15px/1.55 -apple-system, BlinkMacSystemFont, "Helvetica Neue", sans-serif; }
header, .top, main { max-width:1500px; margin:0 auto; padding-left:24px; padding-right:24px; }
header { padding-top:28px; padding-bottom:8px; }
header h1 { font-size:24px; margin:0 0 6px; }
header p { margin:4px 0; color:var(--dim); max-width:80ch; }
.top { margin-top:12px; margin-bottom:8px; }
.box, details { background:var(--card); border:1px solid var(--line); border-radius:8px; padding:12px 18px; margin:10px 0; }
.box.open { border-left:4px solid var(--old); }
.box h2 { font-size:15px; margin:0 0 6px; }
.box ul, details ul { margin:6px 0 0; padding-left:20px; }
li { margin:3px 0; max-width:100ch; }
summary { cursor:pointer; font-weight:600; font-size:14px; }
.report { font-size:14px; max-width:100ch; }
.report h1 { font-size:18px; } .report h2 { font-size:16px; } .report h3 { font-size:14.5px; margin:16px 0 4px; }
.heads { position:sticky; top:0; z-index:2; background:var(--bg); border-bottom:1px solid var(--line); }
.heads div { max-width:1500px; margin:0 auto; padding:8px 24px; display:grid; grid-template-columns:1fr 1fr; gap:20px; font-weight:600; font-size:13px; letter-spacing:.02em; }
.heads .o { color:var(--old); } .heads .n { color:var(--new); }
main { padding-top:8px; padding-bottom:60px; }
section { margin:18px 0 26px; }
.why { margin:0 0 8px; padding:9px 14px; background:var(--why); border-radius:8px; font-size:13.5px; }
.tag { font-weight:600; margin-right:4px; }
.pair { display:grid; grid-template-columns:1fr 1fr; gap:20px; align-items:start; }
.col { background:var(--card); border:1px solid var(--line); border-radius:8px; padding:6px 20px 12px; min-width:0; overflow-x:auto; }
.col.old { border-top:3px solid var(--old); } .col.new { border-top:3px solid var(--new); }
.meta { font-size:11.5px; color:var(--dim); text-transform:uppercase; letter-spacing:.05em; padding:6px 0 0; }
.col h1 { font-size:22px; margin:8px 0; } .col h2 { font-size:18px; margin:10px 0 6px; } .col h3 { font-size:15.5px; margin:10px 0 6px; } .col h4 { font-size:14.5px; margin:10px 0 6px; }
.col p { margin:8px 0; max-width:68ch; }
.none { color:var(--dim); font-style:italic; }
code { font:12.5px ui-monospace, SFMono-Regular, Menlo, monospace; background:var(--code); padding:1px 4px; border-radius:4px; }
pre { background:var(--code); padding:10px 12px; border-radius:6px; overflow-x:auto; } pre code { padding:0; background:none; }
table { border-collapse:collapse; margin:10px 0; font-size:13.5px; }
th, td { border:1px solid var(--line); padding:4px 9px; text-align:left; vertical-align:top; }
th { background:var(--why); font-weight:600; }
a { color:inherit; text-decoration-color:var(--dim); text-underline-offset:2px; }
@media (max-width: 900px) { .pair, .heads div { grid-template-columns:1fr; } .heads { position:static; } }
`;

const page =
  '<!doctype html>\n<html lang="en"><head><meta charset="utf-8">\n' +
  '<meta name="viewport" content="width=device-width, initial-scale=1">\n' +
  '<title>' + escape(title) + ': before and after</title>\n<style>' + style + '</style></head><body>\n' +
  '<header><h1>' + escape(title) + ': before and after</h1>\n' +
  '<p>' + today + ' · <code>' + escape(file) + '</code> · left the last commit (' + words(before) +
  ' words), right the working copy (' + words(after) + ' words).</p>\n' +
  (report.lead ? '<p>' + inline(report.lead) + '</p>\n' : '') + '</header>\n<div class="top">\n' +
  box('Open facts', report.open) +
  box('Repaired after the rewrite', report.checked) +
  fold('Derived, not tested', report.derived) +
  fold('Findings not acted on', report.skipped) +
  fold('Evidence for statements the review doubted', report.evidence) +
  (review ? '<details><summary>Review report</summary><div class="report">' + markdown.render(review) + '</div></details>' : '') +
  '\n</div>\n<div class="heads"><div><span class="o">Before</span><span class="n">After</span></div></div>\n<main>\n' +
  rows + '\n</main></body></html>\n';

mkdirSync(options.out, { recursive: true });
const target = path.join(options.out, name + '.html');
writeFileSync(target, page);
console.log(target);
