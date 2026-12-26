<!--
@component
Edit the shared type scale in a live simulator. A separate document keeps
the controls usable even when a native dialog covers the ride.
-->
<script lang="ts">
  import { tick } from 'svelte';

  const examples = {
    xs: 'Time labels, leg lengths',
    sm: 'Units, ride estimates',
    base: 'Body text, buttons',
    lg: 'Arrival times, speed',
    xl: 'Active waypoint, sheet titles',
    '2xl': 'Dashboard numbers',
    '3xl': 'Ride title, distance left'
  };

  // Use the design guide's 16 px reference so the exported rem values
  // still respect a different default font size on the rider's phone.
  const styles = getComputedStyle(document.documentElement);
  let sizes = $state(
    Object.entries(examples).map(([role, example]) => {
      const name = '--text-' + role;
      const initial = parseFloat(styles.getPropertyValue(name)) * 16;
      return { name, example, initial, value: initial };
    })
  );
  let frame: HTMLIFrameElement;
  let output = $state<HTMLTextAreaElement>();
  let root = $state<HTMLElement>();
  let original = $state(false);
  let copy = $state<'ready' | 'copied' | 'manual'>('ready');
  const changed = $derived(sizes.some((size) => size.value !== size.initial));
  const warnings = $derived.by(() => {
    let largest: (typeof sizes)[number] | undefined;
    return sizes.map((size) => {
      if (largest && size.value <= largest.value)
        return `Use a size larger than ${largest.name} (${largest.value} px).`;
      largest = size;
      return undefined;
    });
  });
  const css = $derived(
    sizes.map(({ name, value }) => name + ': ' + value / 16 + 'rem;').join('\n')
  );

  $effect(() => {
    if (!root) return;
    for (const { name, initial, value } of sizes) {
      if (original || value === initial) root.style.removeProperty(name);
      else root.style.setProperty(name, value / 16 + 'rem');
    }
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
    onload={() => (root = frame.contentDocument?.documentElement)}
  ></iframe>
  <section aria-labelledby="fonts-title">
    <header>
      <h1 id="fonts-title">Font sizes</h1>
      <button type="button" disabled={!changed} onclick={reset}
        >Reset all</button
      >
    </header>
    <div>
      {#each sizes as size, index (size.name)}
        {const warning = $derived(warnings[index])}
        <label>
          <span>
            <code>{size.name}</code>
            <small>{size.example}</small>
          </span>
          <b class={{ edited: size.value !== size.initial }}>
            {#if warning}
              <span
                id="warning-{index}"
                role="img"
                aria-label={warning}
                title={warning}
                >⚠︎</span
              >
            {/if}
            {size.value} px
          </b>
          <input
            type="range"
            min="8"
            max="52"
            step="1"
            aria-label={size.name}
            aria-describedby={warning ? 'warning-' + index : undefined}
            aria-valuetext={size.value + ' pixels'}
            bind:value={size.value}
            oninput={edit}
          />
        </label>
      {/each}
    </div>
    <footer>
      <button
        type="button"
        disabled={!changed}
        aria-pressed={original}
        onclick={() => (original = !original)}
        >Show defaults</button
      >
      <button type="button" onclick={copyCSS} aria-live="polite">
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
  }
  iframe {
    height: min(844px, 100dvh - 48px);
    border: none;
    box-shadow:
      0 0 0 5px #292933,
      0 18px 48px #16133526;
  }
  section {
    max-height: calc(100dvh - 48px);
    overflow: auto;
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
    border-bottom: 1px solid var(--line);
  }
  h1 {
    font-size: var(--text-xl);
    letter-spacing: -0.035em;
  }
  button,
  .edited {
    color: var(--accent);
  }
  label {
    display: grid;
    grid-template-columns: 1fr auto;
    align-items: center;
    padding-top: 10px;
  }
  code {
    font-weight: 600;
    font-size: var(--text-sm);
  }
  small {
    margin-left: 8px;
    color: var(--muted);
  }
  b {
    display: flex;
    justify-content: flex-end;
    align-items: center;
    gap: 6px;
    min-width: 4.5rem;
  }
  b span {
    color: var(--orange);
    font-size: var(--text-lg);
    line-height: 1;
  }
  input {
    grid-column: 1 / -1;
    width: 100%;
    height: 44px;
    margin: 0;
    accent-color: var(--accent);
    cursor: pointer;
  }
  footer {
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
    }
    header,
    footer {
      padding-block: 4px;
    }
  }
</style>
