import { currentPosition } from './location.js';

const find = selector => document.querySelector(selector);
const view = find('#map-view');
const preview = find('#route-preview');
const apple = find('#apple-map');
const list = find('#map-points');
const detail = find('#map-detail');
const colors = {
  food: '#bd6400', water: '#007aff', shop: '#168348', toilet: '#997153',
  lodging: '#9741bb', camping: '#008280', checkpoint: '#df3737', summit: '#5856d6',
  danger: '#b46b00', parking: '#2666bf', ferry: '#1088ad', transport: '#d52a65',
  fuel: '#008677', other: '#727780'
};

function element(tag, text) {
  const node = document.createElement(tag);
  if (text != null) node.textContent = text;
  return node;
}

function length(m) {
  return m < 1000 ? Math.round(m) + ' m' : (m / 1000).toFixed(1) + ' km';
}

function duration(seconds) {
  const minutes = Math.round(seconds / 60);
  if (minutes < 60) return minutes + ' min';
  return Math.floor(minutes / 60) + ' h ' + minutes % 60 + ' min';
}

// Keep times comparable across midnight and mixed GPX offsets. GPX gives
// an offset, not a zone identifier, so use the start offset when available.
function clock(seconds, reference) {
  const zone = /([+-])(\d\d):?(\d\d)$/.exec(reference);
  const minutes = zone ? (zone[1] === '-' ? -1 : 1) * (Number(zone[2]) * 60 + Number(zone[3])) : 0;
  return new Date((Math.round(seconds / 60) + minutes) * 60000).toLocaleString('en-GB', {
    day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit',
    timeZone: reference ? 'UTC' : undefined
  });
}

function showDetails(session, point) {
  const { ride, plan } = session;
  const { distance, name, kind, cutoff, stop } = point;
  const live = currentPosition.forecast();
  const predicted = live?.waypoints.find(row => row.id === point.id);
  const time = predicted ?? plan?.waypoints.find(row => row.id === point.id);
  const zone = ride.settings?.start || cutoff;
  const rough = predicted && live.approximate ? '≈ ' : '';
  const label = kind === 'other' ? 'Waypoint' : kind[0].toUpperCase() + kind.slice(1);
  find('#point-kind').textContent = label + ' · ' + (distance === null ? 'Off track' : length(distance));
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
    field('Along route', rough + length(distance - here));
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
  if (leg) field('Leg', length(leg.distance) + (leg.hasElevation ? ' · ↑ ' + Math.round(leg.ascent) + ' m' : ''));
  if (distance !== null) field('To finish', length(ride.totalDistance - distance));
  if (point.elevation !== null) field('Elevation', Math.round(point.elevation) + ' m');
  if (point.endsStage) field('Stage end', 'Yes');
  if (kind === 'other' && point.symbol) field('Symbol', point.symbol);
  field('Coordinates', point.lat.toFixed(5) + ', ' + point.lon.toFixed(5));
  const query = new URLSearchParams({ ll: [point.lat, point.lon].join(','), q: name });
  find('#open-apple').href = 'https://maps.apple.com/?' + query;
  detail.showModal();
  detail.scrollTop = 0;
}

function marker(point, index, select) {
  const button = element('button');
  button.setAttribute('aria-label', point.name);
  const dot = element('span', index + 1);
  dot.className = 'pin-dot';
  dot.style.setProperty('--pin', colors[point.kind]);
  button.append(dot);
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
  function project(p) {
    const x = ((p.lon - origin.lon + 540) % 360 - 180) * scale;
    const y = origin.lat - p.lat;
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
  const pins = points.map((p, index) => {
    const node = marker(p, index, select);
    node.className = 'map-pin';
    return { node, ...project(p) };
  });
  for (const { node } of [...ends, ...pins]) drawing.append(node);
  preview.replaceChildren(drawing);

  function fit() {
    const w = preview.clientWidth, h = preview.clientHeight;
    if (!w || !h) return;
    const width = w - (view.open ? 72 : 48);
    const height = h - (view.open ? 96 : 36);
    const k = Math.min(width / Math.max(1e-8, maxX - minX), height / Math.max(1e-8, maxY - minY));
    const left = (w - (maxX + minX) * k) / 2;
    const top = (h - (maxY + minY) * k) / 2;
    svg.setAttribute('viewBox', '0 0 ' + w + ' ' + h);
    for (const { path, locations } of lines) {
      path.setAttribute('points', locations.map(p => [left + p.x * k, top + p.y * k].join(',')).join(' '));
    }
    for (const { node, x, y } of [...ends, ...pins]) {
      node.style.left = (left + x * k) / w * 100 + '%';
      node.style.top = (top + y * k) / h * 100 + '%';
    }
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
  const observer = new ResizeObserver(fit);
  observer.observe(preview);
  return { fit, destroy: () => observer.disconnect() };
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
  const style = new kit.Style({ strokeColor: '#0678f9', lineWidth: 4, lineCap: 'round', lineJoin: 'round' });
  const lines = ride.segments.filter(segment => segment.length > 1)
    .map(segment => new kit.PolylineOverlay(segment.map(coordinate), { style }));
  const pins = points.map((p, index) => {
    const pin = new kit.MarkerAnnotation(coordinate(p), {
      title: p.name, color: colors[p.kind], glyphText: String(index + 1), calloutEnabled: false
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
  map.addAnnotations(pins);
  const fit = () => map.showItems([...lines, ...pins], { animate: false, padding: new kit.Padding(view.open ? 36 : 14) });
  const observer = new ResizeObserver(fit);
  observer.observe(apple);
  fit();
  return { map, fit, destroy() { observer.disconnect(); map.destroy(); } };
}

function showList(session, points, timeline) {
  const { ride } = session;
  const rows = points.map((point, index) => {
    const row = element('div');
    row.className = 'waypoint-row';
    const pin = marker(point, index, p => showDetails(session, p));
    const label = element('span', point.name);
    const info = [point.distance === null ? 'Off track' : length(point.distance)];
    if (timeline && point.cutoff) info.push('Cut-off ' + point.cutoff.slice(11, 16));
    if (timeline && point.stop) info.push(duration(point.stop) + ' break');
    const meta = element('small', info.join(' · '));
    if (timeline) label.append(meta);
    row.append(pin, label);
    if (!timeline) row.append(meta);
    return row;
  });
  if (timeline) {
    function endpoint(name, distance) {
      const row = element('div');
      row.className = 'endpoint';
      row.append(element('b', name), element('small', length(distance)));
      return row;
    }
    rows.reverse();
    rows.unshift(endpoint('Finish', ride.totalDistance));
    rows.push(endpoint('Start', 0));
  }
  find('#list-title').textContent = timeline ? 'Timeline' : 'Waypoints';
  find('#map-list').classList.toggle('timeline', timeline);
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
  find('#map-stats').textContent = length(ride.totalDistance) +
    (ride.hasElevation ? ' · ↑ ' + Math.round(ride.ascent) + ' m' : '');
  find('#waypoints span').textContent = points.length;
  find('#ride-points b').textContent = points.length;
  for (const id of ['#waypoints', '#ride-points']) {
    find(id).disabled = !points.length;
    find(id).onclick = () => showList(session, points, false);
  }
  find('#timeline').onclick = () => showList(session, points, true);
  list.onclose = () => find('#map-list').replaceChildren();

  let localMap;
  const fit = () => (onlineMap ?? localMap)?.fit();
  find('#fit-route').onclick = fit;
  function collapse() {
    preview.inert = true;
    preview.setAttribute('aria-hidden', 'true');
    slot.prepend(stage);
    fit();
  }
  collapse();
  view.onclose = collapse;
  find('#map-open').onclick = () => {
    preview.inert = false;
    preview.removeAttribute('aria-hidden');
    find('#waypoints').before(stage);
    view.showModal();
    fit();
  };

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
    find('#fit-route').onclick = null;
  };
}
