import { once } from 'node:events';
import { access } from 'node:fs/promises';
import { createServer } from 'node:http';
import sirv from 'sirv';
import { localRedirects } from '../../src/local-redirects.ts';
import type { TestProject } from 'vitest/node';

declare module 'vitest' {
	interface ProvidedContext {
		siteURL: string;
	}
}

// Serve a single static build on a free port, or use an existing development server.
export default async function setup(project: TestProject) {
	if (process.env.SITE_URL) {
		project.provide('siteURL', new URL(process.env.SITE_URL).origin);
		return;
	}
	await access('dist/index.html');
	const serve = sirv('dist');
	const redirects = localRedirects('dist/_redirects');
	const server = createServer((req, res) => {
		const location = redirects.get(req.url?.split('?')[0] ?? '');
		if (!location) return serve(req, res);
		res.writeHead(302, { Location: location });
		res.end();
	});
	server.listen(0, '127.0.0.1');
	await once(server, 'listening');
	const address = server.address();
	if (!address || typeof address === 'string')
		throw Error('Missing test server address');
	project.provide('siteURL', 'http://127.0.0.1:' + address.port);
	return async () => {
		await server[Symbol.asyncDispose]();
	};
}
