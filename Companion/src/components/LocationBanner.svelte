<!--
@component
The banner over the timeline that says why there is no live position and
what to do, with a button where the rider can act.
-->
<script lang="ts">
  import { gpsUI, retryLocation } from '../state/location.svelte.ts';
</script>

<div
  id="gps-notice"
  class="flex flex-none items-center gap-2.5 py-2 pr-3 pl-4"
  hidden={!gpsUI.notice}
  data-state={gpsUI.notice?.state}
>
  <svg
    aria-hidden="true"
    width="22"
    height="22"
    viewBox="0 0 24 24"
    fill="none"
    stroke="currentColor"
    stroke-width="2"
    stroke-linecap="round"
  >
    <path d="M10.3 4a2 2 0 0 1 3.4 0l8 14a2 2 0 0 1-1.7 3H4a2 2 0 0 1-1.7-3Z" />
    <path d="M12 9v4.5M12 17v.1" />
  </svg>
  <div class="flex-1 leading-tight" role="status" aria-atomic="true">
    <strong class="text-[15px] font-[690]">{gpsUI.notice?.title}</strong><span class="mt-0.5 block text-[13px]"
      >{gpsUI.notice?.hint}</span
    >
  </div>
  <button
    class="rounded-[14px] px-3.5 text-[14px] font-[650]"
    type="button"
    hidden={!gpsUI.notice?.label}
    onclick={retryLocation}>{gpsUI.notice?.label}</button
  >
</div>

<style>
  #gps-notice {
    color: light-dark(#752900, #ffbd7d);
    background:
      repeating-linear-gradient(-55deg, transparent 0 8px, #f6841217 8px 11px), light-dark(#ffead2, #402514);
    border-block: 1px solid light-dark(#ecb678, #865229);
  }
  #gps-notice button {
    background: light-dark(#913800, #ffb56a);
    color: light-dark(white, #3c1b02);
  }
  #gps-notice[data-state='waiting'] {
    background: var(--wash);
    color: var(--muted);
    border-color: var(--line);
  }
  #gps-notice[data-state='waiting'] svg {
    display: none;
  }
</style>
