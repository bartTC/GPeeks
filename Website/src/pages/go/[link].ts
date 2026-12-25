import type { APIRoute } from 'astro';
import { localRedirects } from '../../local-redirects';

// Only the development server needs routes here. Cloudflare serves
// the production redirects directly from the same file.
export function getStaticPaths() {
	if (!import.meta.env.DEV) return [];
	return Array.from(localRedirects('public/_redirects'), ([from, to]) => ({
		params: { link: from.slice('/go/'.length) },
		props: { to },
	}));
}

export const GET: APIRoute<{ to: string }> = ({ redirect, props }) =>
	redirect(props.to, 302);
