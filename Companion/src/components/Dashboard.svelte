<!--
@component
The home screen. Without a ride it offers Open GPX; with one it shows the
ride's name, activity, planned start, distance, ascent and waypoints, the
map card, the elevation profile and the way into the timeline. At the bottom
are the version line, which reloads into an update, and the privacy link.
-->
<script lang="ts">
  import { privacyURL } from '../lib/privacy.ts';
  import { demoRide } from '#ride-runtime';
  import { MediaQuery } from 'svelte/reactivity';
  import { integer } from '../lib/numbers.ts';
  import { settings } from '../state/settings.svelte.ts';
  import { ride, canReload } from '../state/ride.svelte.ts';
  import {
    release,
    shouldReload,
    reloadLatest
  } from '../state/release.svelte.ts';
  import TimelineIcon from './TimelineIcon.svelte';
  import LocationButton from './LocationButton.svelte';
  import ElevationProfile from './ElevationProfile.svelte';

  let {
    openWaypoints,
    openSettings,
    openTimeline,
    load
  }: {
    openWaypoints: () => void;
    openTimeline: () => void;
    openSettings: () => void;
    load: (file: File) => Promise<void>;
  } = $props();
  const demo = __DEMO__;
  const revision = __REVISION__;
  let opening = $state(false);
  let updating = $state(false);
  let picker: HTMLInputElement;
  const data = $derived(ride.currentRide);
  const distance = $derived(settings.units.dashboard(data?.totalDistance ?? 0));
  const activity = $derived(ride.currentSession?.activity);
  const start = $derived(data?.settings?.start);
  const compact = new MediaQuery('(max-width: 26.5rem)');
  // Use the date and clock in the plan's own offset, even when travelling.
  const date = $derived(
    start
      ? new Date(start.slice(0, 10)).toLocaleDateString('en-GB', {
          weekday: 'short',
          day: 'numeric',
          month: compact.current ? 'short' : 'long',
          year: 'numeric',
          timeZone: 'UTC'
        }) +
          ' · ' +
          start.slice(11, 16)
      : ''
  );

  /** Choose one size for all three values using their actual localised widths. */
  function fitStats(row: HTMLElement) {
    if (!data) return;
    function fit() {
      if (!row.clientWidth) return;
      // Below 16rem, preserve enlarged type by moving Waypoints down first.
      const rem = parseFloat(
        getComputedStyle(document.documentElement).fontSize
      );
      for (const stacked of [false, true]) {
        if (!stacked && row.clientWidth < 16 * rem) continue;
        row.classList.toggle('stacked', stacked);
        for (const size of ['2xl', 'xl', 'lg', 'base']) {
          row.style.setProperty('--stat-size', `var(--text-${size})`);
          if (row.scrollWidth <= row.clientWidth) return;
        }
      }
    }

    fit();
    let frame: number;
    const resize = new ResizeObserver(() => {
      cancelAnimationFrame(frame);
      frame = requestAnimationFrame(fit);
    });
    resize.observe(row);
    for (const cell of row.children) resize.observe(cell);
    // Once a smaller size fits, changing --text-2xl in the font preview
    // no longer resizes any cell. Retry the full scale on each edit.
    const scale =
      import.meta.env.MODE === 'demo' ? new MutationObserver(fit) : null;
    scale?.observe(document.documentElement, { attributeFilter: ['style'] });
    return () => {
      cancelAnimationFrame(frame);
      resize.disconnect();
      scale?.disconnect();
    };
  }

  /** Opens the file picker, also from the error dialog. */
  export function chooseFile() {
    picker.click();
  }

  async function selectFile() {
    const file = picker.files?.[0];
    if (!file || opening || updating) return;
    picker.value = '';
    opening = true;
    try {
      await load(file);
    } finally {
      opening = false;
    }
  }

  /** Reloads into the latest version, unless that would lose a ride that is not saved. */
  async function reloadApp(event: MouseEvent) {
    if (demo || opening || updating || !shouldReload(event) || !canReload())
      return;
    updating = true;
    try {
      await reloadLatest();
    } finally {
      updating = false;
    }
  }
</script>

<main hidden={settings.guide} class="phone">
  <input
    id="file"
    bind:this={picker}
    onchange={selectFile}
    type="file"
    accept=".gpx,application/gpx+xml"
    hidden
  />
  <div class="home-scroll">
    <div class="home">
      <header class="home-header">
        <img width="42" height="42" src="./apple-touch-icon.png" alt="" />
        <div>GPeeks <span>Companion</span></div>
        <button
          type="button"
          class="round gear"
          id="settings"
          onclick={openSettings}
          aria-label="Settings"
          aria-haspopup="dialog"
        >
          <svg
            viewBox="0 0 24 24"
            width="25"
            height="25"
            stroke="currentColor"
            stroke-width="1.75"
            fill="none"
            stroke-linejoin="round"
            aria-hidden="true"
          >
            <path
              d="M9.6 2h4.8l.6 2.5 2 .9 2.3-1.2 3.3 5.2-2 1.8v1.6l2 1.8-3.3 5.2-2.3-1.2-2 .9-.6 2.5H9.6L9 19.5l-2-.9-2.3 1.2-3.3-5.2 2-1.8v-1.6l-2-1.8 3.3-5.2L7 5.4 9 4.5Z"
            />
            <circle cx="12" cy="12" r="3.6" />
          </svg>
        </button>
      </header>
      <div hidden={!!data || demo} class="welcome">
        <div class="brand">
          <img src="./apple-touch-icon.png" alt="" />
        </div>
        <h1>GPeeks<span>Companion</span></h1>
        <button
          id="open"
          type="button"
          onclick={chooseFile}
          disabled={opening || updating}
          class="primary"
        >
          <svg
            width="23"
            height="23"
            viewBox="0 0 24 24"
            stroke="currentColor"
            stroke-width="1.9"
            fill="none"
            stroke-linejoin="round"
            aria-hidden="true"
          >
            <path
              d="M2 7V5a1 1 0 0 1 1-1h5l3 3h10a1 1 0 0 1 1 1v10a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2V7Zm0 2h20"
            />
          </svg>
          <span>{opening ? 'Opening…' : 'Open GPX'}</span>
        </button>
        {#if !data}<LocationButton />{/if}
      </div>

      <section id="dashboard" aria-labelledby="ride-title" hidden={!data}>
        <article class="ride-card">
          <div id="map-slot">
            <h2 id="map-heading">
              <svg
                width="20"
                height="20"
                viewBox="0 0 24 24"
                aria-hidden="true"
              >
                <circle cx="12" cy="12" r="9" fill="currentColor" />
                <path
                  d="m8 12 2.7 2.8 5.5-6"
                  fill="none"
                  stroke="white"
                  stroke-width="2.2"
                  stroke-linecap="round"
                  stroke-linejoin="round"
                />
              </svg>
              GPX Loaded
            </h2>
          </div>
          <div class="ride-info">
            <h1 id="ride-title">{data?.name || data?.filename}</h1>
            <div class="ride-meta">
              <span id="ride-activity">
                <svg
                  width="19"
                  height="19"
                  viewBox="0 0 24 24"
                  stroke="currentColor"
                  stroke-linecap="round"
                  stroke-linejoin="round"
                  stroke-width="1.85"
                  fill="none"
                  aria-hidden="true"
                >
                  {#if activity === 'Hike'}
                    <circle
                      cx="14"
                      cy="3.1"
                      r="2"
                      fill="currentColor"
                      stroke="none"
                    />
                    <path
                      stroke-width="2.15"
                      d="M4.6 21.8 9 16.4l1.5-4.9 1.65-4.8 3.4 4.4 4.2-1.6M10.5 11.6l4.6 4.4.4 5.8M20.2 6.7l-2 15M8.5 5.65l-1.9 6.2-2-.7L6 6.35q.5-1.6 2.5-.7Z"
                    />
                  {:else if activity === 'Run'}
                    <circle
                      cx="16.3"
                      cy="3.25"
                      r="2.1"
                      fill="currentColor"
                      stroke="none"
                    />
                    <path
                      stroke-width="2.35"
                      d="m3.45 10.1 4.6-4.2 5.9 1.3 2.1 4 5.1-1.25M13.95 7.2l-4.6 6.85 5.9 2.2 1.6 5.45M9.35 14.05l-2.95 3.8-5.2-.75"
                    />
                  {:else}
                    <circle cx="5.25" cy="17" r="4.25" />
                    <circle cx="18.75" cy="17" r="4.25" />
                    <path
                      d="M5.25 17 10 8.7h5.65M8.2 5.2h3.5M9 5.2 12.35 17H5.25m7.1 0 3.9-7.5M18.75 17 14.3 4H18"
                    />
                  {/if}
                </svg>
                {activity}
              </span>
              {#if start}
                <time id="ride-date" datetime={start}>{date}</time>
              {/if}
            </div>
            <div class="ride-stats" {@attach fitStats}>
              <div
                ><b id="distance"
                  >{distance}<small>{
                    ' ' + settings.units.distanceUnit
                  }</small></b
                >Distance</div
              >
              <div>
                <b id="ascent">{#if data?.hasElevation}{settings.units.height(
                      data.ascent
                    )}<small>{
                      ' ' + settings.units.shortUnit
                    }</small>{:else}—{/if}</b
                >Ascent
              </div>
              <button
                id="ride-points"
                onclick={openWaypoints}
                disabled={!ride.visibleWaypoints.length}
                type="button"
                aria-haspopup="dialog"
              >
                <b>{integer(ride.visibleWaypoints.length)}</b> Waypoints
                <svg
                  width="13"
                  height="13"
                  viewBox="0 0 24 24"
                  fill="none"
                  stroke="currentColor"
                  stroke-width="3"
                  stroke-linecap="round"
                  stroke-linejoin="round"
                  aria-hidden="true"
                >
                  <path d="m9 6 6 6-6 6" />
                </svg>
              </button>
            </div>
            {#if data}<ElevationProfile ride={data} />{/if}
            <button
              id="timeline"
              onclick={openTimeline}
              type="button"
              class="primary"
              aria-haspopup="dialog"
            >
              <TimelineIcon />
              Open timeline
            </button>
          </div>
        </article>
        <button
          id="replace"
          hidden={demoRide?.replay}
          type="button"
          onclick={chooseFile}
          disabled={opening || updating}
        >
          <svg
            width="20"
            height="20"
            viewBox="0 0 24 24"
            stroke="currentColor"
            stroke-width="2"
            stroke-linecap="round"
            stroke-linejoin="round"
            fill="none"
            aria-hidden="true"
          >
            <path d="M3.5 7.5h17l-4.6-4.4m4.6 13.4h-17l4.6 4.4" />
          </svg>
          <span>{opening ? 'Opening…' : 'Replace GPX'}</span>
        </button>
      </section>
      <div
        id="storage"
        role="status"
        hidden={!ride.message}
        data-saved={ride.saved || undefined}
      >
        {ride.message}
      </div>
    </div>
  </div>
  <div id="release" class={{ demo }}>
    {#if demo}
      Simulator · {demoRide?.replay ? 'FIT replay' : 'Open timeline to play'}
    {:else}
      <button
        type="button"
        id="reload"
        disabled={opening || updating}
        data-state={release.state}
        title={release.state === 'current' ? 'Double-tap to reload' : ''}
        onclick={reloadApp}
      >
        <svg
          width="16"
          height="16"
          viewBox="0 0 24 24"
          fill="none"
          stroke="currentColor"
          stroke-width="2.2"
          stroke-linecap="round"
          stroke-linejoin="round"
          aria-hidden="true"
        >
          <path d="M20 5v6h-6M20 11a8 8 0 1 0-1.6 6" />
        </svg>
        <span aria-live="polite">{release.text}</span>
      </button>
      <code id="revision" title="Running version">{revision}</code>
    {/if}
    <a href={privacyURL} target="_blank" rel="noopener noreferrer">Privacy</a>
  </div>
</main>

<style>
  .phone {
    --edge: var(--browser-space);
    position: relative;
    isolation: isolate;
    display: flex;
    flex-direction: column;
    width: 100%;
    overflow: hidden;
    container: phone / size;
    height: calc(100dvh + 2 * var(--edge));
    padding: calc(var(--edge) + env(safe-area-inset-top))
      env(safe-area-inset-right) calc(var(--edge) + env(safe-area-inset-bottom))
      env(safe-area-inset-left);
  }
  /* Keep the dashboard out of the timeline's scroll range. */
  :global(html:has(#ride-timeline[open])) .phone {
    --edge: 0px;
  }
  .phone::before,
  .phone::after {
    content: '';
    position: absolute;
    inset: 0 0 29%;
    z-index: -1;
    pointer-events: none;
    mask-image: linear-gradient(black, #0009 54%, transparent);
  }
  .phone::before {
    background:
      radial-gradient(
        ellipse at 68% 0,
        light-dark(#dbf7eb, #103f36),
        transparent 82%
      ),
      radial-gradient(
        ellipse at 0 15%,
        light-dark(#e2f2ff, #142f45),
        transparent 78%
      );
  }
  .phone::after {
    background: url('/contours.svg') 53% 28% / cover no-repeat;
    filter: brightness(0) saturate(100%) invert(38%) sepia(32%) saturate(674%)
      hue-rotate(134deg);
    opacity: 0.55;
  }
  :global(:root[data-theme='dark']) .phone::after {
    filter: none;
    opacity: 0.4;
  }
  .welcome {
    display: flex;
    flex: 1;
    flex-direction: column;
    align-items: center;
    justify-content: center;
    padding: 2.25rem 0.75rem;
    text-align: center;
  }
  .brand {
    aspect-ratio: 1;
    overflow: hidden;
    width: clamp(82px, 13svh, 108px);
    border-radius: 23%;
    margin-bottom: 21px;
    box-shadow:
      0 12px 24px -8px #005f643d,
      0 3px 7px #1226230a;
  }
  .brand img {
    display: block;
    width: 100%;
  }
  h1 {
    font-size: var(--text-3xl);
    font-weight: 730;
    line-height: 1.05;
    letter-spacing: -0.052em;
  }
  h1 span {
    display: block;
    font-size: var(--text-xl);
    font-weight: 480;
    color: var(--muted);
    letter-spacing: -0.025em;
    margin-top: 5px;
  }
  #open {
    display: flex;
    align-items: center;
    justify-content: center;
    margin-top: clamp(38px, 8svh, 72px);
    box-shadow: 0 5px 15px #0067db1c;
  }
  #storage {
    flex: none;
    max-width: 310px;
    margin: 0.5rem auto 0;
    color: var(--orange);
    font-size: var(--text-sm);
    text-align: center;
  }
  #storage[data-saved] {
    color: var(--green);
  }
  @media (max-height: 480px) {
    .welcome {
      padding: 0 20px 20px;
    }
    .brand {
      width: 60px;
      margin-bottom: 12px;
    }
    #open {
      margin-top: 22px;
    }
  }
  .home-scroll {
    display: flex;
    flex: 1;
    flex-direction: column;
    overflow: auto;
  }
  .home {
    --gutter: clamp(14px, 4.7vw, 22px);
    width: 100%;
    max-width: 464px;
    margin: auto;
    padding: 18px var(--gutter);
  }
  .home-header {
    display: flex;
    flex: none;
    align-items: center;
    gap: 0.625rem;
    margin: 0 3px 32px;
    font-size: var(--text-xl);
    font-weight: 740;
    letter-spacing: -0.048em;
  }
  .home-header img {
    border-radius: 23%;
    box-shadow: 0 2px 6px #14334b21;
  }
  .home-header span {
    font-size: var(--text-lg);
    font-weight: 490;
    letter-spacing: -0.038em;
    color: var(--muted);
  }
  .gear {
    margin-left: auto;
    background: light-dark(#ffffffbb, #283035cc);
    box-shadow:
      inset 0 0 0 1px #80808020,
      0 1px 5px #14272009;
    backdrop-filter: blur(16px);
  }
  .home:has(#dashboard[hidden]) .home-header {
    position: absolute;
    top: calc(var(--edge) + env(safe-area-inset-top) + 16px);
    right: 16px;
  }
  .home:has(#dashboard[hidden]) .home-header :is(img, div) {
    display: none;
  }
  .phone:has(#dashboard:not([hidden])) {
    --paper: light-dark(#fff, #202226);
    --muted: light-dark(#626c79, #acb5c3);
    --line: light-dark(#e3e7ed, #383c42);
    background: light-dark(#f5f7fa, #101215);
  }
  /* Keep the map, details and buttons in one column. Only the map can
     shrink. If even the minimum sizes do not fit, the page still scrolls. */
  .home:has(#dashboard:not([hidden])) {
    /* Reduce the inset on narrow phones to leave 292px for the three stats. */
    --card-gutter: clamp(var(--gutter), 50vw - 146px, 40px);
    padding-inline: var(--card-gutter);
    display: flex;
    flex-direction: column;
    min-height: 0;
    container-type: inline-size;
  }
  .home:has(#dashboard:not([hidden])) .home-header {
    margin-inline: calc(3px + var(--gutter) - var(--card-gutter));
  }
  #dashboard,
  .ride-card {
    display: contents;
  }
  .ride-card #map-slot {
    flex: 0 1 42cqw;
    min-height: 68px;
  }
  .ride-info {
    flex: none;
    border-radius: 0 0 29px 29px;
    background-color: var(--paper);
    overflow-wrap: anywhere;
    box-shadow:
      0 14px 36px -14px #183a5b25,
      0 2px 7px #173a580a,
      0 0 0 1px #8189931a;
    padding: 21px 21px 20px;
  }
  #ride-title {
    display: -webkit-box;
    overflow: hidden;
    -webkit-box-orient: vertical;
    -webkit-line-clamp: 2;
    line-clamp: 2;
    font-size: var(--text-3xl);
    line-height: 1.09;
    letter-spacing: -0.045em;
    font-weight: 735;
  }
  .ride-meta {
    display: flex;
    align-items: center;
    gap: 8px;
    margin-top: 0.5rem;
    color: var(--muted);
    font-size: var(--text-sm);
    font-weight: 465;
  }
  #ride-activity {
    display: flex;
    align-items: center;
    gap: 5px;
    flex: none;
    font-weight: 600;
  }
  #ride-date {
    display: flex;
    align-items: center;
    gap: 8px;
  }
  #ride-date::before {
    content: '';
    flex: none;
    width: 3px;
    height: 3px;
    border-radius: 50%;
    background: currentColor;
  }
  @container (max-width: 23rem) {
    #ride-date {
      font-size: var(--text-xs);
    }
  }
  .ride-stats {
    display: flex;
    justify-content: space-between;
    column-gap: 6px;
    margin-top: 21px;
    padding-top: 19px;
    border-top: 1px solid var(--line);
    color: var(--muted);
    font-size: var(--text-xs);
    font-weight: 455;
  }
  .ride-stats > * {
    flex: none;
    white-space: nowrap;
  }
  .ride-stats > * + * {
    padding-left: 10px;
    border-left: 1px solid var(--line);
  }
  .ride-stats b {
    display: block;
    line-height: 1.16;
    font-weight: 680;
    letter-spacing: -0.04em;
    font-size: var(--stat-size, var(--text-2xl));
    margin-bottom: 3px;
    color: var(--ink);
  }
  .ride-stats small {
    font-size: var(--text-sm);
    font-weight: 550;
    letter-spacing: -0.03em;
  }
  #ride-points {
    font-weight: inherit;
    text-align: left;
  }
  #ride-points svg {
    display: inline;
    vertical-align: middle;
  }
  #ride-points:disabled {
    opacity: 1;
  }
  #ride-points:disabled svg {
    display: none;
  }
  .ride-stats:global(.stacked) {
    display: grid;
    grid-template-columns: max-content max-content;
    row-gap: 8px;
  }
  .ride-stats:global(.stacked) #ride-points {
    grid-column: 1 / -1;
    display: flex;
    align-items: center;
    gap: 6px;
    padding-left: 0;
    border-left: none;
    border-top: 1px solid var(--line);
  }
  #timeline {
    display: flex;
    align-items: center;
    justify-content: center;
    margin-top: 22px;
    min-height: 53px;
    border-radius: 17px;
    box-shadow: 0 4px 8px #0467de12;
  }
  #release {
    display: flex;
    flex: none;
    align-items: center;
    justify-content: center;
    gap: 0.625rem;
    min-height: 2.75rem;
    margin-bottom: max(0px, 8px - env(safe-area-inset-bottom));
    color: var(--muted);
    font-size: var(--text-xs);
  }
  #release a {
    display: inline-flex;
    align-items: center;
    justify-content: center;
    min-width: 44px;
    min-height: 44px;
    color: inherit;
    text-decoration: underline;
    text-underline-offset: 0.15em;
  }
  #reload {
    display: flex;
    align-items: center;
    gap: 0.375rem;
    -webkit-user-select: none;
    user-select: none;
  }
  #reload[data-state='current'] {
    font-weight: 450;
  }
  #reload[data-state='current'] svg {
    display: none;
  }
  #reload[data-state='available'] {
    color: var(--blue);
    font-weight: 650;
  }
  #reload[data-state='error'] {
    color: var(--orange);
  }
  #release.demo {
    font-size: var(--text-sm);
    text-align: center;
    padding-inline: 8px;
  }
  #revision {
    letter-spacing: 0;
  }
  @container phone (max-height: 780px) {
    .home {
      padding-block: 12px;
    }
    .home-header img {
      width: 36px;
      height: 36px;
    }
    .ride-info {
      padding: 16px 18px;
    }
    .ride-stats {
      margin-top: 15px;
      padding-top: 14px;
    }
    #timeline {
      margin-top: 17px;
    }
  }
  @container phone (max-height: 675px) {
    .home {
      padding-block: 9px;
    }
    .ride-info {
      padding-block: 13px;
    }
    #ride-title {
      text-wrap: balance;
    }
    .ride-stats {
      margin-top: 12px;
      padding-top: 11px;
    }
    #timeline {
      margin-top: 14px;
      min-height: 48px;
    }
  }
  @container phone (max-height: 595px) {
    .home-header {
      margin-bottom: 28px;
    }
    .ride-info {
      padding: 13px 16px;
    }
    .ride-meta {
      margin-top: 5px;
    }
    #timeline {
      min-height: 46px;
      margin-top: 16px;
    }
  }
  @container (max-width: 21rem) {
    /* The full name has to stay on one line beside the settings button. */
    .home-header {
      font-size: var(--text-lg);
    }
    .home-header span {
      font-size: var(--text-base);
    }
    .ride-info {
      padding-inline: clamp(10px, 50cqw - 139px, 18px);
    }
    .ride-stats > * + * {
      padding-left: 6px;
    }
  }
  @container phone (max-height: 540px) {
    .home {
      padding-block: 4px;
    }
    .home-header {
      margin-bottom: 14px;
    }
    .ride-info {
      padding-block: 9px;
    }
    .ride-stats {
      margin-top: 8px;
      padding-top: 7px;
    }
    #timeline {
      margin-top: 10px;
    }
    #storage[data-saved] {
      margin-top: 0;
    }
  }

  /* Match TrackColors.red in the Mac app for both dashboard renderers. */
  #map-slot {
    --dashboard-track: #f23340;
    position: relative;
    overflow: hidden;
    border-radius: 29px 29px 0 0;
  }
  #map-heading {
    position: absolute;
    top: 16px;
    left: 16px;
    display: flex;
    align-items: center;
    gap: 4px;
    min-height: 26px;
    padding: 0 10px 0 5px;
    border-radius: 999px;
    background: white;
    color: #0a7649;
    font-size: var(--text-xs);
    font-weight: 650;
    letter-spacing: -0.01em;
    pointer-events: none;
  }
  #replace {
    display: flex;
    flex: none;
    align-items: center;
    gap: 0.5rem;
    margin: clamp(16px, 3cqh, 26px) auto 0;
    color: var(--blue);
    font-weight: 520;
  }
</style>
