import type { APIRoute } from 'astro';
import { contoursSVG } from '../contours';

// The picture of the contour lines, made once when the site is built. A dark band has it as
// its background (DarkBand.astro).
export const GET: APIRoute = () =>
	new Response(contoursSVG(2880, 1600), {
		headers: { 'Content-Type': 'image/svg+xml' },
	});
