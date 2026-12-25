// Where a link in the README's documentation index leads when its target is no article.
// A full address stays as it is. One of this site becomes a link within it, so that a
// preview or a local server opens its own page. Any other target is a file of the repository.
export function docTarget(
	target: string,
	site: { base: string; website: string; repository: string },
): { href: string; external: boolean } {
	if (!/^https?:\/\//.test(target))
		return { href: `${site.repository}/blob/main/${target}`, external: true };
	const url = new URL(target);
	if (url.origin !== new URL(site.website).origin)
		return { href: target, external: true };
	return {
		href: site.base + url.pathname + url.search + url.hash,
		external: false,
	};
}
