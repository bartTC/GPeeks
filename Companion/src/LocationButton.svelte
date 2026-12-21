<script lang="ts">
  import { gpsUI } from './settings.svelte.ts';
  import { showAccess } from './location.js';
</script>

<button
  type="button"
  class="location flex items-center"
  id="location"
  data-state={gpsUI.state}
  onclick={showAccess}
  aria-haspopup="dialog"
>
  <svg width="20" height="20" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"
    ><path d="M2 11 22 2 13 22l-2-9z" /></svg
  >
  <span aria-live="polite">{gpsUI.label}</span>
</button>
