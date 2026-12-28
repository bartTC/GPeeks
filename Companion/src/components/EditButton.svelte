<!--
@component
The shared pencil in the waypoint and notes headers.
-->
<script lang="ts">
  let { label, open }: { label: string; open: () => void } = $props();
</script>

<button
  type="button"
  class="round edit-properties"
  aria-label={label}
  title={label}
  onclick={open}
>
  <svg
    width="20"
    height="20"
    viewBox="0 0 24 24"
    fill="none"
    stroke="currentColor"
    stroke-width="1.9"
    stroke-linecap="round"
    stroke-linejoin="round"
    aria-hidden="true"
  >
    <path
      d="M4 20l4.7-1 11-11a2.1 2.1 0 0 0 0-3l-.7-.7a2.1 2.1 0 0 0-3 0l-11 11zM14 6.3l3.7 3.7"
    />
  </svg>
</button>

<style>
  .edit-properties {
    background: none;
    color: var(--muted);
  }
</style>
