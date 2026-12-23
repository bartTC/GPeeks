/** Mount the same app for the device and simulator builds. Vite selects the runtime. */
import { mount } from 'svelte';
import App from './App.svelte';

mount(App, { target: document.body });
