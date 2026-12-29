/**
 * Writes a text as the summary of an article, into the frontmatter of its file.
 *
 *   just _repo_summary-write Documentation/surface.md surface.txt
 *   just _repo_summary-write Documentation/surface.md surface.txt --replace
 *
 * The text file holds plain text: one or two paragraphs with an empty line
 * between them. Every other field of the frontmatter and the text of the
 * article stay byte for byte. An article that has a summary keeps it unless
 * --replace is given.
 *
 * In the article the summary is a folded YAML text, in which an empty line
 * starts the second paragraph. Its value has one line for each paragraph.
 */
import { existsSync, readFileSync, writeFileSync } from 'node:fs';
import path from 'node:path';

const maxParagraphs = 2;
const maxWords = 80;
// The width Oxfmt wraps Markdown to (.oxfmtrc.json), so that formatting leaves
// a summary as it was written.
const width = 80;

const markup = [
  [/`/, 'code in backticks'],
  [/\]\(|\]\[/, 'a Markdown link'],
  [/https?:\/\//, 'a web address'],
  [/<\/?[A-Za-z!][^>]*>/, 'a tag in angle brackets'],
  [/\*\*|__/, 'bold markup'],
  [/(^|\s)[*_][^\s*_]/, 'emphasis markup'],
  [/^(#{1,6} |[-*+] |\d+[.)] |> |\|)/, 'a heading, list, quotation or table'],
  [/^((This|The) (article|document|page|guide)\b|In this\b)/i, 'an opening that names the article instead of its subject']
];

function fail(message) {
  console.error(message);
  process.exit(1);
}

function read(file) {
  if (!existsSync(file)) fail('No such file: ' + file);
  return readFileSync(file, 'utf8');
}

/** What keeps the paragraphs from being a summary; empty when nothing does. */
function faults(paragraphs) {
  if (!paragraphs.length) return ['The text is empty.'];
  const found = [];
  if (paragraphs.length > maxParagraphs)
    found.push(paragraphs.length + ' paragraphs: a summary has ' + maxParagraphs + ' at most.');
  const words = paragraphs.join(' ').split(' ').length;
  if (words > maxWords) found.push(words + ' words: a summary has ' + maxWords + ' at most.');
  paragraphs.forEach((paragraph, index) => {
    for (const [pattern, name] of markup)
      if (pattern.test(paragraph)) found.push('Paragraph ' + (index + 1) + ' has ' + name + ': a summary is plain text.');
  });
  return found;
}

function wrap(paragraph, room) {
  const lines = [];
  for (const word of paragraph.split(' ')) {
    if (lines.length && lines.at(-1).length + 1 + word.length <= room) lines[lines.length - 1] += ' ' + word;
    else lines.push(word);
  }
  return lines;
}

function fieldLines(paragraphs) {
  const lines = ['summary: >-'];
  paragraphs.forEach((paragraph, index) => {
    if (index) lines.push('');
    for (const line of wrap(paragraph, width - 2)) lines.push('  ' + line);
  });
  return lines;
}

const args = process.argv.slice(2);
const unknown = args.find((argument) => argument.startsWith('--') && argument !== '--replace');
if (unknown) fail('Unknown option ' + unknown);
const replace = args.includes('--replace');
const [file, source, ...more] = args.filter((argument) => argument !== '--replace');
if (!source || more.length) fail('Usage: just _repo_summary-write <article> <text file> [--replace]');
if (!file.endsWith('.md') || path.basename(file) === 'AGENTS.md') fail(file + ' is not an article');

const paragraphs = read(source)
  .split(/\n[ \t]*\n/)
  .map((paragraph) => paragraph.replace(/\s+/g, ' ').trim())
  .filter(Boolean);
const found = faults(paragraphs);
if (found.length) fail(source + ':\n' + found.join('\n'));

const text = read(file);
const lines = text.split('\n');
let next;
if (lines[0].trimEnd() !== '---') {
  next = ['---', ...fieldLines(paragraphs), '---', '', text].join('\n');
} else {
  const end = lines.findIndex((line, index) => index > 0 && line.trimEnd() === '---');
  if (end < 0) fail(file + ': the frontmatter has no closing line');
  // A field is its line and the indented or empty lines after it.
  const starts = (index) => index === end || /^[^ \t]/.test(lines[index]);
  const from = lines.findIndex((line, index) => index > 0 && index < end && /^summary[ \t]*:/.test(line));
  if (from < 0) {
    const first = lines.findIndex((line, index) => index > 0 && index <= end && (index === end || /^[A-Za-z_]/.test(line)));
    next = [...lines.slice(0, first), ...fieldLines(paragraphs), ...lines.slice(first)].join('\n');
  } else {
    let to = from + 1;
    while (!starts(to)) to++;
    const old = lines.slice(from, to);
    const has = old.join('\n').replace(/^summary[ \t]*:/, '').trim() !== '';
    if (has && !replace) fail(file + ' has a summary. Pass --replace to write a new one.');
    // Empty lines after the old text part it from the next field and stay.
    let keep = to;
    while (keep > from + 1 && lines[keep - 1].trim() === '') keep--;
    next = [...lines.slice(0, from), ...fieldLines(paragraphs), ...lines.slice(keep)].join('\n');
  }
}
writeFileSync(file, next);
console.log(file + ': summary written, ' + paragraphs.join(' ').split(' ').length + ' words');
