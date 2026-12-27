import MarkdownIt from 'markdown-it';
import { expect, test, vi } from 'vitest';
import { noteHTML, notePreview } from '../../src/lib/notes.ts';

test('unfinished notes remain readable at each keystroke', () => {
  for (const sample of [
    '**Last *boat*** [Map](https://example.org/a_(b))',
    '![🚲 Ferry](https://example.org/boat.png)',
    '> 1. Pier\n>    - *Ticket*\n>    - Café & 水',
    '| Pier | Time |\n| --- | --- |\n| A | 17:45 |',
    '```text\n<gate> A & B\n```',
    '[Gate](https://[) ![Pier](%) [link][missing]',
    'e\u0301 · 👩🏽‍🚴 · مرحبا · 東京 · **\u0301**'
  ]) {
    let partial = 'Start\n\n';
    for (const character of sample) {
      partial += character;
      expect(notePreview(partial).text).toContain('Start');
      const html = noteHTML(partial);
      expect(html).toContain('Start');
      expect(html).not.toMatch(/<img\b|<gate>/);
    }
  }
});

test('a parser failure leaves the note readable without interpreting HTML', () => {
  const parse = vi
    .spyOn(MarkdownIt.prototype, 'parse')
    .mockImplementation(() => {
      throw new Error('Cannot parse note');
    });
  try {
    const source = 'Gate <img src=x> & **ticket**';
    expect(notePreview(source)).toEqual({ text: source, interactive: false });
    expect(noteHTML(source)).toContain(
      'Gate &lt;img src=x&gt; &amp; **ticket**'
    );
  } finally {
    parse.mockRestore();
  }
  expect(noteHTML('**Next**')).toContain('<strong>Next</strong>');
});

test('reference definitions and deeply nested quotes do not disappear', () => {
  for (const source of [
    '[Pier]: https://example.org/',
    '> '.repeat(125) + 'Ferry'
  ]) {
    expect(notePreview(source).text).toBe(source);
    expect(noteHTML(source)).toContain(
      source.includes('Ferry') ? 'Ferry' : 'Pier'
    );
  }
});

test('oversized notes keep all text and escape HTML without creating controls', () => {
  const limit = '**Gate**🚲' + 'a'.repeat(32758);
  expect(noteHTML(limit)).toContain('<strong>Gate</strong>');
  expect(notePreview(limit).text.startsWith('Gate')).toBe(true);
  expect(notePreview(limit + '!').text === limit + '!').toBe(true);
  const source = limit + '\n<img src=x> & [Map](https://example.org/)';
  expect(notePreview(source)).toEqual({ text: source, interactive: false });
  const html = noteHTML(source);
  expect(html).toContain('**Gate**');
  expect(html).toContain('&lt;img src=x&gt; &amp; [Map](https://example.org/)');
  expect(html).not.toMatch(/<img|<strong|<a /);
});

test('empty image and link destinations leave their labels readable', () => {
  const source = '![Gate]() and [Shop]()';
  const html = noteHTML(source);
  expect(html).toContain('Gate');
  expect(html).toContain('Shop');
  expect(html).not.toMatch(/<a |<img|<button/);
  expect(notePreview(source)).toEqual({
    text: 'Gate and Shop',
    interactive: false
  });
});

test('notes keep ordinary line breaks and link pasted web addresses', () => {
  const note = 'Last ferry 19:45\nhttps://ferry.example/boats?a=1&b=2';
  const html = noteHTML(note);
  expect(html).toContain('19:45<br>');
  expect(html).toContain('href="https://ferry.example/boats?a=1&amp;b=2"');
  expect(notePreview(note)).toEqual({ text: note, interactive: true });
});

test('notes keep HTML, local paths and non-web image sources inert', () => {
  const html = noteHTML(
    '<script>alert(1)</script>\n\n[Local](file:///ride.gpx) [Next](../) [Run](javascript:alert(1)) ![Map](data:image/png;base64,abc)'
  );
  expect(html).toContain('&lt;script&gt;');
  expect(html).not.toMatch(/<script|<a |<img|<button/);
});

test('a linked picture uses its label without nesting an image control', () => {
  const html = noteHTML(
    '[![The **gate**](https://img.example/a.png)](https://trail.example/)'
  );
  expect(html).toContain('href="https://trail.example/"');
  expect(html).toContain('>The gate</a>');
  expect(html).not.toMatch(/<button|<img/);
});

test('image labels stay text even when they contain quotes and HTML', () => {
  const html = noteHTML(
    '![A "boat" <img src=x>](https://port.example/map.png)'
  );
  expect(html).toContain('data-alt="A &quot;boat&quot; &lt;img src=x&gt;"');
  expect(html).not.toContain('<img');
});
