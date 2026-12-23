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
import { mapSymbol, riderDot } from './map-symbols.ts';

type Select = (point: Waypoint) => void;
type Location = () => Coordinates | null;
const find = <T extends HTMLElement = HTMLElement>(selector: string) =>
  document.querySelector<T>(selector)!;
let view: HTMLDialogElement,
  preview: HTMLElement,
  apple: HTMLElement,
  locate: HTMLButtonElement;
/** The colour of each waypoint kind in the waypoint list. */
export const listColors = {
  food: '#bd6400',
  water: '#007aff',
  shop: '#168348',
  toilet: '#997153',
  lodging: '#9741bb',
  camping: '#008280',
  checkpoint: '#df3737',
  summit: '#5856d6',
  danger: '#b46b00',
  parking: '#2666bf',
  ferry: '#1088ad',
  transport: '#d52a65',
  fuel: '#008677',
  other: '#727780'
};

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
function marker(point: Waypoint, select: Select) {
  const button = document.createElement('button');
  button.setAttribute('aria-label', point.name);
  button.append(mapSymbol(point.kind));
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
  points: Waypoint[],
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
  const lines = ride.segments.map((segment) => {
    const path = document.createElementNS(svg.namespaceURI, 'polyline');
    svg.append(path);
    return { path, locations: segment.map(project) };
  });
  const ends = [origin, ride.points.at(-1)!].map((p) => {
    const node = document.createElement('i');
    node.className = 'route-end';
    return { node, ...project(p) };
  });
  const trackBounds = { minX, minY, maxX, maxY };
  const aspect = Math.max(1e-8, maxX - minX) / Math.max(1e-8, maxY - minY);
  const pins = points.map((p) => {
    const node = marker(p, select);
    node.className = 'map-pin';
    return { node, ...project(p) };
  });
  const allBounds = { minX, minY, maxX, maxY };
  const markers = [...ends, ...pins];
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
  function fit(includeRider = false) {
    const w = preview.clientWidth,
      h = preview.clientHeight;
    if (!w || !h) return;
    let { minX, minY, maxX, maxY } = view.open ? allBounds : trackBounds;
    const fix = includeRider && mapLocation();
    if (fix) {
      const { x, y } = coordinates(fix);
      minX = Math.min(minX, x);
      maxX = Math.max(maxX, x);
      minY = Math.min(minY, y);
      maxY = Math.max(maxY, y);
    }
    const inset = view.open
      ? { top: 48, right: 36, bottom: 48, left: 36 }
      : dashboardInsets(w, h, aspect);
    const width = w - inset.left - inset.right;
    const height = h - inset.top - inset.bottom;
    const k = Math.min(
      width / Math.max(1e-8, maxX - minX),
      height / Math.max(1e-8, maxY - minY)
    );
    const left = inset.left + (width - (maxX + minX) * k) / 2;
    const top = inset.top + (height - (maxY + minY) * k) / 2;
    svg.setAttribute('viewBox', '0 0 ' + w + ' ' + h);
    for (const { path, locations } of lines) {
      path.setAttribute(
        'points',
        locations
          .map((p) => [left + p.x * k, top + p.y * k].join(','))
          .join(' ')
      );
    }
    place = (node, { x, y }) => {
      node.style.left = ((left + x * k) / w) * 100 + '%';
      node.style.top = ((top + y * k) / h) * 100 + '%';
    };
    for (const marker of markers) {
      if (!view.open) marker.node.remove();
      else {
        if (!marker.node.isConnected) drawing.append(marker.node);
        place(marker.node, marker);
      }
    }
    updateLocation();
    zoom(1);
  }
  let level = 1;
  function zoom(next: number) {
    const x = ((preview.scrollLeft + preview.clientWidth / 2) * next) / level;
    const y = ((preview.scrollTop + preview.clientHeight / 2) * next) / level;
    level = next;
    drawing.style.width = drawing.style.height = level * 100 + '%';
    preview.scrollTo(x - preview.clientWidth / 2, y - preview.clientHeight / 2);
    find<HTMLButtonElement>('#zoom-in').disabled = level >= 16;
    find<HTMLButtonElement>('#zoom-out').disabled = level <= 1;
  }
  find<HTMLButtonElement>('#zoom-in').onclick = () => zoom(level * 2);
  find<HTMLButtonElement>('#zoom-out').onclick = () => zoom(level / 2);
  fit();
  const observer = new ResizeObserver(() => fit());
  observer.observe(preview);
  return { fit, updateLocation, aspect, destroy: () => observer.disconnect() };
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
  points: Waypoint[],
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
  const pins = points.map((p) => {
    const pin = new kit.Annotation(coordinate(p), () => mapSymbol(p.kind), {
      title: p.name,
      anchorOffset: new DOMPoint(0, -16),
      calloutEnabled: false
    });
    pin.addEventListener('select', () => {
      pin.selected = false;
      if (view.open) select(p);
    });
    return pin;
  });
  apple.hidden = false;
  const map = new kit.Map(apple, {
    showsUserLocation: false,
    colorScheme: document.documentElement.dataset.theme
  });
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
  function fit(includeRider = false) {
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
    const visible = view.open ? [...lines, ...pins] : lines;
    if (includeRider && rider) visible.push(rider);
    // A single MapKit padding argument sets only the top edge.
    const { top, right, bottom, left } = view.open
      ? { top: 36, right: 36, bottom: 36, left: 36 }
      : dashboardInsets(apple.clientWidth, apple.clientHeight, aspect);
    map.showItems(visible, {
      animate: false,
      padding: new kit.Padding(top, right, bottom, left)
    });
  }
  const observer = new ResizeObserver(() => fit());
  observer.observe(apple);
  fit();
  return {
    map,
    fit,
    updateLocation,
    destroy() {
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
  points: Waypoint[],
  select: Select,
  mapLocation: Location,
  positionEvents: EventTarget
) {
  view = find('#map-view');
  preview = find('#route-preview');
  apple = find('#apple-map');
  locate = find('#map-locate');
  const stage = find('#map-stage');
  const slot = find('#map-slot');
  let localMap: ReturnType<typeof drawPreview> | null;
  const fit = () => (onlineMap ?? localMap)?.fit();
  find('#fit-route').onclick = fit;
  locate.onclick = () => (onlineMap ?? localMap)?.fit(true);
  const refresh = () => (onlineMap ?? localMap)?.updateLocation();
  positionEvents.addEventListener('change', refresh);
  function syncMapView() {
    preview.inert = !view.open;
    if (view.open) {
      preview.removeAttribute('aria-hidden');
      find('#waypoints').before(stage);
    } else {
      preview.setAttribute('aria-hidden', 'true');
      slot.prepend(stage);
    }
    fit();
  }
  syncMapView();
  view.ontoggle = syncMapView;

  localMap = drawPreview(ride, points, select, mapLocation);
  const aspect = localMap.aspect;
  let disposed = false;
  function removeApple() {
    window.mapkit?.removeEventListener('error', fallback);
    onlineMap?.destroy();
    onlineMap = null;
    apple.replaceChildren();
    apple.hidden = true;
    find('#preview-tools').hidden = preview.hidden = false;
  }
  function fallback() {
    if (apple.hidden) return;
    removeApple();
    localMap?.destroy();
    localMap = drawPreview(ride, points, select, mapLocation);
  }
  async function connect() {
    if (!__MAPKIT_TOKEN__ || !navigator.onLine || onlineMap) return;
    try {
      const kit = await loadApple(__MAPKIT_TOKEN__);
      if (disposed || !navigator.onLine || onlineMap) return;
      onlineMap = drawApple(kit, ride, aspect, points, select, mapLocation);
      kit.addEventListener('error', fallback);
      localMap?.destroy();
      localMap = null;
      preview.replaceChildren();
      find('#preview-tools').hidden = preview.hidden = true;
    } catch {
      if (!disposed) fallback();
    }
  }
  connect();
  window.addEventListener('online', connect);
  window.addEventListener('offline', fallback);
  return () => {
    view.ontoggle = null;
    disposed = true;
    window.removeEventListener('online', connect);
    window.removeEventListener('offline', fallback);
    localMap?.destroy();
    removeApple();
    positionEvents.removeEventListener('change', refresh);
    locate.onclick = find('#fit-route').onclick = null;
  };
}
