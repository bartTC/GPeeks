interface Entry {
	title: string;
	target: string;
	about?: string;
}

interface Category {
	title: string;
	groups: { title: string; links: Entry[] }[];
}

// The README can wrap a description or a second link onto an indented line.
export function parseDocIndex(readme: string) {
	const section = readme.split(/^## Documentation\s*$/m)[1]?.split(/^## /m)[0];
	if (!section) throw new Error('README.md has no section "## Documentation"');
	const categories: Category[] = [];
	for (const raw of section.replace(/\r?\n[ \t]+/g, ' ').split('\n')) {
		const line = raw.trim();
		if (!line) continue;
		if (line.startsWith('### ')) {
			categories.push({ title: line.slice(4).trim(), groups: [] });
			continue;
		}
		const category = categories.at(-1);
		if (!category)
			throw new Error(`Expected a category (###) in README.md before ${line}`);
		if (line.startsWith('#### ')) {
			category.groups.push({ title: line.slice(5).trim(), links: [] });
			continue;
		}
		const links = [...line.matchAll(/\[([^\]]+)\]\(([^)]+)\)/g)];
		if (!line.startsWith('- ') || !links.length)
			throw new Error(`Invalid documentation entry in README.md: ${line}`);
		// Categories without subheadings list their articles directly.
		if (!category.groups.length) category.groups.push({ title: '', links: [] });
		const group = category.groups.at(-1)!;
		const summary = line.match(/^- \[[^\]]+\]\([^)]+\):\s+(.+)$/)?.[1];
		for (const [, title, target] of links) {
			const about = summary && summary[0].toUpperCase() + summary.slice(1);
			group.links.push({ title, target, about });
		}
	}
	return categories;
}
