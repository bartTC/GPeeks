import type { APIRoute } from 'astro';
import { cards, renderCard, type Card } from '../../social';

// The pictures a shared link shows (social.ts), made once when the site is built.
export function getStaticPaths() {
	return Object.keys(cards).map((card) => ({ params: { card } }));
}

export const GET: APIRoute = async ({ params }) =>
	new Response(new Uint8Array(await renderCard(params.card as Card)), {
		headers: { 'Content-Type': 'image/jpeg' },
	});
