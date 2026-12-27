<!--
@component
Full route and waypoint notes. A GPX can come from anyone, so even a hidden
sheet must not request an image until the rider chooses its host.
-->
<script lang="ts">
  import { noteHTML } from '../lib/notes.ts';

  let { text }: { text: string } = $props();

  function images(root: HTMLElement) {
    function load(event: MouseEvent) {
      const button =
        event.target instanceof Element
          ? event.target.closest<HTMLButtonElement>('button[data-image]')
          : null;
      if (!button) return;
      button.disabled = true;
      const image = new Image();
      image.alt = button.dataset.alt || 'Image';
      image.referrerPolicy = 'no-referrer';
      image.onload = () => button.replaceWith(image);
      image.onerror = () => {
        button.disabled = false;
        button.textContent = 'Retry image from ' + new URL(image.src).host;
      };
      image.src = button.dataset.image!;
    }
    root.addEventListener('click', load);
    return () => root.removeEventListener('click', load);
  }
</script>

<div class="note-body" {@attach images}>{@html noteHTML(text)}</div>

<style>
  .note-body {
    overflow-wrap: anywhere;
  }
  .note-body
    :global(:where(p, h1, h2, h3, h4, h5, h6, ul, ol, blockquote, pre, table)) {
    margin: 0;
    color: inherit;
  }
  .note-body :global(:is(h1, h2, h3, h4, h5, h6)) {
    font: inherit;
    font-weight: 700;
    letter-spacing: inherit;
  }
  .note-body > :global(* + *) {
    margin-top: 0.55em;
  }
  .note-body :global(:is(ul, ol)) {
    padding-left: 1.4em;
  }
  .note-body :global(blockquote) {
    padding-left: 0.7em;
    border-left: 3px solid var(--line);
  }
  .note-body :global(pre) {
    white-space: pre-wrap;
    padding: 0.5em;
    background: var(--wash);
  }
  .note-body :global(table) {
    display: block;
    overflow-x: auto;
    border-collapse: collapse;
  }
  .note-body :global(:is(td, th)) {
    padding: 0.25em;
    border: 1px solid var(--line);
  }
  .note-body :global(:is(a, button)) {
    display: inline-block;
    max-width: 100%;
    min-height: 44px;
    color: var(--blue);
  }
  .note-body :global(a) {
    padding-block: max(0px, 22px - 0.5lh);
    text-underline-offset: 0.15em;
  }
  .note-body :global(a:focus-visible) {
    outline: 3px solid var(--blue);
    outline-offset: 2px;
  }
  .note-body :global(button) {
    text-align: left;
    background: var(--wash);
    border-radius: 12px;
    padding: 8px 12px;
  }
  .note-body :global(small) {
    display: block;
    color: var(--muted);
  }
  .note-body :global(img) {
    display: block;
    max-width: 100%;
    height: auto;
  }
</style>
