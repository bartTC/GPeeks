<script lang="ts">
  import { onMount, tick } from 'svelte';
  import { preferences } from '#ride-runtime';
  import { settings } from './settings.svelte.ts';
  import { shortcutURL } from './alarm.js';

  let { onenter, onexit }: { onenter: () => void; onexit: () => void } = $props();
  const instructions =
    'Create a shortcut named GPeeks Alarm. Get dates from Shortcut Input, a local time in HH:mm format. ' +
    'Use that time to add one new, enabled, non-repeating alarm labelled GPeeks in Clock. ' +
    'Keep existing alarms. Then open the Alarms tab in Clock.';
  const appTitle = document.title;
  const key = 'gpeeks-companion:shortcut';
  let guide: HTMLDivElement;
  let heading: HTMLHeadingElement;
  let create: HTMLHeadingElement;
  let test: HTMLHeadingElement;
  let result: HTMLDivElement;
  let field: HTMLTextAreaElement;
  let prompt: HTMLDetailsElement;
  let copied = $state(false);
  let message = $state('');
  let time = $state('');

  try {
    settings.shortcutReady = preferences?.getItem(key) === '1';
  } catch {
    /* The guide also works without storage. */
  }

  function mark(ready: boolean) {
    settings.shortcutReady = ready;
    try {
      preferences?.setItem(key, ready ? '1' : '0');
    } catch {
      /* Memory only. */
    }
  }

  // The guide has its own history entry and is available offline.
  async function syncPage() {
    const active = location.hash === '#alarm-setup';
    if (active === settings.guide) return;
    if (active) onenter();
    settings.guide = active;
    document.title = active ? 'Alarm shortcut · ' + appTitle : appTitle;
    await tick();
    if (active) {
      guide.scrollTop = 0;
      heading.focus({ preventScroll: true });
    } else onexit();
  }

  onMount(() => {
    syncPage();
    window.addEventListener('popstate', syncPage);
    return () => window.removeEventListener('popstate', syncPage);
  });

  export function open() {
    prompt.open = false;
    copied = false;
    message = time = '';
    history.pushState({ fromSettings: true }, '', '#alarm-setup');
    syncPage();
  }

  function back() {
    if (history.state?.fromSettings) return history.back();
    history.replaceState(null, '', location.pathname + location.search);
    syncPage();
  }

  async function goTo(title: HTMLHeadingElement) {
    time = '';
    await tick();
    title.focus({ preventScroll: true });
    title.scrollIntoView({ block: 'start' });
  }

  // Keep the handoff in the tap. Only the rider can confirm the result in Clock.
  async function testAlarm(link: HTMLAnchorElement) {
    const target = new Date(Date.now() + 10 * 60000);
    time = [target.getHours(), target.getMinutes()].map((n) => String(n).padStart(2, '0')).join(':');
    link.href = shortcutURL(time);
    await tick();
    result.scrollIntoView({ block: 'nearest' });
  }

  async function copyPrompt() {
    try {
      await navigator.clipboard.writeText(field.value);
    } catch {
      if (!settings.guide) return;
      prompt.open = true;
      field.focus();
      field.setSelectionRange(0, field.value.length);
      let success = false;
      try {
        success = document.execCommand('copy');
      } catch {
        /* Leave the text selected. */
      }
      if (!success) {
        message = 'Select Copy from the text menu.';
        return;
      }
    }
    copied = true;
    message = '';
  }
</script>

<div id="shortcut" role="main" aria-labelledby="shortcut-heading" bind:this={guide} hidden={!settings.guide}>
  <header>
    <div>
      <button id="shortcut-back" onclick={back} type="button">
        <svg
          width="20"
          height="20"
          viewBox="0 0 24 24"
          fill="none"
          stroke="currentColor"
          stroke-width="2.5"
          stroke-linecap="round"
          stroke-linejoin="round"
          aria-hidden="true"><path d="m15 4-8 8 8 8" /></svg
        >
        Settings
      </button>
      <h1 id="shortcut-heading" bind:this={heading} tabindex="-1">Alarm shortcut</h1>
    </div>
  </header>
  <article>
    <section>
      <h2 id="test-heading" bind:this={test} tabindex="-1">Test the shortcut</h2>
      <p>
        Already have <b>GPeeks Alarm</b>? Set a real alarm for 10 minutes from now. Check it in Clock, then
        delete it.
      </p>
      <a
        id="test-shortcut"
        hidden={!!time}
        href="shortcuts://run-shortcut?name=GPeeks%20Alarm"
        onclick={(e) => testAlarm(e.currentTarget)}
        class="primary">Set test alarm ↗</a
      >
      <div id="test-result" bind:this={result} hidden={!time}>
        <p role="status">
          Did Clock show an enabled <b>GPeeks</b> alarm for <b><time id="test-time">{time}</time></b>?
        </p>
        <div class="shortcut-actions">
          <button
            id="shortcut-confirm"
            onclick={() => {
              mark(true);
              back();
            }}
            class="primary">Yes, it worked</button
          >
          <button
            id="shortcut-failed"
            onclick={() => {
              mark(false);
              goTo(create);
            }}>No, set it up</button
          >
        </div>
      </div>
      <button id="forget-shortcut" hidden={!settings.shortcutReady} onclick={() => mark(false)}
        >Forget setup confirmation</button
      >
    </section>
    <section>
      <h2 id="create-heading" bind:this={create} tabindex="-1">Create GPeeks Alarm</h2>
      <p>
        Copy the prompt, open Shortcuts and paste it into the description field. Save as <b>GPeeks Alarm</b>.
      </p>
      <div class="shortcut-actions">
        <button id="copy-prompt" onclick={copyPrompt}>
          <svg
            width="19"
            height="19"
            viewBox="0 0 24 24"
            stroke="currentColor"
            stroke-width="1.8"
            fill="none"
            aria-hidden="true"
            ><rect x="8" y="8" width="13" height="13" rx="3" /><path
              d="M5 16H4a2 2 0 0 1-2-2V5a3 3 0 0 1 3-3h9a2 2 0 0 1 2 2v1"
            /></svg
          >
          <span>{copied ? 'Copied ✓' : 'Copy prompt'}</span>
        </button>
        <a id="create-shortcut" href="shortcuts://create-shortcut">Create shortcut ↗</a>
      </div>
      <details bind:this={prompt}>
        <summary>Show prompt</summary>
        <textarea
          id="shortcut-prompt"
          bind:this={field}
          aria-label="Shortcut prompt"
          readonly
          rows="6"
          value={instructions}
        ></textarea>
        <p id="copy-status" role="status">{message}</p>
      </details>
    </section>
    <section>
      <h2>Set up manually or repair</h2>
      <p>No description field? Add these actions in order. For an existing shortcut, check all three.</p>
      <a id="open-shortcut" href="shortcuts://open-shortcut?name=GPeeks%20Alarm">Open existing shortcut ↗</a>
      <ol>
        <li><b>Get Dates from Input</b><br />Choose <b>Shortcut Input</b> as the source.</li>
        <li>
          <b>Create Alarm</b><br />Use the date from the first action. Set the label to <b>GPeeks</b> and leave
          <b>Repeat</b> off.
        </li>
        <li><b>Open Tab</b><br />Choose <b>Alarms</b> in Clock. Save the shortcut as <b>GPeeks Alarm</b>.</li>
      </ol>
      <button id="back-to-test" onclick={() => goTo(test)}>↑ Back to test</button>
    </section>
  </article>
</div>
