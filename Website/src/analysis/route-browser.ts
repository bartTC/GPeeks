import { speedModel } from './profile.ts';

export interface Example {
	url: string;
	filename: string;
	view: string;
	hint: string;
	topic: string;
}

// Browsing changes only the preview. Commit the hint and close the list
// when the page confirms that the last requested GPX actually opened.
export function routeBrowser(
	root: HTMLElement,
	open: (example: Example) => void,
) {
	const browser = root.querySelector<HTMLElement>('#examples')!;
	const toggle = root.querySelector<HTMLButtonElement>('#browse')!;
	const exampleHint = root.querySelector<HTMLElement>('#example-guide')!;
	const guide = root.querySelector<HTMLElement>('#calculation-guide')!;
	const help = root.querySelector<HTMLButtonElement>('#guide-toggle')!;
	const modelPanel = root.querySelector<HTMLElement>('#model-panel')!;
	const modelButton = root.querySelector<HTMLButtonElement>('#speed-model')!;
	const model = speedModel(modelPanel);
	const reader = guide.querySelector<HTMLElement>('#guide-reader')!;
	const picker = guide.querySelector('select')!;
	const topics = guide.querySelectorAll('button');
	let loadedTopic = 'stops';
	let returnToExamples = false;
	const search = browser.querySelector('input')!;
	const empty = browser.querySelector<HTMLElement>('#no-examples')!;
	const entries = Array.from(
		browser.querySelectorAll<HTMLButtonElement>('[data-route]'),
		(button) => {
			const preview = browser.querySelector<HTMLElement>(
				'#' + button.getAttribute('aria-controls'),
			)!;
			const action = preview.querySelector<HTMLButtonElement>('[data-open]')!;
			const filename = preview.querySelector('[data-file]')!.textContent!;
			const hint = preview.querySelector('[data-hint]')!.textContent!;
			action.onclick = () =>
				open({
					url: action.dataset.open!,
					view: action.dataset.target!,
					topic: preview.dataset.topic!,
					filename,
					hint,
				});
			const text = [button.textContent, preview.textContent]
				.join(' ')
				.toLowerCase()
				.replace(/\s+/g, ' ');
			return { button, preview, text };
		},
	);
	function filter(preferred = entries.find((e) => !e.preview.hidden)) {
		const term = search.value.trim().toLowerCase();
		for (const { button, text } of entries)
			button.hidden = !text.includes(term);
		const selected =
			preferred && !preferred.button.hidden
				? preferred
				: entries.find((e) => !e.button.hidden);
		for (const entry of entries) {
			entry.preview.hidden = entry !== selected;
			entry.button.setAttribute('aria-pressed', String(entry === selected));
		}
		empty.hidden = !!selected;
	}
	for (const entry of entries) entry.button.onclick = () => filter(entry);
	search.oninput = () => filter();
	function clear() {
		search.value = '';
		filter();
		search.focus();
		browser
			.querySelector('[aria-pressed=true]')
			?.scrollIntoView({ block: 'nearest' });
	}
	empty.querySelector('button')!.onclick = clear;
	function show(panel: 'examples' | 'guide' | 'model' | 'closed') {
		browser.hidden = panel !== 'examples';
		guide.hidden = panel !== 'guide';
		modelPanel.hidden = panel !== 'model';
		modelButton.setAttribute('aria-expanded', String(!modelPanel.hidden));
		exampleHint.hidden = panel !== 'closed';
		toggle.setAttribute('aria-expanded', String(!browser.hidden));
		help.setAttribute('aria-expanded', String(!guide.hidden));
	}

	// The topic list and the narrow layout's select share one article.
	function showTopic(id: string) {
		picker.value = id;
		const target = 'guide-' + id;
		for (const button of topics)
			button.setAttribute(
				'aria-pressed',
				String(button.getAttribute('aria-controls') === target),
			);
		for (const article of reader.querySelectorAll('article'))
			article.hidden = article.id !== target;
		reader.querySelector('#guide-category')!.textContent =
			picker.selectedOptions[0].closest('optgroup')!.label;
		reader.scrollTop = 0;
	}
	for (const button of topics)
		button.onclick = () => {
			showTopic(button.getAttribute('aria-controls')!.slice('guide-'.length));
			button.focus({ preventScroll: true });
		};
	picker.onchange = () => showTopic(picker.value);

	toggle.onclick = () => {
		const wasClosed = browser.hidden && guide.hidden && modelPanel.hidden;
		show(browser.hidden ? 'examples' : 'closed');
		if (wasClosed) clear();
	};
	function leavePanel() {
		const button = guide.hidden ? modelButton : help;
		show(returnToExamples ? 'examples' : 'closed');
		button.focus({ preventScroll: true });
	}
	function enter(panel: 'guide' | 'model') {
		if (guide.hidden && modelPanel.hidden) returnToExamples = !browser.hidden;
		show(panel);
	}
	modelButton.onclick = () => {
		if (!modelPanel.hidden) return leavePanel();
		enter('model');
		model.render().focus({ preventScroll: true });
	};
	help.onclick = () => {
		if (!guide.hidden) return leavePanel();
		enter('guide');
		const selected = entries.find((e) => !e.preview.hidden);
		showTopic(
			returnToExamples
				? (selected?.preview.dataset.topic ?? 'stops')
				: loadedTopic,
		);
		const control = picker.offsetWidth
			? picker
			: guide.querySelector<HTMLButtonElement>('[aria-pressed=true]')!;
		control.focus({ preventScroll: true });
	};
	root.addEventListener('keydown', (event) => {
		if (event.key !== 'Escape') return;
		const control = event.target as Node;
		if (
			(!guide.hidden && (guide.contains(control) || control === help)) ||
			(!modelPanel.hidden &&
				(modelPanel.contains(control) || control === modelButton))
		)
			leavePanel();
	});
	function routeOpened(example?: Example) {
		loadedTopic = example?.topic ?? 'stops';
		exampleHint.textContent = example?.hint ?? '';
		show('closed');
		if (example) toggle.focus({ preventScroll: true });
	}
	return { routeOpened, updateModel: model.update };
}
