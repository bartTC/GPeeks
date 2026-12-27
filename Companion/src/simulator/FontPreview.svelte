<!--
@component
Adjust individual labels in a live simulator. A separate document keeps
the controls usable even when a native dialog covers the ride.
-->
<script lang="ts">
  import { tick } from 'svelte';
  import { fontGroups } from './fontLabels.ts';

  const groups = $state(fontGroups);
  const sizes = groups.flatMap((group) => group.labels);
  let search = $state('');
  function searchable(text: string) {
    return text.toLowerCase().replaceAll('-', '').replaceAll('…', '...');
  }
  const query = $derived(searchable(search).trim());
  const results = $derived.by(() => {
    if (!query) return groups;
    const words = query.split(/\s+/);
    return groups
      .map(({ title, labels }) => ({
        title,
        labels: labels.filter(({ name, examples }) => {
          const text = searchable([title, name, examples].join(' '));
          return words.every((word) => text.includes(word));
        })
      }))
      .filter((group) => group.labels.length);
  });
  let panel: HTMLElement;
  let frame: HTMLIFrameElement;
  let output = $state<HTMLTextAreaElement>();
  let preview = $state<HTMLStyleElement>();
  let original = $state(false);
  let copy = $state<'ready' | 'copied' | 'manual'>('ready');
  const css = $derived(
    sizes
      .filter((size) => size.value !== size.initial)
      .map(
        ({ selector, property, value }) =>
          `${selector} { ${property}: ${value / 16}rem; }`
      )
      .join('\n')
  );

  function attachPreview() {
    const doc = frame.contentDocument;
    if (doc) preview = doc.head.appendChild(doc.createElement('style'));
  }

  $effect(() => {
    if (!preview) return;
    preview.textContent = original ? '' : css;
    // The dashboard fits its numbers again only when a cell changes size.
    // After a smaller size was chosen, --text-2xl no longer affects the cells,
    // so put them back on it.
    frame.contentDocument
      ?.querySelector<HTMLElement>('.ride-stats')
      ?.style.setProperty('--stat-size', 'var(--text-2xl)');
  });

  function edit() {
    original = false;
    copy = 'ready';
  }

  function reset() {
    for (const size of sizes) size.value = size.initial;
    edit();
  }

  async function copyCSS() {
    try {
      await navigator.clipboard.writeText(css);
      copy = 'copied';
    } catch {
      // The LAN preview can run over HTTP without clipboard access.
      copy = 'manual';
      await tick();
      output?.scrollIntoView({ block: 'end' });
      output?.focus();
      output?.select();
    }
  }
</script>

<svelte:head>
  <title>Font sizes · GPeeks Companion</title>
</svelte:head>

<main>
  <iframe
    title="Companion simulator"
    src="./"
    bind:this={frame}
    onload={attachPreview}
  ></iframe>
  <section aria-labelledby="fonts-title" bind:this={panel}>
    <header>
      <h1 id="fonts-title">Font sizes</h1>
      <button type="button" disabled={!css} onclick={reset}>Reset all</button>
      <input
        type="search"
        placeholder="Find a label or screen"
        aria-label="Find a label or screen"
        bind:value={search}
        oninput={() => (panel.scrollTop = 0)}
      />
    </header>
    {#each results as group, index (group.title)}
      <details open={!!query || index < 2}>
        <summary>{group.title}</summary>
        {#each group.labels as size (size.name)}
          <label>
            {size.name}
            <b class={{ edited: size.value !== size.initial }}
              >{size.value} px</b
            >
            <input
              type="range"
              min="8"
              max="52"
              step="1"
              aria-label={size.name}
              aria-valuetext={size.value + ' pixels'}
              bind:value={size.value}
              oninput={edit}
            />
          </label>
        {/each}
      </details>
    {:else}
      <p role="status">No matching labels</p>
    {/each}
    <footer>
      <button
        type="button"
        disabled={!css}
        aria-pressed={original}
        onclick={() => (original = !original)}
        >Show defaults</button
      >
      <button
        type="button"
        disabled={!css}
        onclick={copyCSS}
        aria-live="polite"
      >
        {copy === 'copied' ? 'Copied' : 'Copy CSS'}
      </button>
    </footer>
    {#if copy === 'manual'}
      <textarea
        aria-label="CSS to copy"
        bind:this={output}
        readonly
        rows="7"
        value={css}
        onclick={() => requestAnimationFrame(() => output?.select())}
      ></textarea>
    {/if}
  </section>
</main>

<style>
  main {
    --accent: light-dark(#6741c8, #bba8ff);
    height: 100dvh;
    display: grid;
    grid-template-columns: minmax(0, 390px) minmax(340px, 400px);
    place-content: center;
    align-items: center;
    background: var(--wash);
    gap: clamp(20px, 5vw, 72px);
    padding: 24px;
  }
  iframe,
  section {
    border: 1px solid var(--line);
    border-radius: 26px;
    background: var(--paper);
    box-shadow: 0 12px 36px #1613350c;
    width: 100%;
    height: min(844px, 100dvh - 48px);
  }
  iframe {
    border: none;
    box-shadow:
      0 0 0 5px #292933,
      0 18px 48px #16133526;
  }
  section {
    overflow: auto;
    display: flex;
    flex-direction: column;
    scroll-padding-block: 130px 82px;
    padding-inline: 24px;
    font-variant-numeric: tabular-nums;
    font-size: var(--text-sm);
  }
  header,
  footer {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: 12px;
    position: sticky;
    background: var(--paper);
    z-index: 1;
    padding-block: 14px;
  }
  header {
    top: 0;
    flex-wrap: wrap;
    gap: 6px;
    border-bottom: 1px solid var(--line);
  }
  h1 {
    font-size: var(--text-xl);
    letter-spacing: -0.035em;
  }
  button,
  details:has(.edited) summary,
  .edited {
    color: var(--accent);
  }
  label {
    display: grid;
    grid-template-columns: 1fr auto;
    align-items: center;
    padding-top: 6px;
    font-weight: 550;
  }
  details + details {
    border-top: 1px solid var(--line);
  }
  summary {
    cursor: pointer;
    line-height: 48px;
    font-weight: 650;
    color: var(--muted);
    font-size: var(--text-xs);
    text-transform: uppercase;
    letter-spacing: 0.055em;
  }
  input[type='search'] {
    width: 100%;
    min-width: 0;
    height: 44px;
    border-radius: 12px;
    background: var(--wash);
    color: var(--ink);
    padding-inline: 12px;
    font: inherit;
    border: 0;
    appearance: none;
  }
  p {
    margin-top: 20px;
    text-align: center;
    color: var(--muted);
  }
  input[type='range'] {
    grid-column: 1 / -1;
    width: 100%;
    height: 44px;
    margin: 0;
    accent-color: var(--accent);
    cursor: pointer;
  }
  footer {
    margin-top: auto;
    bottom: 0;
    padding-block: 18px;
    border-top: 1px solid var(--line);
  }
  footer button {
    flex: 1;
    background: var(--wash);
    border-radius: 14px;
  }
  footer button:last-child,
  button[aria-pressed='true'] {
    background: var(--accent);
    color: var(--paper);
  }
  textarea {
    flex: none;
    width: 100%;
    margin-bottom: 18px;
    font-size: var(--text-sm);
  }
  @media (max-width: 760px) {
    main {
      /* Keep the simulator in portrait even on a short touch screen. */
      --width: min(100vw, 430px, 65dvh);
      grid-template-columns: var(--width);
      grid-template-rows: max(55%, var(--width)) 1fr;
      gap: 0;
      padding: 0;
    }
    iframe,
    section {
      height: 100%;
      border-radius: 0;
      box-shadow: none;
    }
    section {
      padding-inline: 14px;
      scroll-padding-block: 54px;
    }
    h1 {
      position: absolute;
      clip-path: inset(50%);
    }
    input[type='search'] {
      order: -1;
      flex: 1;
    }
    header,
    footer {
      padding-block: 4px;
    }
  }
</style>
