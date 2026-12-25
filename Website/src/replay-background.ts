/** Optional MapKit JS basemap. Only the viewport is passed to the map. */
interface Viewport {
	x: number;
	y: number;
	width: number;
	height: number;
}
interface AppleMap {
	visibleMapRect: object;
	destroy(): void;
}
interface AppleKit extends EventTarget {
	MapRect: new (x: number, y: number, width: number, height: number) => object;
	Map: new (host: HTMLElement, options: object) => AppleMap;
}

function load(token: string): Promise<AppleKit> {
	const browser = window as Window & {
		mapkit?: AppleKit;
		replayMapReady?: () => void;
	};
	if (browser.mapkit) return Promise.resolve(browser.mapkit);
	return new Promise((resolve, reject) => {
		const script = document.createElement('script');
		const timer = setTimeout(failed, 15000);
		function failed() {
			clearTimeout(timer);
			script.remove();
			delete browser.replayMapReady;
			reject(new Error('Apple Maps unavailable'));
		}
		browser.replayMapReady = () => {
			clearTimeout(timer);
			delete browser.replayMapReady;
			if (browser.mapkit) resolve(browser.mapkit);
			else failed();
		};
		script.src = 'https://cdn.apple-mapkit.com/mk/6/mapkit.core.js';
		script.dataset.libraries = 'full-map';
		script.dataset.callback = 'replayMapReady';
		script.dataset.token = token;
		script.onerror = failed;
		document.head.append(script);
	});
}

export function background(redraw: () => void) {
	const input = document.querySelector<HTMLInputElement>('#apple-maps')!;
	const token = input.dataset.token;
	const host = document.getElementById('apple-background')!;
	const status = document.getElementById('apple-status')!;
	let kit: AppleKit | undefined;
	let map: AppleMap | undefined;
	let loading: Promise<AppleKit> | undefined;
	input.checked = false;

	function close() {
		kit?.removeEventListener('error', failed);
		kit = undefined;
		map?.destroy();
		map = undefined;
		host.replaceChildren();
		host.hidden = true;
		input.checked = false;
	}
	function failed() {
		close();
		status.textContent = 'Apple Maps is unavailable. Showing the local grid.';
		redraw();
	}
	input.onchange = async () => {
		if (!token) return;
		status.textContent = '';
		if (!input.checked) {
			close();
			redraw();
			return;
		}

		status.textContent = 'Loading Apple Maps…';
		// A second opt-in during loading shares the same request.
		if (loading) return;
		try {
			loading = load(token);
			const loaded = await loading;
			if (!input.checked) return;
			kit = loaded;
			kit.addEventListener('error', failed);
			status.textContent = '';
			redraw();
		} catch {
			if (input.checked) failed();
		} finally {
			loading = undefined;
		}
	};
	return {
		show(view: Viewport) {
			if (!kit) return false;
			try {
				const rect = new kit.MapRect(view.x, view.y, view.width, view.height);
				if (!map) {
					host.hidden = false;
					map = new kit.Map(host, {
						visibleMapRect: rect,
						showsCompass: 'hidden',
						showsScale: 'hidden',
						showsZoomControl: false,
						showsMapTypeControl: false,
						showsUserLocation: false,
						showsUserLocationControl: false,
						isScrollEnabled: false,
						isZoomEnabled: false,
						isRotationEnabled: false,
						colorScheme: 'light',
					});
				} else map.visibleMapRect = rect;
				return true;
			} catch {
				close();
				status.textContent =
					'Apple Maps is unavailable. Showing the local grid.';
				return false;
			}
		},
	};
}
