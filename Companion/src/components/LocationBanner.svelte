<!--
@component
The banner over the timeline that says why there is no live position and
what to do, with a button where the rider can act.
-->
<script lang="ts">
  import { gpsUI, retryLocation } from '../state/location.svelte.ts';
</script>

<div id="gps-notice" hidden={!gpsUI.notice} data-state={gpsUI.notice?.state}>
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
  <div class="notice-text" role="status" aria-atomic="true">
    <strong>{gpsUI.notice?.title}</strong><span>{gpsUI.notice?.hint}</span>
  </div>
  <button type="button" hidden={!gpsUI.notice?.label} onclick={retryLocation}>{
    gpsUI.notice?.label
  }</button>
</div>

<style>
  #gps-notice {
    display: flex;
    flex: none;
    align-items: center;
    gap: 0.625rem;
    padding-block: 0.5rem;
    padding-right: 0.75rem;
    padding-left: 1rem;
    color: light-dark(#752900, #ffbd7d);
    background:
      repeating-linear-gradient(-55deg, transparent 0 8px, #f6841217 8px 11px),
      light-dark(#ffead2, #402514);
    border-block: 1px solid light-dark(#ecb678, #865229);
  }
  .notice-text {
    flex: 1;
    line-height: 1.25;
  }
  .notice-text strong {
    font-size: var(--text-base);
    font-weight: 690;
  }
  .notice-text span {
    display: block;
    margin-top: 0.125rem;
    font-size: var(--text-xs);
  }
  #gps-notice button {
    border-radius: 14px;
    padding-inline: 0.875rem;
    font-size: var(--text-sm);
    font-weight: 650;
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
