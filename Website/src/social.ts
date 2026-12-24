// The picture a link to the site shows where it is shared (a message, a post, a chat): one for
// each kind of page, made when the site is built from a picture of the app on the contour lines
// of the dark bands, with the icon of the app beside it. It has no text: every place that shows
// the picture shows the title of the page beside it, and text drawn here would need a font that
// the build server does not have.
import { resolve } from 'node:path';
import sharp from 'sharp';
import { contoursSVG } from './contours';

// The size Open Graph and X ask for in a large preview.
export const card = { width: 1200, height: 630 };

// A picture is a path in the repository, read from Website/, where the site is built.
export const cards = {
	home: {
		picture: 'Screenshots/en/home.png',
		alt: 'The 306 km MSR route in GPeeks, with seven rest stops on the map and the elevation profile.',
	},
	features: {
		picture: 'Screenshots/en/day-and-night.png',
		alt: 'A hike to the Zugspitze in GPeeks, with the time at each stop and the night on the elevation profile.',
	},
	companion: {
		picture: 'Screenshots/en/cut-offs.png',
		alt: 'The MSR route and the cut-offs at its seven rest stops in GPeeks on the Mac.',
	},
	mcp: {
		picture: 'Screenshots/en/agent-after.png',
		alt: 'Four supermarkets along the MSR route, added as waypoints in GPeeks by an AI assistant.',
	},
	download: {
		picture: 'Screenshots/en/waypoints.png',
		alt: 'Waypoints along a route in GPeeks.',
	},
	docs: {
		picture: 'Screenshots/en/mountain-quest/climbs.png',
		alt: 'The climbs of a route in GPeeks, numbered and coloured by gradient on the map and the elevation profile.',
	},
} as const;

export type Card = keyof typeof cards;

const ink = '#151314';
const icon = { left: 72, size: 176 };
const picture = { left: 330, top: 64, width: card.width - 330 };

export async function renderCard(name: Card): Promise<Buffer> {
	// The window runs off the bottom and the right of the card, as the picture on the home page runs
	// into the band below it; one that is less tall is cut on the right instead.
	const window = await sharp(resolve('..', cards[name].picture))
		.resize({
			width: picture.width,
			height: card.height - picture.top,
			fit: 'cover',
			position: sharp.gravity.northwest,
		})
		.toBuffer();
	const appIcon = await sharp(resolve('src/assets/app-icon.png'))
		.resize({ width: icon.size })
		.toBuffer();
	return sharp({ create: { ...card, channels: 3, background: ink } })
		.composite([
			{ input: Buffer.from(contoursSVG(card.width, card.height)) },
			{
				input: appIcon,
				left: icon.left,
				top: Math.round((card.height - icon.size) / 2),
			},
			{ input: window, left: picture.left, top: picture.top },
		])
		.jpeg({ quality: 82, mozjpeg: true })
		.toBuffer();
}
