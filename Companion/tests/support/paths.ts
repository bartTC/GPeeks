// Where the Companion, its test releases and the shared GPX fixtures live.
import { fileURLToPath } from 'node:url';
import path from 'node:path';

export const APP = fileURLToPath(new URL('../..', import.meta.url));
export const ROOT = path.dirname(APP);
export const FIXTURES = path.join(ROOT, 'Fixtures');
