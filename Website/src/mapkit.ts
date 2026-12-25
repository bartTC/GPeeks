import { existsSync, readFileSync } from 'node:fs';
import { parseEnv } from 'node:util';

/** Only the website's public MapKit JS token belongs in the rendered pages.
 * Reread the local file on reload when working on the development server. */
export function websiteMapsToken() {
	if (import.meta.env.DEV) {
		const file = new URL('../.env.local', import.meta.url);
		if (existsSync(file))
			return parseEnv(readFileSync(file, 'utf8')).GPEEKS_MAPKIT_TOKEN?.trim();
	}
	return import.meta.env.GPEEKS_MAPKIT_TOKEN?.trim();
}
