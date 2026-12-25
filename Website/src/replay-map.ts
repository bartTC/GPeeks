/** A local, north-up map for comparing the plan and the recorded ride. */
import type { Ride } from '../../Companion/src/lib/types.ts';
import type { RecordedFix } from '../../Companion/src/simulator/recording.ts';
import { background } from './replay-background.ts';
import { tracks, type Vertex, type Point } from './replay-tracks.ts';

/** The two tabs share the last replay state. Only draw while the map is open. */
export function replayMap() {
	const element = (id: string) => document.getElementById(id)!;
	const button = (id: string) => element(id) as HTMLButtonElement;
	const map = element('replay-map');
	const data = element('replay-data');
	const tabs = [button('data-tab'), button('map-tab')];
	const follow = button('follow');
	const canvas = map.querySelector('canvas')!;
	const ctx = canvas.getContext('2d')!;
	const scaleLabel = element('map-scale');
	const basemap = background(draw);
	let paths: ReturnType<typeof tracks> | undefined;
	let route: Ride;
	let fixes: RecordedFix[];
	let index = -1;
	let mode: 'follow' | 'all' | 'free' = 'follow';
	let centre = { x: 0, y: 0 };
	let scale = 1;
	let zoom = 1;
	let drag: { x: number; y: number } | undefined;

	function select(index: number) {
		if (tabs[index].disabled) return;
		tabs.forEach((tab, i) => {
			tab.tabIndex = i === index ? 0 : -1;
			tab.setAttribute('aria-selected', String(index === i));
		});
		tabs[index].focus({ preventScroll: true });
		data.hidden = index !== 0;
		map.hidden = index !== 1;
		if (!map.hidden) {
			draw();
			map.scrollIntoView({ block: 'nearest' });
		}
	}
	tabs.forEach((tab, i) => {
		tab.onclick = () => select(i);
		tab.onkeydown = (e) => {
			if (e.key === 'ArrowRight' || e.key === 'ArrowLeft') select(1 - i);
			else if (e.key === 'Home') select(0);
			else if (e.key === 'End') select(1);
			else return;
			e.preventDefault();
		};
	});

	function draw() {
		follow.setAttribute('aria-pressed', String(mode === 'follow'));
		if (map.hidden || index < 0 || !canvas.clientWidth || !canvas.clientHeight)
			return;
		paths ??= tracks(route, fixes);
		const { plan, ride, pins, bounds } = paths;
		const actual = ride[index];
		const w = canvas.clientWidth,
			h = canvas.clientHeight;
		const ratio = devicePixelRatio;
		if (
			canvas.width !== Math.round(w * ratio) ||
			canvas.height !== Math.round(h * ratio)
		) {
			canvas.width = Math.round(w * ratio);
			canvas.height = Math.round(h * ratio);
		}
		ctx.setTransform(ratio, 0, 0, ratio, 0, 0);
		ctx.clearRect(0, 0, w, h);
		const fit = (dx: number, dy: number) =>
			Math.min(
				Math.max(1, w - 100) / Math.max(dx, 1),
				Math.max(1, h - 80) / Math.max(dy, 1),
			);
		if (mode === 'all') {
			const { left, right, top, bottom } = bounds;
			centre = { x: (left + right) / 2, y: (top + bottom) / 2 };
			scale = fit(right - left, bottom - top);
		} else if (mode === 'follow') {
			centre = { x: actual.x, y: actual.y };
			scale = (zoom * h) / 1600;
		}
		const x = (p: Point) => (p.x - centre.x) * scale + w / 2;
		const y = (p: Point) => (p.y - centre.y) * scale + h / 2;
		const theme = getComputedStyle(canvas);
		const ink = theme.getPropertyValue('--color-ink');
		const orange = theme.getPropertyValue('--color-action');
		const paper = theme.getPropertyValue('--color-paper');

		if (!basemap.show(paths.viewport(centre, scale, w, h))) {
			// One square of the grid corresponds to the scale bar.
			// Leave room for the distance and its unit on a single line.
			const minimum = 68 / scale;
			const unit = 10 ** Math.floor(Math.log10(minimum));
			const metres = [1, 2, 4, 5, 10]
				.map((n) => n * unit)
				.find((m) => m >= minimum)!;
			const step = metres * scale;
			scaleLabel.style.width = step + 'px';
			scaleLabel.textContent =
				metres < 1000 ? metres + ' m' : metres / 1000 + ' km';
			ctx.beginPath();
			for (let i = (w / 2 - centre.x * scale) % step; i < w; i += step) {
				ctx.moveTo(i, 0);
				ctx.lineTo(i, h);
			}
			for (let j = (h / 2 - centre.y * scale) % step; j < h; j += step) {
				ctx.moveTo(0, j);
				ctx.lineTo(w, j);
			}
			ctx.strokeStyle = theme.getPropertyValue('--color-line');
			ctx.lineWidth = 0.5;
			ctx.stroke();
		}
		ctx.lineJoin = ctx.lineCap = 'round';

		// Cull off-screen edges and coalesce successive subpixel fixes. Keep the
		// exact head and first visible edge, including after a gap or a rewind.
		function trace(line: Vertex[], end: number, color: string, width: number) {
			ctx.beginPath();
			let previousX = 0,
				previousY = 0,
				lastX = Infinity,
				lastY = Infinity,
				move = true;
			for (let i = 0; i <= end; i++) {
				const p = line[i];
				const px = x(p),
					py = y(p);
				if (p.start) move = true;
				else if (
					(px < -10 && previousX < -10) ||
					(px > w + 10 && previousX > w + 10) ||
					(py < -10 && previousY < -10) ||
					(py > h + 10 && previousY > h + 10)
				)
					move = true;
				else if (
					move ||
					i === end ||
					Math.abs(px - lastX) + Math.abs(py - lastY) > 1
				) {
					if (move) ctx.moveTo(previousX, previousY);
					ctx.lineTo(px, py);
					lastX = px;
					lastY = py;
					move = false;
				}
				previousX = px;
				previousY = py;
			}
			ctx.strokeStyle = color;
			ctx.lineWidth = width;
			ctx.stroke();
		}
		// The wider route stays visible on both sides of the recorded track.
		trace(plan, plan.length - 1, ink, 7);
		trace(ride, index, orange, 3.5);
		function dot(px: number, py: number, color: string, r: number) {
			ctx.beginPath();
			ctx.arc(px, py, r, 0, 2 * Math.PI);
			ctx.fillStyle = color;
			ctx.fill();
			ctx.strokeStyle = paper;
			ctx.lineWidth = 1.5;
			ctx.stroke();
		}
		ctx.font = '500 12px system-ui';
		const labels: { x: number; y: number; width: number }[] = [];
		for (const p of pins) {
			const px = x(p),
				py = y(p);
			if (px < 0 || py < 0 || px > w || py > h) continue;
			dot(px, py, ink, 3.5);
			const width = ctx.measureText(p.name).width;
			const left = Math.max(6, Math.min(w - width - 6, px - width / 2));
			if (
				width > w - 12 ||
				py < 28 ||
				(left + width > w - 58 && py < 125) ||
				labels.some(
					(l) =>
						Math.abs(l.y - py) < 20 &&
						l.x < left + width + 8 &&
						l.x + l.width + 8 > left,
				)
			)
				continue;
			labels.push({ x: left, y: py, width });
			ctx.lineWidth = 4;
			ctx.strokeText(p.name, left, py - 12);
			ctx.fillStyle = ink;
			ctx.fillText(p.name, left, py - 12);
		}
		dot(x(actual), y(actual), orange, 6);
	}
	function pan(dx: number, dy: number) {
		mode = 'free';
		centre.x -= dx / scale;
		centre.y -= dy / scale;
		draw();
	}
	function magnify(factor: number) {
		if (mode === 'follow')
			zoom = Math.max(1 / 64, Math.min(128, zoom * factor));
		else {
			mode = 'free';
			scale = Math.max(0.000001, Math.min(64, scale * factor));
		}
		draw();
	}
	button('closer').onclick = () => magnify(2);
	button('farther').onclick = () => magnify(0.5);
	button('fit-all').onclick = () => {
		mode = 'all';
		draw();
	};
	follow.onclick = () => {
		mode = 'follow';
		zoom = 1;
		draw();
	};
	canvas.onpointerdown = (e) => {
		if (!e.isPrimary || e.button !== 0) return;
		canvas.setPointerCapture(e.pointerId);
		drag = { x: e.clientX, y: e.clientY };
	};
	canvas.onpointermove = (e) => {
		if (!drag || !canvas.hasPointerCapture(e.pointerId)) return;
		pan(e.clientX - drag.x, e.clientY - drag.y);
		drag = { x: e.clientX, y: e.clientY };
	};
	canvas.onlostpointercapture = () => {
		drag = undefined;
	};
	canvas.onkeydown = (e) => {
		switch (e.key) {
			case 'ArrowLeft':
				pan(60, 0);
				break;
			case 'ArrowRight':
				pan(-60, 0);
				break;
			case 'ArrowUp':
				pan(0, 60);
				break;
			case 'ArrowDown':
				pan(0, -60);
				break;
			case '+':
				magnify(2);
				break;
			case '-':
				magnify(0.5);
				break;
			default:
				return;
		}
		e.preventDefault();
	};
	new ResizeObserver(draw).observe(canvas);
	return {
		reset(next: Ride, recording: RecordedFix[]) {
			route = next;
			fixes = recording;
			paths = undefined;
			index = -1;
			mode = 'follow';
			zoom = 1;
			tabs[1].disabled = true;
			ctx.clearRect(0, 0, canvas.width, canvas.height);
			for (const value of map.querySelectorAll('dd,b')) value.textContent = '–';
		},
		update(next: number) {
			if (index === next) return;
			index = next;
			tabs[1].disabled = false;
			draw();
		},
	};
}
