<!--
@component
The button that shows the state of location and opens the access dialog.
-->
<script lang="ts">
  import { gpsUI, showAccess } from '../state/location.svelte.ts';
</script>

<button
  type="button"
  class="location"
  id="location"
  data-state={gpsUI.state}
  onclick={showAccess}
  aria-haspopup="dialog"
>
  <svg
    width="20"
    height="20"
    viewBox="0 0 24 24"
    fill="currentColor"
    aria-hidden="true"
  >
    <path d="M2 11 22 2 13 22l-2-9z" />
  </svg>
  <span aria-live="polite">{gpsUI.label}</span>
</button>

<style>
  .location {
    display: flex;
    gap: 0.375rem;
    align-items: center;
    margin-top: 9px;
    font-size: var(--text-sm);
    font-weight: 490;
    color: var(--blue);
  }
  .location svg {
    width: 16px;
    height: 16px;
  }
  [data-state='granted'] {
    color: var(--green);
  }
  [data-state='denied'],
  [data-state='unavailable'] {
    color: var(--orange);
  }
  [data-state='checking'] {
    color: var(--muted);
  }
  :global(#preferences) .location {
    font-size: inherit;
  }
</style>
