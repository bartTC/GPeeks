// Cloudflare applies _redirects in production. Follow the same internal
// short links in Astro development and in tests of the static build.
import { readFileSync } from 'node:fs';

export function localRedirects(file: string) {
	const targets = new Map<string, string>();
	for (const line of readFileSync(file, 'utf8').split(/\r?\n/)) {
		const [from, to, status] = line.trim().split(/\s+/);
		if (from.startsWith('/go/') && /^\/[^/]/.test(to) && status === '302')
			targets.set(from, to);
	}
	return targets;
}
