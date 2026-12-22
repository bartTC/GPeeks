<!--
@component
The home screen. Without a ride it offers Open GPX; with one it shows the
ride's name, planned start, distance, ascent and waypoints, the map card, the
elevation profile and the way into the timeline. At the bottom is the
version line, which reloads into an update.
-->
<script lang="ts">
  import { integer, km } from '../lib/numbers.ts';
  import { settings } from '../state/settings.svelte.ts';
  import { ride, canReload } from '../state/ride.svelte.ts';
  import { release, shouldReload, reloadLatest } from '../state/release.svelte.ts';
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
  const start = $derived(data?.settings?.start);
  // Use the date and clock in the plan's own offset, even when travelling.
  const date = $derived(
    start
      ? new Date(start.slice(0, 10)).toLocaleDateString('en-GB', {
          weekday: 'short',
          day: 'numeric',
          month: 'long',
          year: 'numeric',
          timeZone: 'UTC'
        }) +
          ' · ' +
          start.slice(11, 16)
      : ''
  );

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
    if (demo || opening || updating || !shouldReload(event) || !canReload()) return;
    updating = true;
    try {
      await reloadLatest();
    } finally {
      updating = false;
    }
  }
</script>

<main hidden={settings.guide} class="phone relative isolate flex w-full flex-col overflow-hidden">
  <input
    id="file"
    bind:this={picker}
    onchange={selectFile}
    type="file"
    accept=".gpx,application/gpx+xml"
    hidden
  />
  <div class="home-scroll flex flex-1 flex-col overflow-auto">
    <div class="home m-auto w-full max-w-[464px]">
      <header class="home-header flex flex-none gap-2.5 items-center">
        <img width="42" height="42" src="./apple-touch-icon.png" alt="" />
        <div>GPeeks <span>Companion</span></div>
        <button
          type="button"
          class="round gear ml-auto"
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
      <div
        hidden={!!data || demo}
        class="welcome flex px-3 py-9 flex-1 flex-col items-center justify-center text-center"
      >
        <div class="brand aspect-square overflow-hidden">
          <img class="block w-full" src="./apple-touch-icon.png" alt="" />
        </div>
        <h1>GPeeks<span>Companion</span></h1>
        <button
          id="open"
          type="button"
          onclick={chooseFile}
          disabled={opening || updating}
          class="primary flex items-center justify-center"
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
            <path d="M2 7V5a1 1 0 0 1 1-1h5l3 3h10a1 1 0 0 1 1 1v10a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2V7Zm0 2h20" />
          </svg>
          <span>{opening ? 'Opening…' : 'Open GPX'}</span>
        </button>
        {#if !data}<LocationButton />{/if}
      </div>

      <section id="dashboard" class="contents" aria-labelledby="ride-title" hidden={!data}>
        <article class="ride-card contents">
          <div id="map-slot" class="relative overflow-hidden rounded-t-[29px]">
            <h2 id="map-heading">Loaded GPX</h2>
          </div>
          <div class="ride-info flex-none rounded-b-[29px] bg-paper wrap-anywhere">
            <h1 id="ride-title" class="line-clamp-2">{data?.name || data?.filename}</h1>
            <div
              id="ride-date"
              class="mt-2 flex items-center gap-[7px] text-[15px] font-[465] text-muted"
              hidden={!start}
            >
              <svg
                width="17"
                height="17"
                viewBox="0 0 24 24"
                stroke="currentColor"
                stroke-linecap="round"
                stroke-linejoin="round"
                stroke-width="1.85"
                fill="none"
                aria-hidden="true"
              >
                <rect x="3" y="5" width="18" height="16" rx="3" /><path d="M7 3v4m10-4v4M3 10h18" />
              </svg>
              <time datetime={start}>{date}</time>
            </div>
            <div class="ride-stats mt-[21px] flex justify-between pt-[19px] text-[14px] font-[455] text-muted">
              <div><b id="distance">{km(data?.totalDistance ?? 0)}<small>{' km'}</small></b>Distance</div>
              <div>
                <b id="ascent"
                  >{#if data?.hasElevation}{integer(data.ascent)}<small>{' m'}</small>{:else}—{/if}</b
                >Ascent
              </div>
              <button
                id="ride-points"
                class="text-left"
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
                  aria-hidden="true"><path d="m9 6 6 6-6 6" /></svg
                >
              </button>
            </div>
            {#if data}<ElevationProfile ride={data} />{/if}
            <button
              id="timeline"
              onclick={openTimeline}
              type="button"
              class="primary flex items-center justify-center"
              aria-haspopup="dialog"
            >
              <svg
                width="19"
                height="23"
                viewBox="0 0 20 24"
                fill="none"
                stroke="currentColor"
                stroke-width="2"
                stroke-linecap="round"
                aria-hidden="true"
              >
                <circle cx="4" cy="4" r="2.3" /><circle cx="4" cy="20" r="2.3" /><path
                  d="M4 6.4v11.2M10 4h8m-8 16h8M10 12h5"
                />
              </svg>
              Open timeline
            </button>
          </div>
        </article>
        <button
          id="replace"
          type="button"
          class="flex items-center flex-none gap-2 text-[16px] font-[520] text-accent"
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
            aria-hidden="true"><path d="M3.5 7.5h17l-4.6-4.4m4.6 13.4h-17l4.6 4.4" /></svg
          >
          <span>{opening ? 'Opening…' : 'Replace GPX'}</span>
        </button>
      </section>
      <div
        id="storage"
        class="mx-auto mt-2 max-w-[310px] flex-none text-center text-[14px] text-caution"
        role="status"
        hidden={!ride.message}
        data-saved={ride.saved || undefined}
      >
        {ride.message}
      </div>
    </div>
  </div>
  <div
    id="release"
    class={['flex min-h-11 flex-none items-center justify-center gap-2.5 text-[14px] text-muted', { demo }]}
  >
    {#if demo}
      Simulator · Open timeline to play
    {:else}
      <button
        type="button"
        id="reload"
        class="flex items-center gap-1.5 select-none"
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
      <code id="revision" class="text-[12px] tracking-normal" title="Running version">{revision}</code>
    {/if}
  </div>
</main>

<style>
  .phone {
    container: phone / size;
    height: 100vh;
    height: 100dvh;
    padding: env(safe-area-inset-top) env(safe-area-inset-right) env(safe-area-inset-bottom)
      env(safe-area-inset-left);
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
      radial-gradient(ellipse at 68% 0, light-dark(#dbf7eb, #103f36), transparent 82%),
      radial-gradient(ellipse at 0 15%, light-dark(#e2f2ff, #142f45), transparent 78%);
  }
  .phone::after {
    background: url('/contours.svg') 53% 28% / cover no-repeat;
    filter: brightness(0) saturate(100%) invert(38%) sepia(32%) saturate(674%) hue-rotate(134deg);
    opacity: 0.55;
  }
  :global(:root[data-theme='dark']) .phone::after {
    filter: none;
    opacity: 0.4;
  }
  .brand {
    width: clamp(82px, 13svh, 108px);
    border-radius: 23%;
    margin-bottom: 21px;
    box-shadow:
      0 12px 24px -8px #005f643d,
      0 3px 7px #1226230a;
  }
  h1 {
    font-size: 37px;
    font-weight: 730;
    line-height: 1.05;
    letter-spacing: -0.052em;
  }
  h1 span {
    display: block;
    font-size: 21px;
    font-weight: 480;
    color: var(--muted);
    letter-spacing: -0.025em;
    margin-top: 5px;
  }
  #open {
    margin-top: clamp(38px, 8svh, 72px);
    box-shadow: 0 5px 15px #0067db1c;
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
    h1 {
      font-size: 26px;
    }
    h1 span {
      font-size: 16px;
    }
    #open {
      margin-top: 22px;
    }
  }
  .home {
    padding: 18px clamp(14px, 4.7vw, 22px);
  }
  .home-header {
    margin: 0 3px clamp(26px, 4.5svh, 42px);
    font-size: 21px;
    font-weight: 740;
    letter-spacing: -0.048em;
  }
  .home-header img {
    border-radius: 23%;
    box-shadow: 0 2px 6px #14334b21;
  }
  .home-header span {
    font-size: 19px;
    font-weight: 490;
    letter-spacing: -0.038em;
    color: var(--muted);
  }
  .gear {
    background: light-dark(#ffffffbb, #283035cc);
    box-shadow:
      inset 0 0 0 1px #80808020,
      0 1px 5px #14272009;
    backdrop-filter: blur(16px);
  }
  .home:has(#dashboard[hidden]) .home-header {
    position: absolute;
    top: calc(env(safe-area-inset-top) + 16px);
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
    display: flex;
    flex-direction: column;
    min-height: 0;
    container-type: inline-size;
  }
  .ride-card #map-slot {
    flex: 0 1 42cqw;
    min-height: min(106px, 18cqh);
  }
  .ride-info {
    box-shadow:
      0 14px 36px -14px #183a5b25,
      0 2px 7px #173a580a,
      0 0 0 1px #8189931a;
    padding: 21px 21px 20px;
  }
  #ride-title {
    font-size: clamp(28px, 8.2vw, 34px);
    line-height: 1.09;
    letter-spacing: -0.045em;
    font-weight: 735;
  }
  .ride-stats {
    border-top: 1px solid var(--line);
  }
  .ride-stats > * + * {
    padding-left: clamp(10px, 4vw, 22px);
    border-left: 1px solid var(--line);
  }
  .ride-stats b {
    display: block;
    line-height: 1.16;
    font-weight: 680;
    letter-spacing: -0.04em;
    font-size: clamp(22px, 6.45vw, 28px);
    margin-bottom: 3px;
    color: var(--ink);
  }
  .ride-stats small {
    font-size: 16px;
    font-weight: 550;
    letter-spacing: -0.03em;
  }
  #ride-points {
    font-weight: inherit;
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
  #timeline {
    margin-top: 22px;
    min-height: 53px;
    border-radius: 17px;
    font-size: 17px;
    box-shadow: 0 4px 8px #0467de12;
  }
  #release {
    margin-bottom: max(0px, 8px - env(safe-area-inset-bottom));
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
    font-size: 1.0625rem;
  }
  @container phone (max-height: 780px) {
    .home {
      padding-block: 12px;
    }
    .home-header {
      margin-bottom: 26px;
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
    .home-header {
      margin-bottom: 22px;
    }
    .ride-info {
      padding-block: 13px;
    }
    #ride-title {
      font-size: clamp(26px, 7.6vw, 30px);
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
      margin-bottom: 18px;
      font-size: 18px;
    }
    .home-header span {
      font-size: 16px;
    }
    .ride-info {
      padding: 13px 16px;
    }
    #ride-date {
      font-size: 14px;
      margin-top: 5px;
    }
    #timeline {
      min-height: 46px;
      margin-top: 16px;
    }
  }
  @media (max-width: 359px) {
    .ride-stats {
      font-size: 12px;
    }
    .ride-stats small {
      font-size: 14px;
    }
    .ride-stats > * + * {
      padding-left: 10px;
    }
  }
  @container phone (max-height: 540px) {
    .ride-card #map-slot {
      min-height: 82px;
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
  }
  #map-heading {
    position: absolute;
    top: 12px;
    left: 17px;
    color: white;
    font-size: 16px;
    font-weight: 650;
    text-shadow: 0 1px 3px #0006;
    pointer-events: none;
  }
  #map-slot:has(:global(#apple-map:not([hidden]))) #map-heading {
    color: var(--ink);
    text-shadow:
      0 0 3px var(--paper),
      0 0 6px var(--paper);
  }
  @media (max-width: 359px) {
    #map-heading {
      top: 9px;
      left: 14px;
      font-size: 15px;
    }
  }
  #replace {
    margin: clamp(16px, 3cqh, 26px) auto 0;
  }
</style>
