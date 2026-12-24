import type { ImageMetadata } from 'astro';
import { getImage } from 'astro:assets';
import icon from './assets/app-icon.png';
import { languages, product, requirement, sections } from './site';
import { card, cards, type Card } from './social';

type Article = { title: string; description: string };
export type Page = 'home' | keyof typeof sections | Article;

// The screenshots of the app are those of the shared pictures (social.ts), by their path.
const screenshots = import.meta.glob<ImageMetadata>(
	'../../Screenshots/en/**/*.png',
	{ import: 'default' },
);

async function screenshot(name: Card, home: URL) {
	const path = `../../${cards[name].picture}`;
	const original = await screenshots[path]?.();
	if (!original) throw new Error(`No screenshot at ${cards[name].picture}`);
	const image = await getImage({ src: original, width: 1600, format: 'webp' });
	return {
		'@type': 'ImageObject',
		contentUrl: new URL(image.src, home).href,
		width: image.attributes.width,
		height: image.attributes.height,
		caption: cards[name].alt,
	};
}

// Use the same identifiers when a page refers to the website or the app.
export async function metadata(page: Page, canonical: URL) {
	const home = new URL(import.meta.env.BASE_URL, canonical);
	const siteID = new URL('#website', home).href;
	const appID = new URL('#app', home).href;
	const image = new URL(icon.src, canonical).href;
	const article = typeof page === 'object';
	// An article shares the picture of the documentation.
	const preview: Card = article ? 'docs' : page;
	const previewImage = new URL(`social/${preview}.jpg`, home).href;
	const details = article ? page : page === 'home' ? product : sections[page];
	const name = 'title' in details ? details.title : product.name;
	const title =
		page === 'home' || page === 'companion'
			? name
			: `${name} · ${product.name}`;
	const { description } = details;
	if (!name?.trim() || !description?.trim())
		throw new Error(`Missing metadata for ${canonical}`);

	// Where the page is in the site, as a search result may show it above the title.
	const trail = [
		[product.name, home.href],
		...(article ? [[sections.docs.title, new URL('docs/', home).href]] : []),
		[name, canonical.href],
	];
	const breadcrumb = {
		'@type': 'BreadcrumbList',
		itemListElement: trail.map(([name, item], index) => ({
			'@type': 'ListItem',
			position: index + 1,
			name,
			item,
		})),
	};

	const graph =
		page === 'home'
			? [
					{
						'@type': 'WebSite',
						'@id': siteID,
						name,
						url: home.href,
						description,
						mainEntity: { '@id': appID },
					},
					{
						'@type': 'SoftwareApplication',
						'@id': appID,
						name,
						description,
						url: home.href,
						image,
						operatingSystem: requirement,
						applicationCategory: product.category,
						isAccessibleForFree: product.isFree,
						...(product.isFree && {
							offers: { '@type': 'Offer', price: '0', priceCurrency: 'EUR' },
						}),
						inLanguage: languages,
						featureList: new URL('features/', home).href,
						screenshot: await Promise.all(
							(Object.keys(cards) as Card[]).map((name) =>
								screenshot(name, home),
							),
						),
						sameAs: product.repository,
					},
				]
			: [
					{
						'@type': article
							? 'TechArticle'
							: page === 'docs'
								? 'CollectionPage'
								: 'WebPage',
						url: canonical.href,
						name,
						description,
						...(article && { headline: name }),
						isPartOf: { '@id': siteID },
						about: { '@id': appID },
						breadcrumb,
					},
				];

	return {
		title,
		description,
		openGraph: {
			'og:title': title,
			'og:description': description,
			'og:type': article ? 'article' : 'website',
			'og:url': canonical.href,
			'og:site_name': product.name,
			'og:image': previewImage,
			'og:image:type': 'image/jpeg',
			'og:image:width': String(card.width),
			'og:image:height': String(card.height),
			'og:image:alt': cards[preview].alt,
		},
		// Article text may contain literal HTML, including a closing script tag.
		jsonLD: JSON.stringify({
			'@context': 'https://schema.org',
			'@graph': graph,
		}).replaceAll('<', '\\u003c'),
	};
}
