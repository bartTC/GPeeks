<!-- @component The route timeline symbol shared by the dashboard and the full-screen map. -->
<script lang="ts">
  let { size = 23 }: { size?: number } = $props();
</script>

<svg
  width={Math.round((size * 20) / 24)}
  height={size}
  viewBox="0 0 20 24"
  fill="none"
  stroke="currentColor"
  stroke-width="2"
  stroke-linecap="round"
  aria-hidden="true"
>
  <circle cx="4" cy="4" r="2.3" />
  <circle cx="4" cy="20" r="2.3" />
  <path d="M4 6.4v11.2M10 4h8m-8 16h8M10 12h5" />
</svg>
