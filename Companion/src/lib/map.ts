/**
 * Draws the ride on a map, on the dashboard card and in the full-screen map.
 *
 * Apple Maps (MapKit JS) is used when the build has a token and the phone is
 * online. Otherwise, and as soon as MapKit fails or the phone goes offline,
 * an SVG drawing of the GPX takes its place: the track, its ends, the
 * waypoints and the rider, without map tiles. The same map moves between
 * the card and the dialog instead of being built again each time.
 */
import type { Ride, Waypoint, Coordinates } from './types.ts';
import { mapPins, mapSymbol, riderDot, type MapPin } from './map-symbols.ts';

/** How to frame a map when fitting the route, returning to it or resizing it. */
type Frame = 'route' | 'location' | 'resume' | 'resize';
/** Open details for the original waypoint behind a map pin. */
type Select = (point: Waypoint) => void;
/** Read the latest usable GPS coordinates, or null when the rider dot must disappear. */
type Location = () => Coordinates | null;
const find = <T extends HTMLElement = HTMLElement>(selector: string) =>
  document.querySelector<T>(selector)!;
let view: HTMLDialogElement,
  preview: HTMLElement,
  apple: HTMLElement,
  locate: HTMLButtonElement;

/** Leave the pins clear of the floating actions and lower map controls. */
function mapInsets(points: MapPin[]) {
  const frame = view.getBoundingClientRect();
  const top =
    find('#fit-route').getBoundingClientRect().bottom - frame.top + 62;
  const side = points.some((p) => p.deadline) ? 86 : 48;
  const tools = find(apple.hidden ? '#preview-tools' : '#map-type');
  const bottom = frame.bottom - tools.getBoundingClientRect().top + 24;
  return { top, right: side, bottom, left: side };
}

/** Keep the track centred unless its bounds would intersect the GPX badge. */
function dashboardInsets(w: number, h: number, aspect: number) {
  const pad = Math.min(32, Math.max(21, Math.round(h / 4)));
  const badge = find('#map-heading');
  const beside = badge.offsetLeft + badge.offsetWidth + 6;
  const below = badge.offsetTop + badge.offsetHeight + 6;
  const width = Math.min(w - 2 * pad, (h - 2 * pad) * aspect);
  const height = Math.min(h - 2 * pad, (w - 2 * pad) / aspect);
  if ((w - width) / 2 >= beside || (h - height) / 2 >= below) {
    return { top: pad, right: pad, bottom: pad, left: pad };
  }
  // Use the space beside the badge on short cards and below it on wide tracks.
  if (width <= w - beside - 12 || (h < below + 32 && w > beside + 32)) {
    return { top: pad, right: 12, bottom: pad, left: beside };
  }
  return {
    top: Math.min(below, h - 24),
    right: pad,
    bottom: Math.max(12, 2 * pad - below),
    left: pad
  };
}

/** A button with the kind's symbol that opens a waypoint's details. */
function marker(pin: MapPin, select: Select) {
  const { point } = pin;
  const button = document.createElement('button');
  button.setAttribute('aria-label', point.name);
  button.setAttribute('aria-haspopup', 'dialog');
  if (point.id === 'start') button.classList.add('start-pin');
  const description = [
    pin.deadline && 'Cut-off ' + pin.deadline,
    pin.stage && 'Stage ' + pin.stage
  ]
    .filter(Boolean)
    .join(', ');
  if (description) button.setAttribute('aria-description', description);
  button.append(mapSymbol(pin));
  button.onclick = () => select(point);
  return button;
}

/**
 * The offline map: an SVG drawing of the GPX only, without tiles.
 *
 * Coordinates are projected once onto a plane at the first point. The card
 * shows only the track; the full-screen map adds its ends, the waypoints and
 * the rider. Zooming doubles the drawing's size, up to 16 times, and native
 * scrolling handles panning. It returns the same `fit`, `updateLocation`
 * and `destroy` as the Apple map, so the caller can use either.
 */
function drawPreview(
  ride: Ride,
  points: MapPin[],
  select: Select,
  mapLocation: Location
) {
  const drawing = document.createElement('div');
  drawing.className = 'route-drawing';
  const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
  svg.setAttribute('aria-hidden', 'true');
  drawing.append(svg);
  const origin = ride.points[0];
  const scale = Math.cos((origin.lat * Math.PI) / 180);
  let minX = 0,
    minY = 0,
    maxX = 0,
    maxY = 0;
  function coordinates(p: Coordinates) {
    const x = (((p.lon - origin.lon + 540) % 360) - 180) * scale;
    const y = origin.lat - p.lat;
    return { x, y };
  }
  function project(p: Coordinates) {
    const { x, y } = coordinates(p);
    minX = Math.min(minX, x);
    maxX = Math.max(maxX, x);
    minY = Math.min(minY, y);
    maxY = Math.max(maxY, y);
    return { x, y };
  }
  for (const segment of ride.segments) {
    const path = document.createElementNS(svg.namespaceURI, 'polyline');
    svg.append(path);
    path.setAttribute(
      'points',
      segment
        .map(project)
        .map(({ x, y }) => x + ',' + y)
        .join(' ')
    );
  }
  svg.setAttribute('preserveAspectRatio', 'none');
  const finish = document.createElement('i');
  finish.className = 'route-end';
  const trackBounds = { minX, minY, maxX, maxY };
  const aspect = Math.max(1e-8, maxX - minX) / Math.max(1e-8, maxY - minY);
  const pins = points.map((p) => {
    const node = marker(p, select);
    node.classList.add('map-pin');
    return { node, ...project(p.point) };
  });
  const allBounds = { minX, minY, maxX, maxY };
  const markers = [
    { node: finish, ...coordinates(ride.points.at(-1)!) },
    ...pins
  ];
  preview.replaceChildren(drawing);

  const dot = riderDot();
  let place:
    | ((node: HTMLElement, xy: { x: number; y: number }) => void)
    | undefined;
  function updateLocation() {
    const fix = view.open && mapLocation();
    locate.hidden = !fix;
    if (!fix || !place) return dot.remove();
    place(dot, coordinates(fix));
    if (!dot.isConnected) drawing.append(dot);
  }
  // Keep the full-screen camera in projected coordinates. The dashboard
  // has its own bounds and must never overwrite the rider's zoom or pan.
  let bounds = allBounds;
  let level = 1;
  let centre: { x: number; y: number } | undefined;
  function fit(frame: Frame = 'route') {
    const w = preview.clientWidth,
      h = preview.clientHeight;
    if (!w || !h) return;
    if (view.open && (frame === 'route' || frame === 'location')) {
      level = 1;
      centre = undefined;
      bounds = { ...allBounds };
      const fix = frame === 'location' && mapLocation();
      if (fix) {
        const { x, y } = coordinates(fix);
        bounds.minX = Math.min(bounds.minX, x);
        bounds.maxX = Math.max(bounds.maxX, x);
        bounds.minY = Math.min(bounds.minY, y);
        bounds.maxY = Math.max(bounds.maxY, y);
      }
    }
    const { minX, minY, maxX, maxY } = view.open ? bounds : trackBounds;
    const inset = view.open ? mapInsets(points) : dashboardInsets(w, h, aspect);
    const width = Math.max(1, w - inset.left - inset.right);
    const height = Math.max(1, h - inset.top - inset.bottom);
    const k = Math.min(
      width / Math.max(1e-8, maxX - minX),
      height / Math.max(1e-8, maxY - minY)
    );
    const left = (maxX + minX) / 2 - (inset.left + width / 2) / k;
    const top = (maxY + minY) / 2 - (inset.top + height / 2) / k;
    const fix = frame === 'resume' && mapLocation();
    if (fix) centre = coordinates(fix);
    const focus =
      view.open && centre
        ? centre
        : { x: left + w / (2 * k), y: top + h / (2 * k) };
    const pixels = k * (view.open ? level : 1);
    // Extend the scrollable drawing past the ends when necessary. Otherwise
    // the browser clamps the scroll position near the start and finish.
    const x = Math.min(left, focus.x - w / (2 * pixels));
    const y = Math.min(top, focus.y - h / (2 * pixels));
    const right = Math.max(left + w / k, focus.x + w / (2 * pixels));
    const bottom = Math.max(top + h / k, focus.y + h / (2 * pixels));
    const dx = right - x,
      dy = bottom - y;
    svg.setAttribute('viewBox', [x, y, dx, dy].join(' '));
    drawing.style.width = Math.round(dx * pixels) + 'px';
    drawing.style.height = Math.round(dy * pixels) + 'px';
    place = (node, p) => {
      node.style.left = ((p.x - x) / dx) * 100 + '%';
      node.style.top = ((p.y - y) / dy) * 100 + '%';
    };
    for (const marker of markers) {
      if (!view.open) marker.node.remove();
      else {
        if (!marker.node.isConnected) drawing.append(marker.node);
        place(marker.node, marker);
      }
    }
    updateLocation();
    preview.onscroll = view.open
      ? () => {
          if (!view.open) return;
          centre = {
            x: x + (preview.scrollLeft + w / 2) / pixels,
            y: y + (preview.scrollTop + h / 2) / pixels
          };
        }
      : null;
    preview.scrollTo(
      (focus.x - x) * pixels - w / 2,
      (focus.y - y) * pixels - h / 2
    );
    find<HTMLButtonElement>('#zoom-in').disabled = level >= 16;
    find<HTMLButtonElement>('#zoom-out').disabled = level <= 1;
  }
  function zoom(next: number) {
    level = next;
    fit('resize');
  }
  find<HTMLButtonElement>('#zoom-in').onclick = () => zoom(level * 2);
  find<HTMLButtonElement>('#zoom-out').onclick = () => zoom(level / 2);
  fit();
  const observer = new ResizeObserver(() => fit('resize'));
  observer.observe(preview);
  return {
    fit,
    updateLocation,
    aspect,
    destroy() {
      observer.disconnect();
      preview.onscroll = null;
      find('#zoom-in').onclick = find('#zoom-out').onclick = null;
    }
  };
}

let loading: Promise<MapKit> | null;
/** Loads MapKit JS from Apple once; a failed load is forgotten, so the next time online tries again. */
function loadApple(token: string) {
  if (!loading)
    loading = new Promise((resolve, reject) => {
      const script = document.createElement('script');
      window.gpeeksMapReady = () => resolve(window.mapkit);
      script.dataset.token = token;
      script.dataset.libraries = 'full-map';
      script.dataset.callback = 'gpeeksMapReady';
      script.src = 'https://cdn.apple-mapkit.com/mk/6/mapkit.core.js';
      script.onerror = () => {
        loading = null;
        script.remove();
        reject(new Error('Apple Maps unavailable'));
      };
      document.head.append(script);
    });
  return loading;
}

/**
 * The online map with Apple Maps.
 *
 * The track is drawn in the dashboard colour on the card and in blue in the
 * full-screen map, which alone shows the waypoints and the rider.
 */
function drawApple(
  kit: MapKit,
  ride: Ride,
  aspect: number,
  points: MapPin[],
  select: Select,
  mapLocation: Location
) {
  const coordinate = (p: Coordinates) => new kit.Coordinate(p.lat, p.lon);
  const dashboardColor = getComputedStyle(find('#map-slot'))
    .getPropertyValue('--dashboard-track')
    .trim();
  const style = new kit.Style({
    strokeColor: dashboardColor,
    lineWidth: 4,
    lineCap: 'round',
    lineJoin: 'round'
  });
  const lines = ride.segments
    .filter((segment) => segment.length > 1)
    .map(
      (segment) => new kit.PolylineOverlay(segment.map(coordinate), { style })
    );
  const pins = points.map((label) => {
    const p = label.point;
    const pin = new kit.Annotation(coordinate(p), () => mapSymbol(label), {
      title: p.name,
      // MapKit anchors the bottom of the pill. Its stem ends on the coordinate.
      anchorOffset: new DOMPoint(0, 22),
      displayPriority: 1000,
      calloutEnabled: false
    });
    pin.addEventListener('select', () => {
      // MapKit ignores selection changes during the select event.
      // Clear it afterwards so the same pin can be tapped again.
      queueMicrotask(() => {
        pin.selected = false;
      });
      if (view.open) select(p);
    });
    return pin;
  });
  apple.hidden = false;
  const map = new kit.Map(apple, {
    showsUserLocation: false,
    showsUserLocationControl: false,
    showsMapTypeControl: false,
    showsZoomControl: false,
    showsCompass: 'hidden',
    showsScale: 'hidden',
    colorScheme: document.documentElement.dataset.theme
  });
  const typeControl = find('#map-type');
  const typeSelect = typeControl.querySelector('select')!;
  typeControl.hidden = false;
  typeSelect.value = map.mapType;
  typeSelect.onchange = () => {
    map.mapType = typeSelect.value;
  };
  map.addOverlays(lines);
  let fullScreen = false;
  let rider: Annotation | null;
  function updateLocation() {
    const fix = view.open && mapLocation();
    locate.hidden = !fix;
    if (!fix) {
      if (rider) map.removeAnnotations([rider]);
      rider = null;
    } else if (rider) rider.coordinate = coordinate(fix);
    else {
      rider = new kit.Annotation(coordinate(fix), riderDot, {
        title: 'Your location',
        anchorOffset: new DOMPoint(0, -10),
        enabled: false,
        calloutEnabled: false,
        displayPriority: 1000
      });
      map.addAnnotations([rider]);
    }
  }
  let camera: { centre: object; distance: number } | undefined;
  let afterResize: 'route' | number | undefined;
  let resizeFrame: number;
  let edge = 0;
  function insetControls() {
    // Keep Apple's attribution in the visible part of the full-screen map.
    const next = view.open ? (view.clientHeight - innerHeight) / 2 : 0;
    if (next === edge) return;
    edge = next;
    map.padding = new kit.Padding(edge, 0, edge, 0);
  }
  function fit(frame: Frame = 'route') {
    const opening = view.open && !fullScreen;
    if (opening) {
      // A quick reopen can skip the card's resize entirely. Observe afresh
      // so we still receive the full-screen size before restoring the zoom.
      observer.unobserve(apple);
      observer.observe(apple);
    }
    insetControls();
    updateLocation();
    if (view.open !== fullScreen) {
      fullScreen = view.open;
      for (const line of lines)
        line.style.strokeColor = fullScreen ? '#0678f9' : dashboardColor;
      if (pins.length) {
        if (fullScreen) map.addAnnotations(pins);
        else map.removeAnnotations(pins);
      }
    }
    if (view.open && frame === 'resume' && camera) {
      map.center = rider?.coordinate ?? camera.centre;
      if (opening) afterResize = camera.distance;
      return;
    }
    cancelAnimationFrame(resizeFrame);
    // MapKit still uses the card width until its first resize. Fit again at
    // full size on first open, or restore the saved distance on return.
    afterResize = opening ? 'route' : undefined;
    const visible = view.open ? [...lines, ...pins] : lines;
    if (frame === 'location' && rider) visible.push(rider);
    // A single MapKit padding argument sets only the top edge.
    const { top, right, bottom, left } = view.open
      ? mapInsets(points)
      : dashboardInsets(apple.clientWidth, apple.clientHeight, aspect);
    map.showItems(visible, {
      animate: false,
      padding: new kit.Padding(top - edge, right, bottom - edge, left)
    });
  }
  const observer = new ResizeObserver(() => {
    insetControls();
    if (view.open && fullScreen && afterResize !== undefined) {
      const target = afterResize;
      afterResize = undefined;
      // MapKit's own resize observer can run after ours in the same frame.
      resizeFrame = requestAnimationFrame(() => {
        if (!view.open) return;
        if (target === 'route') fit();
        else map.cameraDistance = target;
      });
    } else if (!view.open && !fullScreen) {
      cancelAnimationFrame(resizeFrame);
      resizeFrame = requestAnimationFrame(() => {
        if (!view.open) fit();
      });
    }
  });
  observer.observe(apple);
  fit();
  return {
    map,
    saveCamera() {
      camera = { centre: map.center, distance: map.cameraDistance };
    },
    fit,
    updateLocation,
    destroy() {
      typeSelect.onchange = null;
      cancelAnimationFrame(resizeFrame);
      observer.disconnect();
      map.destroy();
    }
  };
}

let onlineMap: ReturnType<typeof drawApple> | null;

/** Switches the Apple map between light and dark with the app's appearance. */
export function setMapTheme(theme: string) {
  if (onlineMap) onlineMap.map.colorScheme = theme;
}

/**
 * Shows the map of a ride and returns a function that removes it.
 *
 * The map moves between the dashboard card and the full-screen dialog as the
 * dialog opens and closes. It starts as the offline drawing and becomes the
 * Apple map once that has loaded. Only replacing the ride or losing
 * connectivity discards the Apple map; coming back online loads it again.
 * The rider's dot follows `positionEvents`.
 */
export function setRideMap(
  ride: Ride,
  visible: Waypoint[],
  select: Select,
  mapLocation: Location,
  positionEvents: EventTarget
) {
  const points = mapPins(ride, visible);
  view = find('#map-view');
  preview = find('#route-preview');
  apple = find('#apple-map');
  locate = find('#map-locate');
  const stage = find('#map-stage');
  const slot = find('#map-slot');
  let localMap: ReturnType<typeof drawPreview> | null;
  const renderer = () => onlineMap ?? localMap;
  let opened = false;
  let awaitingFix = false;
  const stopWaiting = () => {
    awaitingFix = false;
  };
  const gestures = ['pointerdown', 'wheel', 'keydown'];
  for (const event of gestures) view.addEventListener(event, stopWaiting, true);
  find('#fit-route').onclick = () => renderer()?.fit();
  locate.onclick = () => renderer()?.fit('location');
  function refresh() {
    if (view.open && awaitingFix && mapLocation()) {
      awaitingFix = false;
      renderer()?.fit('resume');
    } else renderer()?.updateLocation();
  }
  positionEvents.addEventListener('change', refresh);
  function syncMapView() {
    preview.inert = !view.open;
    if (view.open) {
      preview.removeAttribute('aria-hidden');
      view.append(stage);
      awaitingFix = opened && !mapLocation();
      renderer()?.fit(opened ? 'resume' : 'route');
      opened = true;
    } else {
      preview.setAttribute('aria-hidden', 'true');
      onlineMap?.saveCamera();
      slot.prepend(stage);
      renderer()?.fit();
    }
  }
  syncMapView();
  view.ontoggle = syncMapView;

  localMap = drawPreview(ride, points, select, mapLocation);
  const aspect = localMap.aspect;
  let disposed = false;
  function removeApple() {
    window.mapkit?.removeEventListener('error', onMapError);
    onlineMap?.destroy();
    onlineMap = null;
    apple.replaceChildren();
    find('#map-type').hidden = apple.hidden = true;
    find('#preview-tools').hidden = preview.hidden = false;
  }
  function fallback() {
    if (apple.hidden) return;
    removeApple();
    localMap?.destroy();
    localMap = drawPreview(ride, points, select, mapLocation);
  }
  function onMapError() {
    console.warn(
      'MapKit reported an error. Showing the GPX route without a basemap.'
    );
    fallback();
  }
  async function connect() {
    if (!__MAPKIT_TOKEN__) {
      if (__DEMO__)
        console.info(
          'MapKit disabled. Set GPEEKS_SIM_MAPKIT_TOKEN in Companion/.env.local to enable it.'
        );
      return;
    }
    if (!navigator.onLine || onlineMap) return;
    try {
      const kit = await loadApple(__MAPKIT_TOKEN__);
      if (disposed || !navigator.onLine || onlineMap) return;
      onlineMap = drawApple(kit, ride, aspect, points, select, mapLocation);
      kit.addEventListener('error', onMapError);
      localMap?.destroy();
      localMap = null;
      preview.replaceChildren();
      find('#preview-tools').hidden = preview.hidden = true;
    } catch {
      if (disposed) return;
      console.warn(
        'MapKit could not start. Showing the GPX route without a basemap.'
      );
      fallback();
    }
  }
  connect();
  window.addEventListener('online', connect);
  window.addEventListener('offline', fallback);
  return () => {
    view.ontoggle = null;
    for (const event of gestures)
      view.removeEventListener(event, stopWaiting, true);
    disposed = true;
    window.removeEventListener('online', connect);
    window.removeEventListener('offline', fallback);
    localMap?.destroy();
    removeApple();
    positionEvents.removeEventListener('change', refresh);
    locate.onclick = find('#fit-route').onclick = null;
  };
}
