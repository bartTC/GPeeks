import route from '../../../../Screenshots/en/zugspitze-route.png';
import huts from '../../../../Screenshots/en/zugspitze-huts.png';
import overnight from '../../../../Screenshots/en/zugspitze-overnight.png';
import lunch from '../../../../Screenshots/en/zugspitze-lunch.png';
import report from './zugspitze-in-two-days.pdf?url';
import * as transcript from './zugspitze_plan.md';

export const zugspitze = {
	label: 'Zugspitze hike',
	title: 'Claude Desktop',
	transcript,
	media: {
		route: {
			image: route,
			alt: 'The 21.9 km route from Garmisch through the Reintal to the Zugspitze, with most of the climbing near the end.',
		},
		huts: {
			image: huts,
			alt: 'Four huts marked along the route. The first stage ends at the Reintalangerhütte, 14.5 km from the start.',
		},
		overnight: {
			image: overnight,
			alt: 'A 09:00 start on Saturday and a night at the Reintalangerhütte put the group at the summit at 12:20 on Sunday.',
		},
		lunch: {
			image: lunch,
			alt: 'An hour for lunch at the Bockhütte moves arrival at the Reintalangerhütte to 15:45. The summit time stays at 12:20.',
		},
		pdf: {
			file: {
				href: report,
				filename: 'Zugspitze in two days.pdf',
				detail: 'Print version · 4 pages',
			},
		},
	},
};
