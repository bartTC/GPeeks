<script lang="ts">
  import { integer, speedText } from './numbers.js';
  import { duration } from './map.js';
  import NumberWheel from './NumberWheel.svelte';

  type Timing = { elapsed: number; arrival: number | null };
  type Forecast = { next: Timing; finish: Timing & { stops: number }; wait: number };
  type Context = {
    project: (speed?: number) => Forecast | null;
    time: (seconds: number) => string;
    apply: (speed: number) => void;
  };

  let sheet: HTMLDialogElement;
  let context = $state.raw<Context>();
  let whole = $state(0);
  let tenths = $state(0);
  const speed = $derived(whole + tenths / 10);
  const result = $derived(speed ? context?.project(speed) : null);
  const before = $derived(context?.project());
  const delta = $derived(
    result && before ? Math.round((result.finish.elapsed - before.finish.elapsed) / 60) : 0
  );

  export function open(current: number, options: Context) {
    const initial = Math.min(99.5, Math.max(0.5, Math.round((current || 25) * 2) / 2));
    whole = Math.floor(initial);
    tenths = (initial % 1) * 10;
    context = options;
    sheet.showModal();
  }

  function show(row: Timing) {
    return row.arrival == null ? duration(row.elapsed) : context?.time(row.arrival);
  }
  function submit(event: SubmitEvent) {
    event.preventDefault();
    if (!result) return;
    sheet.close();
    context?.apply(speed);
  }
</script>

<dialog
  id="speed-sheet"
  aria-labelledby="speed-heading"
  bind:this={sheet}
  onclose={() => (context = undefined)}
>
  <header>
    <h2 id="speed-heading">Average speed</h2>
    <button class="round" aria-label="Close speed" onclick={() => sheet.close()}>✕</button>
  </header>
  <form class="sheet" onsubmit={submit}>
    <p>Use the moving average from your bike computer.</p>
    <div class="speed-picker">
      <NumberWheel id="speed-whole" label="Whole km/h" max={99} bind:value={whole} />
      <span id="speed-decimal" aria-hidden="true">{speedText(1.5).slice(1, -1)}</span>
      <NumberWheel id="speed-tenths" label="Tenths" max={5} step={5} bind:value={tenths} />
      <span class="speed-unit" aria-hidden="true">km/h</span>
    </div>
    <output aria-atomic="true">
      {#if result}
        <span id="speed-forecast">
          <span>Next waypoint <b id="speed-next">{show(result.next)}</b></span>
          <span>Planned stops <b id="speed-stops">{duration(result.finish.stops + result.wait)}</b></span>
          <span>Finish <b id="speed-finish">{show(result.finish)}</b></span>
          <span id="speed-delta"
            >{delta ? integer(Math.abs(delta)) + ' min ' + (delta > 0 ? 'later' : 'earlier') : ''}</span
          >
        </span>
      {:else}
        <span id="speed-error">Choose at least {speedText(0.5)} km/h.</span>
      {/if}
    </output>
    <button type="submit" class="primary" disabled={!result}>Apply from here</button>
  </form>
</dialog>
