/** Mount the font controls. The simulator runs unchanged in their iframe. */
import { mount } from 'svelte';

// The sliders take their defaults from the style sheet as soon as
// fontLabels.ts is imported. The built page names this script before its
// style sheets, so import the controls only after the page has loaded them.
if (document.readyState !== 'complete')
  await new Promise((resolve) =>
    addEventListener('load', resolve, { once: true })
  );
const { default: FontPreview } = await import('./FontPreview.svelte');
mount(FontPreview, { target: document.body });
