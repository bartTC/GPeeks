/** Mount the font controls. The simulator runs unchanged in their iframe. */
import { mount } from 'svelte';
import FontPreview from './FontPreview.svelte';

mount(FontPreview, { target: document.body });
