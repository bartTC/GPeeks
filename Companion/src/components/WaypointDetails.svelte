<!--
@component
Waypoint details from the map, list or timeline. A second modal keeps outside
taps and Escape local to the open menu, including when the timeline is modal.
-->
<script lang="ts">
  import { onMount, untrack } from 'svelte';
  import { selected, pointDetails } from '../state/map.svelte.ts';
  import { editBreak, ios, positionEvents } from '../state/location.svelte.ts';
  import { duration } from '../lib/time.ts';
  import type { RideSession, Timing } from '../lib/forecast.ts';
  import type { Waypoint } from '../lib/types.ts';

  let {
    session,
    point,
    timelineTime
  }: { session: RideSession; point: Waypoint; timelineTime?: Timing } =
    $props();
  let data = $state.raw(
    untrack(() => pointDetails(session, point, timelineTime))
  );
  let detail: HTMLDialogElement;
  let maps: HTMLDialogElement;
  let editor: HTMLDialogElement;
  let field: HTMLInputElement;
  let invalid = $state(false);
  let removed = $state(0);
  let timer: number | undefined;
  const presets = [10, 20, 30, 60];
  const short = (seconds: number) => duration(seconds).replace(/ 0 min$/, '');

  onMount(() => {
    detail.showModal();
    detail.focus({ preventScroll: true });
    function refresh() {
      data = pointDetails(session, point);
      if (!data.editable) {
        editor.close();
        removed = 0;
      }
    }
    positionEvents.addEventListener('change', refresh);
    return () => {
      clearTimeout(timer);
      positionEvents.removeEventListener('change', refresh);
    };
  });

  /** Only dismiss a tap that begins and ends outside the sheet. */
  function dismissOutside(dialog: HTMLDialogElement) {
    function outside(e: MouseEvent) {
      if (e.target !== dialog) return false;
      const r = dialog.getBoundingClientRect();
      return (
        e.clientX < r.left ||
        e.clientX > r.right ||
        e.clientY < r.top ||
        e.clientY > r.bottom
      );
    }
    let startedOutside = false;
    const start = (e: PointerEvent) => {
      startedOutside = outside(e);
    };
    const end = (e: MouseEvent) => {
      if (startedOutside && outside(e)) dialog.close();
    };
    dialog.addEventListener('pointerdown', start);
    dialog.addEventListener('click', end);
    return () => {
      dialog.removeEventListener('pointerdown', start);
      dialog.removeEventListener('click', end);
    };
  }

  /** Fit the menu above or below the button and keep it above the phone keyboard. */
  function openMenu(menu: HTMLDialogElement, button: HTMLElement) {
    const viewport = window.visualViewport;
    function place() {
      const r = button.getBoundingClientRect();
      const top = (viewport?.offsetTop ?? 0) + 10;
      const bottom = top + (viewport?.height ?? innerHeight) - 20;
      menu.style.maxHeight = bottom - top + 'px';
      const h = menu.offsetHeight;
      const y = r.top - h - 5 >= top ? r.top - h - 5 : r.bottom + 5;
      menu.style.top = Math.max(top, Math.min(y, bottom - h)) + 'px';
      menu.style.left =
        Math.max(10, Math.min(innerWidth - 10, r.right) - menu.offsetWidth) +
        'px';
    }
    menu.showModal();
    menu.scrollTop = 0;
    place();
    viewport?.addEventListener('resize', place);
    viewport?.addEventListener('scroll', place);
    menu.addEventListener(
      'close',
      () => {
        viewport?.removeEventListener('resize', place);
        viewport?.removeEventListener('scroll', place);
      },
      { once: true }
    );
  }

  function edit(button: HTMLElement) {
    const minutes = Math.round(data.stop / 60);
    field.value =
      minutes >= 60
        ? Math.floor(minutes / 60) + ':' + String(minutes % 60).padStart(2, '0')
        : minutes
          ? String(minutes)
          : '';
    invalid = false;
    openMenu(editor, button);
    field.focus({ preventScroll: true });
    field.select();
  }

  function apply(seconds: number) {
    const prior = data.stop;
    editor.close();
    if (!editBreak(point, seconds)) return;
    clearTimeout(timer);
    removed = seconds ? 0 : prior;
    if (removed) timer = window.setTimeout(() => (removed = 0), 6500);
  }

  function submit(e: SubmitEvent) {
    e.preventDefault();
    const parts = /^(\d{1,5})(?::([0-5]\d))?$/.exec(field.value.trim());
    const minutes = !parts
      ? 0
      : parts[2]
        ? Number(parts[1]) * 60 + Number(parts[2])
        : Number(parts[1]);
    if (minutes > 0) apply(minutes * 60);
    else {
      invalid = true;
      field.focus();
    }
  }
</script>

<dialog
  id="map-detail"
  bind:this={detail}
  {@attach dismissOutside}
  onclose={() => (selected.current = null)}
  class="map-sheet"
  aria-labelledby="point-title"
>
  <header>
    <div>
      <div id="point-kind">{data.kind}</div>
      <h2 id="point-title" class={{ 'long-name': point.name.length > 50 }}>{
        point.name
      }</h2>
    </div>
    <button
      class="round maps"
      type="button"
      aria-label="Open in Maps"
      aria-haspopup="dialog"
      onclick={(e) => openMenu(maps, e.currentTarget)}
    >
      <svg viewBox="0 0 24 24" aria-hidden="true">
        <path d="M3 5l6-2 6 2 6-2v16l-6 2-6-2-6 2zM9 3v16m6-14v16" />
      </svg>
    </button>
    <button
      class="round"
      aria-label="Close details"
      onclick={() => detail.close()}
    >
      <svg viewBox="0 0 24 24" aria-hidden="true">
        <path d="M6 6l12 12M6 18 18 6" />
      </svg>
    </button>
  </header>
  <div class="sheet">
    <p id="point-note" hidden={!point.note}>{point.note}</p>
    <dl id="point-data">
      {#each data.fields as row}
        <div><dt>{row.key}</dt><dd class={row.state}>{row.value}</dd></div>
      {/each}
    </dl>
    {#if data.editable}
      <button
        class={['break-field', { planned: !!data.stop }]}
        type="button"
        aria-haspopup="dialog"
        onclick={(e) => edit(e.currentTarget)}
      >
        <span>
          <svg viewBox="0 0 24 24" aria-hidden="true">
            <circle cx="12" cy="12" r="10" />
            <path d="M12 6v6l4 2" />
          </svg>
          Planned break
        </span>
        <span class="break-action">
          {data.stop ? short(data.stop) : 'Add break'}
          <svg viewBox="0 0 24 24" aria-hidden="true">
            <path d={data.stop ? 'm5 9 7 7 7-7' : 'M5 12h14M12 5v14'} />
          </svg>
        </span>
      </button>
      {#if data.leave}
        <div class="leave"
          ><span>{data.departureLabel}</span><b>{data.leave}</b></div
        >
      {/if}
      {#if removed}
        <div class="undo" role="status"
          >Break removed<button onclick={() => apply(removed)}
            >Undo</button
          ></div
        >
      {/if}
    {/if}
  </div>
</dialog>

<dialog
  class="menu"
  id="map-options"
  bind:this={maps}
  aria-label="Open in Maps"
  {@attach dismissOutside}
>
  {#snippet mapLink(label: string, href: string, icon: string)}
    <a
      class="map-link"
      {href}
      target="_blank"
      rel="noopener noreferrer"
      onclick={() => maps.close()}
    >
      <svg viewBox="0 0 24 24" aria-hidden="true">
        <path d={icon} />
      </svg>
      {label}<svg viewBox="0 0 24 24" aria-hidden="true">
        <path d="M7 17 18 6M7 6h11v11" />
      </svg>
    </a>
  {/snippet}
  {#if ios}
    {@render mapLink(
      'Apple Maps',
      data.apple,
      'M3 5l6-2 6 2 6-2v16l-6 2-6-2-6 2zM9 3v16m6-14v16'
    )}
  {/if}
  {@render mapLink(
    'Google Maps',
    data.google,
    'M19 10c0 5-7 12-7 12S5 15 5 10a7 7 0 1 1 14 0ZM15 10a3 3 0 1 1-6 0 3 3 0 1 1 6 0'
  )}
</dialog>

<dialog
  class="menu"
  id="break-editor"
  bind:this={editor}
  aria-label="Planned break"
  {@attach dismissOutside}
>
  <form onsubmit={submit}>
    <input
      bind:this={field}
      aria-label="Break duration"
      aria-describedby="break-help"
      aria-invalid={invalid}
      oninput={() => (invalid = false)}
      enterkeyhint="done"
      autocomplete="off"
      placeholder="Minutes or H:MM"
    />
    <button type="submit" aria-label="Save break"
      ><svg viewBox="0 0 24 24" aria-hidden="true">
        <path d="m4 12 5 5L20 6" /></svg
    ></button>
  </form>
  <div id="break-help" class={{ invalid }} role="status">{
    invalid
      ? 'Enter minutes or H:MM, e.g. 90 or 1:30.'
      : 'Minutes or H:MM · 120 = 2:00'
  }</div>
  {#each presets as minutes}
    <button
      class="choice"
      type="button"
      aria-pressed={data.stop === minutes * 60}
      onclick={() => apply(minutes * 60)}
    >
      {short(minutes * 60)}
      {#if data.stop === minutes * 60}<svg
          viewBox="0 0 24 24"
          aria-hidden="true"
        >
          <path d="m4 12 5 5L20 6" />
        </svg>{/if}
    </button>
  {/each}
  {#if data.stop}
    <button type="button" class="choice remove" onclick={() => apply(0)}>
      <svg viewBox="0 0 24 24" aria-hidden="true">
        <path
          d="M3 6h18M6 6l1 14a1 1 0 0 0 1 1h8a1 1 0 0 0 1-1l1-14M9 6V3h6v3m-5 4v7m4-7v7"
        /></svg
      >Remove break
    </button>
  {/if}
</dialog>

<style>
  #map-detail {
    --sky: light-dark(#eaf4ff, #152c43);
    font-size: 1.0625rem;
    line-height: 1.35;
    font-variant-numeric: tabular-nums;
    padding-bottom: 0;
    box-shadow: 0 -6px 26px #16284610;
  }
  #map-detail .sheet {
    font-size: inherit;
    padding-bottom: max(1.8125rem, env(safe-area-inset-bottom));
  }
  #point-kind {
    margin-bottom: 3px;
    color: var(--muted);
    font-size: 14px;
    font-weight: 550;
  }
  #point-note {
    margin: 16px 0 11px;
    color: var(--ink);
    font-size: inherit;
    line-height: 1.4;
    text-wrap: pretty;
    white-space: pre-wrap;
  }
  #point-data {
    margin: 0;
  }
  #point-data div {
    display: flex;
    justify-content: space-between;
    align-items: center;
    gap: 6px;
    line-height: 1.3;
    padding-block: 10px;
    border-bottom: 1px solid var(--line);
  }
  #point-data dt {
    flex-shrink: 0;
    color: var(--muted);
  }
  #point-data dd {
    margin: 0;
    font-weight: 565;
    text-align: right;
  }
  #point-title {
    font-size: 24px;
    font-weight: 670;
    line-height: 1.15;
  }
  #map-detail header:has(.long-name) {
    position: static;
  }
  #point-data .late {
    background: light-dark(#ffae54, #ffaf68);
    color: #381b00;
    border-radius: 14px;
    padding: 0 8px;
  }
  #point-data .tight {
    color: var(--orange);
  }
  #point-data .ok {
    color: var(--green);
  }
  svg {
    width: 21px;
    height: 21px;
    fill: none;
    stroke: currentColor;
    stroke-width: 2;
    stroke-linecap: round;
    stroke-linejoin: round;
  }
  header > div {
    min-width: 0;
    margin-right: auto;
  }
  #map-detail header {
    padding: 15px 14px 14px 20px;
    gap: 7px;
  }
  header svg {
    width: 20px;
  }
  .maps {
    color: var(--blue);
    background: var(--sky);
  }
  .break-field,
  .break-field span,
  .leave,
  .undo,
  .choice,
  .map-link,
  form {
    display: flex;
    align-items: center;
    gap: 8px;
  }
  .break-field,
  .leave,
  .undo,
  .choice,
  .map-link {
    justify-content: space-between;
  }
  .break-field {
    width: 100%;
    min-height: 54px;
    margin-top: 12px;
    padding: 5px 0;
    font-weight: 400;
    line-height: 1.15;
    color: var(--muted);
    border-radius: 14px;
    text-align: left;
  }
  .break-field.planned {
    padding-inline: 12px 5px;
    font-weight: 550;
    color: light-dark(#005ac2, #91caff);
    --stripe: light-dark(#d8eaff, #1b3a5a);
    background:
      repeating-linear-gradient(
        -50deg,
        var(--stripe) 0 2px,
        transparent 2px 9px
      ),
      var(--sky);
  }
  .break-field .break-action {
    justify-content: center;
    min-width: 108px;
    min-height: 44px;
    padding-inline: 15px;
    gap: 7px;
    border-radius: 999px;
    background: light-dark(#065ecc, #075dc5);
    color: white;
    font-weight: 655;
    text-align: center;
  }
  .break-action svg {
    width: 16px;
    height: 16px;
  }
  .leave {
    padding: 10px 0 2px;
    gap: 6px;
    line-height: 1.3;
    color: var(--muted);
  }
  .leave b {
    color: var(--ink);
    font-weight: 565;
    text-align: right;
  }
  .undo {
    background: var(--wash);
    padding-inline: 13px;
    border-radius: 12px;
    margin-top: 8px;
  }
  .undo button,
  .choice[aria-pressed='true'] {
    color: var(--blue);
  }
  .menu {
    position: fixed;
    inset: auto;
    margin: 0;
    width: min(245px, 100vw - 28px);
    padding: 6px;
    border-radius: 17px;
    box-shadow:
      0 12px 50px #0f172a35,
      0 1px 8px #10172218;
  }
  .menu::backdrop {
    background: #0d172854;
    backdrop-filter: none;
  }
  .choice,
  .map-link {
    width: 100%;
    min-height: 44px;
    padding: 0 12px;
    border-radius: 11px;
    border-top: 1px solid var(--line);
    font-size: 1rem;
    font-weight: 560;
    line-height: 1.15;
    gap: 11px;
  }
  .map-link {
    justify-content: flex-start;
    text-decoration: none;
    color: var(--ink);
  }
  .map-link:focus-visible {
    outline-offset: -3px;
    border-radius: 10px;
  }
  .map-link:first-child {
    border-top: 0;
  }
  .map-link svg:last-child {
    margin-left: auto;
  }
  form {
    padding: 5px;
  }
  form input {
    min-width: 0;
    flex: 1;
    height: 44px;
    background: var(--wash);
    color: var(--ink);
    font: inherit;
    font-size: 19px;
    font-weight: 580;
    border-radius: 12px;
    border: 1.5px solid var(--blue);
    padding: 0 10px;
  }
  form button {
    display: grid;
    place-items: center;
    border-radius: 12px;
    color: white;
    background: #066be0;
  }
  #break-help {
    font-size: 14px;
    margin: 4px 6px 10px;
    color: var(--muted);
  }
  .choice.remove {
    border-top: 4px solid var(--wash);
    justify-content: flex-start;
    margin-top: 5px;
    min-height: 48px;
  }
  .choice.remove,
  #break-help.invalid {
    color: var(--destructive);
  }
  @media (max-width: 335px) {
    #map-detail {
      font-size: 16px;
    }
    #map-detail .sheet {
      padding-inline: 15px;
    }
    #point-title {
      font-size: 22px;
    }
    #point-kind {
      font-size: 13px;
    }
    .break-field {
      gap: 4px;
    }
    .break-field.planned {
      padding-inline: 7px 4px;
    }
    .break-field .break-action {
      min-width: 90px;
      padding-inline: 9px;
      gap: 4px;
    }
    #map-detail header {
      padding-left: 15px;
    }
  }
</style>
