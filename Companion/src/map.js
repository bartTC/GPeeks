import { distanceText, integer } from './numbers.js';
import { currentPosition, mapLocation, positionEvents } from './location.js';
import { mapSymbol, riderDot } from './map-symbols.js';

const find = selector => document.querySelector(selector);
const view = find('#map-view');
const preview = find('#route-preview');
const apple = find('#apple-map');
const list = find('#map-points');
const detail = find('#map-detail');
const locate = find('#map-locate');
const listColors = {
  food: '#bd6400', water: '#007aff', shop: '#168348', toilet: '#997153',
  lodging: '#9741bb', camping: '#008280', checkpoint: '#df3737', summit: '#5856d6',
  danger: '#b46b00', parking: '#2666bf', ferry: '#1088ad', transport: '#d52a65',
  fuel: '#008677', other: '#727780'
};

function dashboardPadding(size) {
  return Math.min(32, Math.max(20, Math.round(size * 0.215)));
}

function element(tag, text) {
  const node = document.createElement(tag);
  if (text != null) node.textContent = text;
  return node;
}

export function duration(seconds) {
  const minutes = Math.round(seconds / 60);
  if (minutes < 60) return minutes + ' min';
  return integer(Math.floor(minutes / 60)) + ' h ' + minutes % 60 + ' min';
}

// Keep times comparable across midnight and mixed GPX offsets. GPX gives
// an offset, not a zone identifier, so use the start offset when available.
export function offsetMinutes(reference) {
  const zone = /([+-])(\d\d):?(\d\d)$/.exec(reference);
  return zone ? (zone[1] === '-' ? -1 : 1) * (Number(zone[2]) * 60 + Number(zone[3])) : 0;
}

function clock(seconds, reference) {
  return new Date((Math.round(seconds / 60) + offsetMinutes(reference)) * 60000).toLocaleString('en-GB', {
    day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit',
    timeZone: reference ? 'UTC' : undefined
  });
}

export function showDetails(session, point, timelineTime) {
  const { ride, plan } = session;
  const { distance, name, kind, cutoff, stop } = point;
  const live = currentPosition.forecast();
  const predicted = point.id === 'finish' ? live?.finish : live?.waypoints.find(row => row.id === point.id);
  const time = timelineTime ?? predicted ?? plan?.waypoints.find(row => row.id === point.id);
  const zone = ride.settings?.start || cutoff;
  const rough = predicted && live.approximate ? '≈ ' : '';
  const label = kind === 'other' ? 'Waypoint' : kind[0].toUpperCase() + kind.slice(1);
  find('#point-kind').textContent = label + ' · ' + (distance === null ? 'Off track' : distanceText(distance));
  find('#point-title').textContent = name;
  find('#point-title').classList.toggle('long-name', name.length > 50);
  find('#point-note').textContent = point.note;
  find('#point-note').hidden = !point.note;

  const data = find('#point-data');
  data.replaceChildren();
  function field(key, value, state) {
    const row = element('div');
    const dd = element('dd', value);
    if (state) dd.className = state;
    row.append(element('dt', key), dd);
    data.append(row);
  }
  const here = currentPosition.state.distance;
  if (distance !== null && here !== null && distance > here) {
    field('Along route', rough + distanceText(distance - here));
  }
  if (time?.arrival != null) {
    field(predicted ? 'Arrival' : 'Planned arrival', rough + clock(time.arrival, zone));
  } else if (time) {
    field('From start', duration(time.elapsed));
  }
  if (cutoff) field('Cut-off', clock(Date.parse(cutoff) / 1000, zone));
  if (point.unreadableCutoff) field('Invalid cut-off', point.unreadableCutoff);
  if (time?.margin != null) {
    field('Margin', rough + duration(Math.abs(time.margin)) + (time.margin < 0 ? ' late' : ''), time.state);
  }
  if (stop) {
    field('Planned break', duration(stop));
    if (time?.departure != null) field(predicted ? 'Departure' : 'Planned departure', rough + clock(time.departure, zone));
  }
  const leg = ride.legs.find(leg => leg.to === distance);
  if (leg) field('Leg', distanceText(leg.distance) + (leg.hasElevation ? ' · ↑ ' + integer(leg.ascent) + ' m' : ''));
  if (distance !== null) field('To finish', distanceText(ride.totalDistance - distance));
  if (point.elevation !== null) field('Elevation', integer(point.elevation) + ' m');
  if (point.endsStage) field('Stage end', 'Yes');
  if (kind === 'other' && point.symbol) field('Symbol', point.symbol);
  field('Coordinates', point.lat.toFixed(5) + ', ' + point.lon.toFixed(5));
  const query = new URLSearchParams({ ll: [point.lat, point.lon].join(','), q: name });
  find('#open-apple').href = 'https://maps.apple.com/?' + query;
  detail.showModal();
  detail.scrollTop = 0;
}

function marker(point, select, index) {
  const button = element('button');
  button.setAttribute('aria-label', point.name);
  if (index == null) button.append(mapSymbol(point.kind));
  else {
    const dot = element('span', integer(index + 1));
    dot.className = 'pin-dot';
    dot.style.setProperty('--pin', listColors[point.kind]);
    button.append(dot);
  }
  button.onclick = () => select(point);
  return button;
}

// An offline drawing of the GPX only. Native scrolling handles panning.
function drawPreview(ride, points, select) {
  const drawing = element('div');
  drawing.className = 'route-drawing';
  const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
  svg.setAttribute('aria-hidden', 'true');
  drawing.append(svg);
  const origin = ride.points[0];
  const scale = Math.cos(origin.lat * Math.PI / 180);
  let minX = 0, minY = 0, maxX = 0, maxY = 0;
  function coordinates(p) {
    const x = ((p.lon - origin.lon + 540) % 360 - 180) * scale;
    const y = origin.lat - p.lat;
    return { x, y };
  }
  function project(p) {
    const { x, y } = coordinates(p);
    minX = Math.min(minX, x);
    maxX = Math.max(maxX, x);
    minY = Math.min(minY, y);
    maxY = Math.max(maxY, y);
    return { x, y };
  }
  const lines = ride.segments.map(segment => {
    const path = document.createElementNS(svg.namespaceURI, 'polyline');
    svg.append(path);
    return { path, locations: segment.map(project) };
  });
  const ends = [origin, ride.points.at(-1)].map(p => {
    const node = element('i');
    node.className = 'route-end';
    return { node, ...project(p) };
  });
  const trackBounds = { minX, minY, maxX, maxY };
  const pins = points.map(p => {
    const node = marker(p, select);
    node.className = 'map-pin';
    return { node, ...project(p) };
  });
  const allBounds = { minX, minY, maxX, maxY };
  const markers = [...ends, ...pins];
  preview.replaceChildren(drawing);

  const dot = riderDot();
  let place;
  function updateLocation() {
    const fix = view.open && mapLocation();
    locate.hidden = !fix;
    if (!fix || !place) return dot.remove();
    place(dot, coordinates(fix));
    if (!dot.isConnected) drawing.append(dot);
  }
  function fit(includeRider = false) {
    const w = preview.clientWidth, h = preview.clientHeight;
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
    const width = w - (view.open ? 72 : 2 * dashboardPadding(w));
    const height = h - (view.open ? 96 : 2 * dashboardPadding(h));
    const k = Math.min(width / Math.max(1e-8, maxX - minX), height / Math.max(1e-8, maxY - minY));
    const left = (w - (maxX + minX) * k) / 2;
    const top = (h - (maxY + minY) * k) / 2;
    svg.setAttribute('viewBox', '0 0 ' + w + ' ' + h);
    for (const { path, locations } of lines) {
      path.setAttribute('points', locations.map(p => [left + p.x * k, top + p.y * k].join(',')).join(' '));
    }
    place = (node, { x, y }) => {
      node.style.left = (left + x * k) / w * 100 + '%';
      node.style.top = (top + y * k) / h * 100 + '%';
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
  function zoom(next) {
    const x = (preview.scrollLeft + preview.clientWidth / 2) * next / level;
    const y = (preview.scrollTop + preview.clientHeight / 2) * next / level;
    level = next;
    drawing.style.width = drawing.style.height = level * 100 + '%';
    preview.scrollTo(x - preview.clientWidth / 2, y - preview.clientHeight / 2);
    find('#zoom-in').disabled = level >= 16;
    find('#zoom-out').disabled = level <= 1;
  }
  find('#zoom-in').onclick = () => zoom(level * 2);
  find('#zoom-out').onclick = () => zoom(level / 2);
  fit();
  const observer = new ResizeObserver(() => fit());
  observer.observe(preview);
  return { fit, updateLocation, destroy: () => observer.disconnect() };
}

let loading;
function loadApple(token) {
  if (!loading) loading = new Promise((resolve, reject) => {
    const script = element('script');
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

function drawApple(kit, ride, points, select) {
  const coordinate = p => new kit.Coordinate(p.lat, p.lon);
  const dashboardColor = getComputedStyle(find('#map-slot')).getPropertyValue('--dashboard-track').trim();
  const style = new kit.Style({ strokeColor: dashboardColor, lineWidth: 4, lineCap: 'round', lineJoin: 'round' });
  const lines = ride.segments.filter(segment => segment.length > 1)
    .map(segment => new kit.PolylineOverlay(segment.map(coordinate), { style }));
  const pins = points.map(p => {
    const pin = new kit.Annotation(coordinate(p), () => mapSymbol(p.kind), {
      title: p.name, anchorOffset: new DOMPoint(0, -16), calloutEnabled: false
    });
    pin.addEventListener('select', () => {
      pin.selected = false;
      if (view.open) select(p);
    });
    return pin;
  });
  apple.hidden = false;
  const map = new kit.Map(apple, {
    showsUserLocation: false, colorScheme: document.documentElement.dataset.theme
  });
  map.addOverlays(lines);
  let fullScreen = false;
  let rider;
  function updateLocation() {
    const fix = view.open && mapLocation();
    locate.hidden = !fix;
    if (!fix) {
      if (rider) map.removeAnnotations([rider]);
      rider = null;
    } else if (rider) rider.coordinate = coordinate(fix);
    else {
      rider = new kit.Annotation(coordinate(fix), riderDot, {
        title: 'Your location', anchorOffset: new DOMPoint(0, -10),
        enabled: false, calloutEnabled: false, displayPriority: 1000
      });
      map.addAnnotations([rider]);
    }
  }
  function fit(includeRider = false) {
    updateLocation();
    if (view.open !== fullScreen) {
      fullScreen = view.open;
      for (const line of lines) line.style.strokeColor = fullScreen ? '#0678f9' : dashboardColor;
      if (pins.length) {
        if (fullScreen) map.addAnnotations(pins);
        else map.removeAnnotations(pins);
      }
    }
    const visible = view.open ? [...lines, ...pins] : lines;
    if (includeRider && rider) visible.push(rider);
    // A single MapKit padding argument sets only the top edge.
    const inset = view.open ? 36 : dashboardPadding(apple.clientHeight);
    map.showItems(visible, {
      animate: false, padding: new kit.Padding(inset, inset, inset, inset)
    });
  }
  const observer = new ResizeObserver(() => fit());
  observer.observe(apple);
  fit();
  return { map, fit, updateLocation, destroy() { observer.disconnect(); map.destroy(); } };
}

function showList(session, points) {
  const rows = points.map((point, index) => {
    const row = element('div');
    row.className = 'waypoint-row';
    const pin = marker(point, p => showDetails(session, p), index);
    const label = element('span', point.name);
    const meta = element('small', point.distance === null ? 'Off track' : distanceText(point.distance));
    row.append(pin, label, meta);
    return row;
  });
  find('#map-list').replaceChildren(...rows);
  list.showModal();
  list.scrollTop = 0;
}

let onlineMap;
let releaseMap;

export function setMapTheme(theme) {
  if (onlineMap) onlineMap.map.colorScheme = theme;
}

// Move the same map between the card and the full-screen dialog. Only
// replacing the ride or losing connectivity discards the Apple map.
export function setRideMap(session) {
  releaseMap?.();
  const { ride } = session;
  const points = ride.waypoints.filter(p => !p.hidden);
  const select = point => showDetails(session, point);
  const stage = find('#map-stage');
  const slot = find('#map-slot');
  find('#map-title').textContent = ride.name;
  find('#map-stats').textContent = distanceText(ride.totalDistance) +
    (ride.hasElevation ? ' · ↑ ' + integer(ride.ascent) + ' m' : '');
  find('#waypoints span').textContent = integer(points.length);
  find('#ride-points b').textContent = integer(points.length);
  for (const id of ['#waypoints', '#ride-points']) {
    find(id).disabled = !points.length;
    find(id).onclick = () => showList(session, points);
  }
  list.onclose = () => find('#map-list').replaceChildren();

  let localMap;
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

  localMap = drawPreview(ride, points, select);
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
    localMap = drawPreview(ride, points, select);
  }
  async function connect() {
    if (!__MAPKIT_TOKEN__ || !navigator.onLine || onlineMap) return;
    try {
      const kit = await loadApple(__MAPKIT_TOKEN__);
      if (disposed || !navigator.onLine || onlineMap) return;
      onlineMap = drawApple(kit, ride, points, select);
      kit.addEventListener('error', fallback);
      localMap.destroy();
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
  releaseMap = () => {
    disposed = true;
    window.removeEventListener('online', connect);
    window.removeEventListener('offline', fallback);
    localMap?.destroy();
    removeApple();
    positionEvents.removeEventListener('change', refresh);
    locate.onclick = find('#fit-route').onclick = null;
  };
}
