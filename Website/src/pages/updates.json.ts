import type { APIRoute } from 'astro';
import { published } from '../published';

// Null is an unavailable check. Never claim the installed version is current.
export const GET: APIRoute = async () =>
	Response.json((await published)[0]?.update ?? null);
