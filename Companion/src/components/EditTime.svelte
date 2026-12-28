<!--
@component
An optional route clock. A missing time is different from a partially entered one.
-->
<script lang="ts">
  import { untrack } from 'svelte';
  import { editedTime, wallTime } from '../lib/edits.ts';

  let {
    label,
    original,
    reference,
    suggested,
    invalid,
    value = $bindable()
  }: {
    label: string;
    original?: string | null;
    reference?: string | null;
    suggested: number;
    invalid?: string | null;
    value: string | null | undefined;
  } = $props();

  const initial = untrack(() =>
    wallTime(original ? Date.parse(original) / 1000 : suggested, reference)
  );
  let date = $state(initial.slice(0, 10));
  let time = $state(initial.slice(11));
  let enabled = $state(untrack(() => !!original));
  let cleared = $state(false);
  let timeInput = $state<HTMLInputElement>();
  function update() {
    value = enabled ? editedTime(date + 'T' + time, original, reference) : null;
    timeInput?.setCustomValidity(
      value === undefined ? 'Choose a valid date and time.' : ''
    );
  }
</script>

<div class="field">
  {#if enabled}
    <span>{label}</span>
    <div class="inputs">
      <input
        type="date"
        aria-label={label === 'Start time' ? 'Start date' : label + ' date'}
        required
        min="0001-01-01"
        max="9999-12-31"
        value={date}
        oninput={(event) => {
          date = event.currentTarget.value;
          update();
        }}
      />
      <input
        type="time"
        bind:this={timeInput}
        aria-label={label === 'Start time' ? label : label + ' time'}
        required
        value={time}
        oninput={(event) => {
          time = event.currentTarget.value;
          update();
        }}
      />
      <button
        type="button"
        class="round"
        aria-label={'Remove ' + label.toLowerCase()}
        onclick={() => {
          enabled = false;
          cleared = true;
          update();
        }}
      >
        <svg
          width="18"
          height="18"
          viewBox="0 0 24 24"
          fill="none"
          stroke="currentColor"
          stroke-width="2"
          stroke-linecap="round"
          aria-hidden="true"
        >
          <path d="M6 6l12 12M6 18 18 6" />
        </svg>
      </button>
    </div>
  {:else}
    {#if invalid && !cleared}<p
        >Invalid {label.toLowerCase()} · {invalid}</p
      >{/if}
    <button
      type="button"
      class="add"
      onclick={() => {
        if (!date) date = initial.slice(0, 10);
        if (!time) time = initial.slice(11);
        enabled = true;
        update();
      }}
    >
      <svg
        width="18"
        height="18"
        viewBox="0 0 24 24"
        fill="none"
        stroke="currentColor"
        stroke-width="2"
        stroke-linecap="round"
        aria-hidden="true"
      >
        <path d="M5 12h14M12 5v14" />
      </svg>
      Set {label.toLowerCase()}
    </button>
  {/if}
</div>

<style>
  .field:not(:first-child) {
    border-top: 1px solid var(--line);
    padding-block: 12px 2px;
  }
  span,
  p {
    color: var(--muted);
    font-size: var(--text-sm);
    font-weight: 550;
  }
  .inputs,
  .add {
    display: flex;
    align-items: center;
    gap: 6px;
    flex-wrap: wrap;
  }
  .inputs {
    margin-top: 5px;
  }
  .add {
    color: var(--blue);
  }
  input {
    min-width: 0;
    flex: 1 1 7.6rem;
    padding-inline: 5px;
    text-align: center;
  }
  input[type='time'] {
    flex: 1 1 6rem;
  }
  .round {
    color: var(--muted);
  }
</style>
