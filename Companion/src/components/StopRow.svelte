<!--
@component
One stop in the waypoint list or break preview. Show the previous arrival
alongside the proposed one when a break changes it.
-->
<script module lang="ts">
  /** Render the day offset as a superscript in both the row and the break editor. */
  export { stampText };
</script>

<script lang="ts">
  let {
    name,
    first = false,
    value,
    current,
    cutoff,
    margin,
    urgency,
    onselect
  }: {
    name: string;
    first?: boolean;
    value?: string;
    current?: string;
    cutoff?: string;
    margin?: string;
    urgency?: string;
    onselect?: () => void;
  } = $props();
</script>

{#snippet stampText(text: string)}
  {#each text.split(/ (?=[+-]\d+$)/) as part, index}
    {#if index}<sup>{part}</sup>{:else}{part}{/if}
  {/each}
{/snippet}

<div class={['stop', { first, interactive: !!onselect }]}>
  {#if onselect}
    <button
      class="pin"
      type="button"
      aria-label={name}
      onclick={onselect}
    ></button>
  {/if}
  <div class="arrival">
    <b class="name" title={name}>{name}</b>
    {#if value}
      <span class="pair">
        {#if current}<span class="current">{@render stampText(current)}</span>
          <svg width="18" height="18" viewBox="0 0 24 24" aria-hidden="true">
            <path d="M3 12h17m-6-6 6 6-6 6" />
          </svg>{/if}
        <b class="proposed">{@render stampText(value)}</b>
      </span>
    {/if}
  </div>
  {#if cutoff}
    <div class="deadline">
      <span>Cut-off {@render stampText(cutoff)}</span>
      {#if margin}<strong class={urgency}>{margin}</strong>{/if}
    </div>
  {/if}
</div>

<style>
  .stop {
    padding: 9px 0 8px 22px;
    position: relative;
  }
  .stop::after {
    pointer-events: none;
    content: '';
    position: absolute;
    top: 13px;
    left: 0;
    width: 8px;
    height: 8px;
    border-radius: 50%;
    border: 2px solid var(--blue);
    background: var(--paper);
  }
  .stop.first::after {
    background: var(--blue);
  }
  .arrival,
  .deadline {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: 8px;
  }
  .name {
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
  .pair {
    display: flex;
    align-items: center;
    gap: 6px;
    flex: none;
    white-space: nowrap;
    color: var(--muted);
    font-weight: 500;
  }
  b {
    font-weight: 655;
    letter-spacing: -0.024em;
  }
  .proposed {
    color: var(--ink);
  }
  .first .arrival {
    font-size: var(--text-lg);
  }
  .first .proposed {
    color: var(--blue);
  }
  sup {
    font-size: var(--text-xs);
    line-height: 0;
    margin-left: 1px;
  }
  .deadline {
    margin-top: 3px;
    color: var(--muted);
    font-weight: 500;
    font-size: var(--text-xs);
  }
  .deadline strong {
    color: var(--green);
    font-weight: 640;
    font-size: var(--text-sm);
  }
  .deadline .tight {
    color: var(--orange);
  }
  .deadline .late {
    color: var(--destructive);
  }
  @media (max-width: 368px) {
    .pair {
      gap: 4px;
    }
  }

  .interactive {
    min-height: 46px;
    padding-left: 26px;
    padding-bottom: 12px;
  }
  .pin {
    position: absolute;
    top: -3px;
    left: -16px;
    width: 44px;
    height: 44px;
    border-radius: 50%;
  }
  .interactive .arrival {
    align-items: baseline;
  }
  .interactive .name {
    white-space: normal;
    overflow-wrap: anywhere;
  }
  @media (max-height: 793px) {
    .stop:not(.interactive) {
      padding-bottom: 4px;
    }
  }
</style>
