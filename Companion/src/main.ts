/** Mount the same app for the device and simulator builds. Vite selects the runtime. */
import { mount } from 'svelte';
import App from './App.svelte';

const target = document.body;
if (
  import.meta.env.MODE === 'demo' &&
  new URLSearchParams(location.search).has('fonts')
) {
  const { default: FontPreview } =
    await import('./simulator/FontPreview.svelte');
  mount(FontPreview, { target });
} else {
  mount(App, { target });
}
