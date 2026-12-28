/**
 * Draws the ride on a map, on the dashboard card and in the full-screen map.
 *
 * The dashboard always draws the GPX locally. The full-screen map can
 * use MapKit JS after opt-in. The local drawing stays available offline.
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
function marker(
  pin: MapPin,
  select: Select,
  button = document.createElement('button')
) {
  const { point } = pin;
  button.removeAttribute('aria-description');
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
  button.replaceChildren(mapSymbol(pin));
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
    updatePins() {
      pins.forEach(({ node }, index) => marker(points[index], select, node));
    },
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

/** Only the full-screen map connects to Apple, using its host's token. */
export function appleMapsToken() {
  return import.meta.env.MODE === 'website'
    ? window.frameElement?.getAttribute('data-mapkit-token')
    : __MAPKIT_TOKEN__;
}

interface Camera {
  centre: object;
  distance: number;
  mapType: string;
}

/** The online map exists only while the full-screen dialog is open. */
function drawApple(
  kit: MapKit,
  ride: Ride,
  points: MapPin[],
  select: Select,
  mapLocation: Location,
  camera?: Camera
) {
  const coordinate = (p: Coordinates) => new kit.Coordinate(p.lat, p.lon);
  const style = new kit.Style({
    strokeColor: '#0678f9',
    lineWidth: 4,
    lineCap: 'round',
    lineJoin: 'round'
  });
  const lines = ride.segments
    .filter((segment) => segment.length > 1)
    .map(
      (segment) => new kit.PolylineOverlay(segment.map(coordinate), { style })
    );
  function annotation(label: MapPin) {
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
  }
  let pins = points.map(annotation);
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
  if (camera) map.mapType = camera.mapType;
  typeSelect.value = map.mapType;
  typeSelect.onchange = () => {
    map.mapType = typeSelect.value;
  };
  map.addOverlays(lines);
  if (pins.length) map.addAnnotations(pins);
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
  let edge = 0;
  function insetControls() {
    // Keep Apple's attribution in the visible part of the full-screen map.
    const next = (view.clientHeight - innerHeight) / 2;
    if (next === edge) return;
    edge = next;
    map.padding = new kit.Padding(edge, 0, edge, 0);
  }
  function fit(frame: Frame = 'route') {
    if (!view.open) return;
    insetControls();
    updateLocation();
    if (frame === 'resume' && camera) {
      map.center = rider?.coordinate ?? camera.centre;
      map.cameraDistance = camera.distance;
      return;
    }
    const visible = [...lines, ...pins];
    if (frame === 'location' && rider) visible.push(rider);
    // A single MapKit padding argument sets only the top edge.
    const { top, right, bottom, left } = mapInsets(points);
    map.showItems(visible, {
      animate: false,
      padding: new kit.Padding(top - edge, right, bottom - edge, left)
    });
  }
  const observer = new ResizeObserver(insetControls);
  observer.observe(apple);
  fit(camera ? 'resume' : 'route');
  return {
    map,
    saveCamera() {
      return {
        centre: map.center,
        distance: map.cameraDistance,
        mapType: map.mapType
      };
    },
    fit,
    updateLocation,
    updatePins() {
      map.removeAnnotations(pins);
      pins = points.map(annotation);
      map.addAnnotations(pins);
    },
    destroy() {
      typeSelect.onchange = null;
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

/** Move the local drawing between the dashboard and the full-screen view.
 * Keep the last camera, never a live Apple map, when closing the dialog. */
export function setRideMap(
  ride: Ride,
  visible: Waypoint[],
  select: Select,
  mapLocation: Location,
  positionEvents: EventTarget,
  allowAppleMaps: boolean
) {
  const points = mapPins(ride, visible);
  view = find('#map-view');
  preview = find('#route-preview');
  apple = find('#apple-map');
  locate = find('#map-locate');
  const stage = find('#map-stage');
  const slot = find('#map-slot');
  let disposed = false;
  let camera: Camera | undefined;
  const localMap = drawPreview(ride, points, select, mapLocation);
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
  function updatePins() {
    mapPins(ride, visible).forEach((pin, index) => {
      points[index] = pin;
    });
    localMap.updatePins();
    onlineMap?.updatePins();
  }
  positionEvents.addEventListener('propertieschange', updatePins);
  positionEvents.addEventListener('change', refresh);
  function syncMapView() {
    preview.inert = !view.open;
    if (view.open) {
      preview.removeAttribute('aria-hidden');
      view.append(stage);
      awaitingFix = opened && !mapLocation();
      renderer()?.fit(opened ? 'resume' : 'route');
      opened = true;
      void connect();
    } else {
      preview.setAttribute('aria-hidden', 'true');
      if (onlineMap) camera = onlineMap.saveCamera();
      removeApple();
      slot.prepend(stage);
      renderer()?.fit();
    }
  }
  syncMapView();
  view.ontoggle = syncMapView;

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
    localMap.fit();
  }
  function onMapError() {
    console.warn(
      'MapKit reported an error. Showing the GPX route without a basemap.'
    );
    fallback();
  }
  async function connect() {
    const token = appleMapsToken();
    if (
      !allowAppleMaps ||
      !token ||
      disposed ||
      !view.open ||
      !navigator.onLine ||
      onlineMap
    )
      return;
    try {
      const kit = await loadApple(token);
      // Closing the map, replacing the ride or revoking access can happen
      // while the external script is still loading.
      if (disposed || !view.open || !navigator.onLine || onlineMap) return;
      onlineMap = drawApple(kit, ride, points, select, mapLocation, camera);
      kit.addEventListener('error', onMapError);
      find('#preview-tools').hidden = preview.hidden = true;
    } catch {
      if (disposed) return;
      console.warn(
        'MapKit could not start. Showing the GPX route without a basemap.'
      );
      fallback();
    }
  }
  window.addEventListener('online', connect);
  window.addEventListener('offline', fallback);
  return () => {
    view.ontoggle = null;
    for (const event of gestures)
      view.removeEventListener(event, stopWaiting, true);
    disposed = true;
    window.removeEventListener('online', connect);
    window.removeEventListener('offline', fallback);
    localMap.destroy();
    removeApple();
    positionEvents.removeEventListener('propertieschange', updatePins);
    positionEvents.removeEventListener('change', refresh);
    locate.onclick = find('#fit-route').onclick = null;
  };
}
