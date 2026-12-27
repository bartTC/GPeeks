import {
	existsSync,
	globSync,
	lstatSync,
	readFileSync,
	statSync,
} from 'node:fs';
import { load } from 'cheerio';
import sharp from 'sharp';
import { test, expect } from 'vitest';
import product from '../../../Product.json';

const site = new URL('/', product.website).href;
const read = (path: string) => readFileSync(path, 'utf8');
const plist = load(read('../Info.plist'), { xml: true });
const setting = (key: string) =>
	plist('dict > key')
		.filter((_, el) => plist(el).text() === key)
		.next('string')
		.text();
// The in-app release notes have no site navigation or social metadata.
const indices = globSync('**/index.html', { cwd: 'dist' })
	.filter((path) => path !== 'release-notes/index.html')
	.sort();
const pages = indices
	.filter(
		(path) =>
			![
				'styleguide/index.html',
				'legal-notice/index.html',
				'ride-demo/index.html',
			].includes(path),
	)
	.map((path) => ({
		path,
		url: new URL(path.slice(0, -'index.html'.length), site).href,
	}));

function locations(path: string) {
	const xml = load(read('dist/' + path), { xml: true });
	return xml('loc')
		.toArray()
		.map((node) => xml(node).text());
}

test('robots and the sitemap include exactly the public pages', () => {
	expect(indices).not.toContain('docs/agents/index.html');
	expect(setting('CFBundleDisplayName')).toBe(product.name);
	expect(read('dist/robots.txt')).toContain(
		'Sitemap: ' + site + 'sitemap-index.xml',
	);
	const urls = locations('sitemap-index.xml').flatMap((url) => {
		expect(url.startsWith(site)).toBe(true);
		return locations(url.slice(site.length));
	});
	expect(pages.map((page) => page.url)).toContain(site);
	expect(urls.sort()).toEqual(pages.map((page) => page.url).sort());
});

test('the simulator cannot be installed and private pages stay out of search results', () => {
	const demo = load(read('dist/ride-demo/index.html'));
	expect(existsSync('dist/ride-demo/sw.js')).toBe(false);
	expect(demo('meta[name=robots]').attr('content')).toBe('noindex');
	expect(demo('link[rel=manifest]')).toHaveLength(0);
	expect(indices).toContain('styleguide/index.html');
	const error = load(read('dist/404.html'));
	expect(
		error(
			'script[type="application/ld+json"], link[rel=canonical], meta[name=robots]',
		),
	).toHaveLength(0);
	const html = read('dist/legal-notice/index.html');
	const notice = load(html);
	expect(notice('meta[name=robots]').attr('content')).toBe('noindex');
	expect(
		notice('script[type="application/ld+json"], meta[property^="og:"]'),
	).toHaveLength(0);
	expect(notice('section#privacy')).toHaveLength(1);
	// Cloudflare leaves the address readable without a decoding script.
	if (notice('address').length) {
		const email = html.match(/<!--email_off-->([\s\S]*?)<!--\/email_off-->/);
		expect(email?.[1]).toContain('href="mailto:');
	} else
		expect(
			notice('a[href="' + site + 'legal-notice/"]').length,
		).toBeGreaterThan(0);
});

test('a full address of this site in the README is a link within the documentation index', () => {
	const $ = load(read('dist/docs/index.html'));
	const link = $('main section li a[href="/docs/time-breakdown/"]');
	expect(link).toHaveLength(1);
	expect(link.text()).toContain('→');
	expect($('main a[href*="/blob/main/http"]')).toHaveLength(0);
	expect(indices).toContain('docs/time-breakdown/index.html');
});

test('the overview and article menu share the same categories, groups and link order', () => {
	const index = load(read('dist/docs/index.html'));
	const article = load(read('dist/docs/time-estimate/index.html'));
	const sections = index('main section');
	const categories = article('[data-articles] details[name]');
	expect(sections).toHaveLength(categories.length);
	sections.each((i, section) => {
		const category = categories.eq(i);
		const summary = category.children('summary').clone();
		summary.children().remove();
		expect(index(section).children('h2').text().trim()).toBe(
			summary.text().trim(),
		);
		const lists = index(section)
			.find('ul')
			.toArray()
			.filter((ul) => index(ul).find('a[href^="/docs/"]').length);
		const groups = category.find('ul');
		expect(lists).toHaveLength(groups.length);
		for (const [j, list] of lists.entries()) {
			const links = index(list).find('a[href^="/docs/"]');
			const group = groups.eq(j);
			expect(index(list).prev('h3').text().trim()).toBe(
				group.prev('p').text().trim(),
			);
			expect(links.toArray().map((a) => index(a).attr('href'))).toEqual(
				group
					.find('a')
					.toArray()
					.map((a) => article(a).attr('href')),
			);
		}
	});
});

test('every documentation page links to all articles and opens its own category', () => {
	const paths = indices.filter((path) =>
		/^docs\/[^/]+\/index\.html$/.test(path),
	);
	const articles = paths.map(
		(path) => '/' + path.slice(0, -'index.html'.length),
	);
	for (const [index, path] of paths.entries()) {
		const $ = load(read('dist/' + path));
		const nav = $('[data-articles]');
		const links = nav
			.find('a')
			.toArray()
			.map((a) => $(a).attr('href'));
		expect(links.sort(), path).toEqual(articles);
		const active = nav.find('details[name][open]');
		expect(active, path).toHaveLength(1);
		expect(active.find('a[aria-current="page"]').attr('href'), path).toBe(
			articles[index],
		);
	}
});

test('all site footers link to the legal notice and its privacy section', () => {
	for (const path of [...indices, '404.html']) {
		if (['styleguide/index.html', 'ride-demo/index.html'].includes(path))
			continue;
		const $ = load(read('dist/' + path));
		for (const href of ['/legal-notice/', '/go/privacy']) {
			expect($('footer a[href="' + href + '"]').length, path).toBeGreaterThan(
				0,
			);
		}
	}
});

test('the build copies the icons and the iOS icon has an opaque corner', async () => {
	for (const name of ['apple-touch-icon.png', 'favicon.svg', 'favicon.ico']) {
		expect(lstatSync('dist/' + name).isSymbolicLink()).toBe(false);
		expect(readFileSync('dist/' + name)).toEqual(
			readFileSync('../Shared/Icons/' + name),
		);
	}
	const icon = sharp('dist/apple-touch-icon.png');
	const meta = await icon.metadata();
	expect(meta).toMatchObject({
		width: 180,
		height: 180,
		format: 'png',
		depth: 'uchar',
		isPalette: false,
	});
	expect([3, 4]).toContain(meta.channels);
	const pixel = await icon
		.extract({ left: 0, top: 0, width: 1, height: 1 })
		.ensureAlpha()
		.raw()
		.toBuffer();
	expect(pixel[3]).toBe(255);
});

const previews = globSync('dist/social/*.jpg');
for (const path of previews) {
	test('the social preview fits the size limit for ' + path, async () => {
		expect(await sharp(path).metadata()).toMatchObject({
			format: 'jpeg',
			width: 1200,
			height: 630,
		});
		expect(statSync(path).size).toBeLessThan(300_000);
	});
}

test.each(pages)(
	'canonical links, social metadata and structured data for $url',
	({ path, url }) => {
		const $ = load(read('dist/' + path));
		const meta = (key: string) =>
			$('head meta[property="' + key + '"],head meta[name="' + key + '"]').attr(
				'content',
			);
		const link = (key: string) =>
			$('head link[rel="' + key + '"]').attr('href')!;
		expect(link('canonical')).toBe(url);
		expect(meta('og:url')).toBe(url);
		expect(new URL(link('sitemap'), url).href).toBe(site + 'sitemap-index.xml');
		expect(new URL(link('apple-touch-icon'), url).href).toBe(
			site + 'apple-touch-icon.png',
		);
		expect(meta('theme-color')).toBe('#151314');
		const docs = url.startsWith(site + 'docs/');
		const section = docs ? 'docs' : url.slice(site.length, -1) || 'home';
		expect(meta('og:image')).toBe(site + 'social/' + section + '.jpg');
		expect(previews).toContain('dist/social/' + section + '.jpg');
		expect(meta('og:image:width')).toBe('1200');
		expect(meta('og:image:height')).toBe('630');
		expect(meta('og:image:type')).toBe('image/jpeg');
		expect(meta('og:image:alt')).toBeTruthy();
		expect(meta('twitter:card')).toBe('summary_large_image');

		const graph = $('head script[type="application/ld+json"]')
			.toArray()
			.flatMap((script) => JSON.parse($(script).text())['@graph']);
		const [node, app] = graph;
		expect(node.url).toBe(url);
		expect(node.name).toBeTruthy();
		expect(node.description).toBeTruthy();
		expect(node.description).toBe(meta('description'));
		expect(node.description).toBe(meta('og:description'));
		if (url === site) {
			expect(graph).toHaveLength(2);
			expect(node['@type']).toBe('WebSite');
			expect(app).toMatchObject({
				'@type': 'SoftwareApplication',
				name: product.name,
				description: product.description,
				sameAs: product.repository,
				isAccessibleForFree: product.isFree,
				inLanguage: globSync('*.lproj', { cwd: '../Resources' })
					.map((folder) => folder.replace(/\.lproj$/, ''))
					.sort(),
				featureList: site + 'features/',
				operatingSystem:
					'macOS ' +
					setting('LSMinimumSystemVersion').replace(/\.0$/, '') +
					' or later',
			});
			expect(app.offers).toEqual({
				'@type': 'Offer',
				price: '0',
				priceCurrency: 'EUR',
			});
			expect(pages.map((page) => page.url)).toContain(app.featureList);
			expect(readFileSync('dist' + new URL(app.image).pathname)).toEqual(
				readFileSync('../Shared/Icons/app-icon.png'),
			);
			expect(previews).toHaveLength(6);
			expect(app.screenshot).toHaveLength(6);
			for (const shot of app.screenshot) {
				expect(shot).toMatchObject({ '@type': 'ImageObject', width: 1600 });
				expect(shot.caption).toBeTruthy();
				expect(
					statSync('dist' + new URL(shot.contentUrl).pathname).isFile(),
				).toBe(true);
			}
			return;
		}
		const above = [[product.name, site]];
		if (url === site + 'docs/') expect(node['@type']).toBe('CollectionPage');
		else if (docs) {
			expect(node['@type']).toBe('TechArticle');
			expect(node.headline).toBe(node.name);
			above.push(['Documentation', site + 'docs/']);
		} else expect(node['@type']).toBe('WebPage');
		expect(node.breadcrumb['@type']).toBe('BreadcrumbList');
		expect(node.breadcrumb.itemListElement).toMatchObject(
			[...above, [node.name, url]].map(([name, item], i) => ({
				position: i + 1,
				name,
				item,
			})),
		);
	},
);

test('old Companion bookmarks reach the shared known issues article', () => {
	const rules = read('dist/_redirects')
		.split(/\r?\n/)
		.map((line) => line.trim().split(/\s+/));
	for (const path of [
		'/docs/companion-known-issues',
		'/docs/companion-known-issues/',
	])
		expect(rules).toContainEqual([path, '/docs/known-issues/', '301']);
	expect(indices).not.toContain('docs/companion-known-issues/index.html');
	const $ = load(read('dist/docs/known-issues/index.html'));
	for (const id of [
		'differences-from-the-mac',
		'overnight-stops',
		'gaps-and-ambiguous-positions',
		'device-and-browser-limits',
	])
		expect($(`article #${id}`), id).toHaveLength(1);
});

test('stable app links reach the documentation, skill, downloads and update files', () => {
	const rules = read('dist/_redirects')
		.split(/\r?\n/)
		.map((line) => line.trim().split(/\s+/));
	function destination(source: string) {
		const matches = rules.filter(([path]) => path === source);
		expect(matches, source).toHaveLength(1);
		const [, target, status] = matches[0];
		expect(status).toBe('302');
		return new URL(target, site);
	}

	const privacy = destination('/go/privacy');
	expect(privacy.href).toBe(site + 'legal-notice/#privacy');
	expect(
		load(read(`dist${privacy.pathname}index.html`))(privacy.hash),
	).toHaveLength(1);
	const docs = destination('/go/docs');
	expect(docs.href).toBe(site + 'docs/');
	expect(pages.map((page) => page.url)).toContain(docs.href);
	expect(destination('/go/updates').href).toBe(site + 'updates.json');
	expect(destination('/go/changelog').href).toBe(site + 'release-notes/');
	const skill = destination('/go/skill');
	expect(skill.origin).toBe(product.website);
	const $ = load(read(`dist${skill.pathname}index.html`));
	const section = skill.hash ? $(skill.hash) : $('main');
	expect(section.find('a[download="gpeeks.zip"]')).toHaveLength(1);
	expect(destination('/go/download').href).toBe(site + 'download/');
	expect(destination('/go/latest.dmg').href).toBe(
		product.repository + '/releases/latest/download/GPeeks.dmg',
	);
});

test('the Mac download, Companion and skill link to the privacy policy', () => {
	for (const [page, area] of [
		['download', 'main'],
		['companion', '#example'],
		['mcp', '#skill'],
	]) {
		const $ = load(read(`dist/${page}/index.html`));
		expect($(area).find('a[href="/go/privacy"]'), page).toHaveLength(1);
	}
});

test('the download page links to a Mac installer or the repository release list', () => {
	const $ = load(read('dist/download/index.html'));
	const releases = product.repository + '/releases';
	// GitHub can be unavailable during a build. A link to an older
	// version in the history cannot replace the main download.
	const links = $('main a[href]')
		.not('#previous a')
		.map((_, a) => $(a).attr('href'))
		.get();
	const downloads = links.filter(
		(link) =>
			link === releases ||
			(link.startsWith(releases + '/download/') &&
				link.endsWith('/GPeeks.dmg')),
	);
	expect(downloads).toHaveLength(1);
});

test('the app receives a static history and the published download version', () => {
	const $ = load(read('dist/release-notes/index.html'));
	const feed = JSON.parse(read('dist/updates.json'));
	const headers = read('dist/_headers').split(/(?=^\/)/m);
	expect(headers.find((rule) => rule.startsWith('/updates.json\n'))).toMatch(
		/^[ \t]+X-Robots-Tag: noindex$/m,
	);
	expect($('script, a, img, link, nav, iframe, form')).toHaveLength(0);
	expect($('meta[name=robots]').attr('content')).toBe('noindex');
	expect($('article').length).toBeLessThanOrEqual(5);
	const download = load(read('dist/download/index.html'));
	if (download('main a[href$="/releases"]').length) {
		expect(feed).toBeNull();
		return;
	}
	expect(feed.version).toMatch(/^\d+\.\d+(?:\.\d+)?$/);
	expect(download('main h2').first().text()).toContain(feed.version);
	expect($('article').first().attr('data-version')).toBe(feed.version);
	expect($('article time').first().attr('datetime')).toBe(feed.published);
	expect($('article p').first().text().trim()).not.toBe('');
});

test('only the two Companion pages configure the optional Apple basemap', () => {
	const demo = load(read('dist/companion/index.html'));
	const replay = load(read('dist/docs/companion-replay/index.html'));
	const token = demo('iframe[data-ride-demo]').attr('data-mapkit-token');
	expect(
		replay('iframe[data-replay]').attr('data-mapkit-token') === token,
	).toBe(true);
	expect(replay('#apple-maps').attr('data-token') === token).toBe(true);
	expect(replay('#apple-maps').is('[hidden]')).toBe(!token);
	for (const path of indices) {
		const $ = load(read('dist/' + path));
		expect($('script[src*="apple-mapkit.com"]')).toHaveLength(0);
		if (
			!['companion/index.html', 'docs/companion-replay/index.html'].includes(
				path,
			)
		)
			expect($('[data-mapkit-token]')).toHaveLength(0);
	}
});

test('inline links in the privacy policy stay separated from adjacent words', () => {
	const $ = load(read('dist/legal-notice/index.html'));
	for (const link of $('#privacy p a').toArray()) {
		const next = link.nextSibling;
		if (next?.type === 'text')
			expect(next.data, $(link).text()).not.toMatch(/^[a-zA-Z]/);
	}
});
