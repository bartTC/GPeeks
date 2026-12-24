// Chapter bars and article contents share the same 300 ms jump. Each navigation
// decides which link to mark when the reader takes over scrolling again.
export function sectionNavigation(
	links: HTMLAnchorElement[],
	select: (index: number) => void,
	onInterrupt: () => void,
) {
	const targets = links.map((link) =>
		document.getElementById(decodeURIComponent(link.hash.slice(1))),
	);
	const reduced = matchMedia('(prefers-reduced-motion: reduce)');
	let frame = 0;

	function interrupt() {
		if (!frame) return;
		cancelAnimationFrame(frame);
		frame = 0;
		onInterrupt();
	}

	links.forEach((link, index) => {
		const target = targets[index];
		if (!target) return;
		link.addEventListener('click', (event) => {
			if (
				reduced.matches ||
				event.defaultPrevented ||
				event.button !== 0 ||
				event.metaKey ||
				event.ctrlKey ||
				event.shiftKey ||
				event.altKey
			)
				return;
			event.preventDefault();
			// A second click redirects a jump in progress. Don't save the halfway point.
			if (frame) {
				cancelAnimationFrame(frame);
				history.replaceState(null, '', link.hash);
			} else if (location.hash !== link.hash) {
				history.pushState(null, '', link.hash);
			}
			select(index);

			// Match the marker's duration even for a jump across the whole page.
			const start = scrollY;
			const started = performance.now();
			const margin = parseFloat(getComputedStyle(target).scrollMarginTop);
			const move = (now: number) => {
				const t = Math.min(1, Math.max(0, (now - started) / 300));
				const end = scrollY + target.getBoundingClientRect().top - margin;
				scrollTo(0, end + (start - end) * (1 - t) ** 3);
				frame = t < 1 ? requestAnimationFrame(move) : 0;
				if (!frame && event.detail === 0) {
					target.tabIndex = -1;
					target.focus({ preventScroll: true });
				}
			};
			frame = requestAnimationFrame(move);
		});
	});

	for (const type of ['wheel', 'touchmove', 'keydown', 'popstate']) {
		addEventListener(type, interrupt, { passive: true });
	}

	return {
		targets,
		interrupt,
		get scrolling() {
			return frame !== 0;
		},
	};
}
