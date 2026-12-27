/** Markdown is a display format. The saved GPX and the ride keep the original text. */
import MarkdownIt, { type Env, type Token } from 'markdown-it';

const markdown = new MarkdownIt({ html: false, breaks: true, linkify: true });
const { escapeHtml } = markdown.utils;

// A relative link in a GPX file would resolve against the app's own origin.
markdown.validateLink = (url) =>
  /^(?:https?:\/\/|mailto:|tel:)/i.test(url) && URL.canParse(url);

markdown.renderer.rules.image = (tokens, index, options, env, renderer) => {
  const image = tokens[index];
  const alt = renderer.renderInlineAsText(image.children ?? [], options, env);
  const src = image.attrGet('src');
  if (!src) return escapeHtml(alt);
  const url = new URL(String(src));
  // An image used as a link label must not put a second control in the link.
  if (image.meta?.linked || url.protocol !== 'https:')
    return escapeHtml(alt || url.hostname || 'Image');
  const label = alt ? 'Load image: ' + alt : 'Load image';
  return `<button type="button" data-image="${escapeHtml(url.href)}" data-alt="${escapeHtml(alt)}">${escapeHtml(label)} <small>${escapeHtml(url.host)}</small></button>`;
};

/** Match NoteMarkdown.swift's limit on synchronous work. At its nesting
 * limit markdown-it can silently drop the rest of a block. Keep the whole
 * note readable even then, or when only a reference definition was typed. */
function formatNote<T>(
  source: string,
  render: (blocks: Token[], env: Env) => T
): T | null {
  if (source.length > 32_768) return null;
  try {
    const env = {};
    const blocks = markdown.parse(source, env);
    if (
      blocks.some((block) => block.level >= markdown.options.maxNesting - 1) ||
      !blocks.some((block) => block.content.trim())
    )
      return null;
    return render(blocks, env);
  } catch {
    // An unreadable note must not prevent the rest of the ride from opening.
    return null;
  }
}

/** Render with HTML disabled and leave all image URLs inert until a tap. */
function renderHTML(blocks: Token[], env: Env) {
  for (const block of blocks) {
    let linked = false;
    for (const token of block.children ?? []) {
      if (token.type === 'link_open') {
        linked = !!token.attrGet('href');
        if (!linked) {
          token.hidden = true;
          continue;
        }
        token.attrSet('target', '_blank');
        token.attrSet('rel', 'noopener noreferrer');
      } else if (token.type === 'link_close') {
        token.hidden = !linked;
        linked = false;
      } else if (token.type === 'image' && linked) token.meta = { linked };
    }
  }
  return markdown.renderer.render(blocks, markdown.options, env);
}

/** The fallback also enters the DOM as HTML, so it needs escaping too. */
export function noteHTML(source: string) {
  return (
    formatNote(source, renderHTML) ?? '<pre>' + escapeHtml(source) + '</pre>'
  );
}

function renderPreview(blocks: Token[]) {
  const lines: string[] = [];
  let interactive = false;
  for (const block of blocks) {
    if (block.children) {
      const tokens = block.children;
      interactive ||= tokens.some(
        (t) =>
          (t.type === 'link_open' && t.attrGet('href')) ||
          (t.type === 'image' && /^https:\/\//i.test(String(t.attrGet('src'))))
      );
      lines.push(
        markdown.renderer.renderInlineAsText(tokens, markdown.options, {})
      );
    } else if (block.content) lines.push(block.content);
  }
  return {
    text: lines.join('\n').trim() || (interactive ? 'Image' : ''),
    interactive
  };
}

/** Keep the timeline free of links, including when a short label fits on one line. */
export function notePreview(source: string) {
  const preview = formatNote(source, renderPreview);
  return preview?.text ? preview : { text: source, interactive: false };
}
