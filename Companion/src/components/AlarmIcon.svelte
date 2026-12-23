<!-- @component The decorative alarm symbol. The surrounding button supplies its accessible name. -->
<script lang="ts">
  let { size = 24 }: { size?: number } = $props();
</script>

<svg
  width={size}
  height={size}
  viewBox="0 0 24 24"
  fill="none"
  stroke="currentColor"
  stroke-width="2"
  stroke-linecap="round"
  stroke-linejoin="round"
  aria-hidden="true"
>
  <circle cx="12" cy="13" r="8" />
  <path d="M12 9v4l3 2M2 6l4-4m12 0 4 4M6 19l-2 2m14-2 2 2" />
</svg>
