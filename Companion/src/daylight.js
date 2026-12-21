// Same solar elevation and civil twilight thresholds as Sun.swift and DaylightPlan.swift.
function elevation(seconds, { lat, lon }) {
  const rad = Math.PI / 180;
  const { sin, cos, asin, atan2 } = Math;
  const days = seconds / 86400 - 10957.5;
  const anomaly = (357.529 + 0.98560028 * days) * rad;
  const longitude = (280.459 + 0.98564736 * days + 1.915 * sin(anomaly) + .020 * sin(2 * anomaly)) * rad;
  const tilt = (23.439 - .00000036 * days) * rad;
  const ascension = atan2(cos(tilt) * sin(longitude), cos(longitude));
  const declination = asin(sin(tilt) * sin(longitude));
  const angle = ((18.697374558 + 24.06570982441908 * days) * 15 + lon) * rad - ascension;
  return asin(sin(lat * rad) * sin(declination) + cos(lat * rad) * cos(declination) * cos(angle)) / rad;
}

function at(points, distance) {
  let lo = 0, hi = points.length - 1;
  while (hi > lo + 1) {
    const mid = (lo + hi) >> 1;
    if (points[mid].distance < distance) lo = mid;
    else hi = mid;
  }
  const a = points[lo], b = points[hi];
  const fraction = (distance - a.distance) / (b.distance - a.distance || 1);
  return {
    lat: a.lat + (b.lat - a.lat) * fraction,
    lon: a.lon + ((b.lon - a.lon + 540) % 360 - 180) * fraction
  };
}

const paths = {
  Sunset: 'M2 17h20M4 20h16M6 17a6 6 0 0 1 12 0M12 2v6m-3-3 3 3 3-3M3 9l2 2m16-2-2 2',
  Nightfall: 'M20.5 15A9 9 0 0 1 9 3.5 9 9 0 1 0 20.5 15ZM17 3v6m-3-3h6',
  Dawn: 'M2 18h20M5 21h14M7 18a5 5 0 0 1 10 0M12 4v5M3 9l3 3m15-3-3 3',
  Sunrise: 'M2 17h20M4 20h16M6 17a6 6 0 0 1 12 0M12 8V2M9 5l3-3 3 3M3 9l2 2m16-2-2 2'
};

// Interpolate time between forecast points, including a stationary interval
// at each stop. The time axis runs upwards from start to finish.
export function sunlight(points, samples) {
  const events = [];
  let previous;
  let start;
  function sample(time, distance, y) {
    const height = elevation(time, at(points, distance));
    start ??= height;
    if (previous) {
      for (const limit of [-.833, -6]) {
        if ((height < limit) === (previous.height < limit)) continue;
        const f = (limit - previous.height) / (height - previous.height);
        const rising = height > previous.height;
        const soft = limit === -6;
        events.push({
          name: soft ? (rising ? 'Dawn' : 'Nightfall') : (rising ? 'Sunrise' : 'Sunset'),
          time: previous.time + (time - previous.time) * f,
          y: previous.y + (y - previous.y) * f, soft
        });
      }
    }
    previous = { time, height, y };
  }
  for (let i = 0; i < samples.length; i++) {
    const end = samples[i], from = samples[i - 1] ?? end;
    // Bound the cost of malformed files with extremely long stops.
    const steps = Math.max(1, Math.min(2880, Math.ceil((end.time - from.time) / 300)));
    for (let j = 1; j <= steps; j++) {
      const lerp = key => from[key] + (end[key] - from[key]) * j / steps;
      sample(lerp('time'), lerp('distance'), lerp('y'));
    }
  }
  return { start, end: previous?.height, events: events.sort((a, b) => a.y - b.y) };
}

export function paintDaylight(layer, points, samples, height, clock) {
  layer.replaceChildren();
  layer.style.height = height + 'px';
  layer.style.background = '';
  if (samples.length < 2) return;
  const { start, end, events } = sunlight(points, samples);
  const amber = 'light-dark(#ffe3bf,#4c3021)';
  const colour = angle => angle < -6 ? 'var(--night)' : angle < -.833 ? amber : 'var(--paper)';
  const stops = [colour(end) + ' 0px'];
  let last = 0;
  const paired = (a, b) => a === 'Sunrise' && b === 'Dawn' || a === 'Nightfall' && b === 'Sunset';
  let prior;
  for (const [i, event] of events.entries()) {
    const { name, time, soft, y } = event;
    const prev = events[i - 1];
    const next = events[i + 1];
    if (paired(prev?.name, name)) {
      stops.push('light-dark(#f3d9db,#40283b) ' + (prev.y + y) / 2 + 'px');
    }
    if (name === 'Sunset') stops.push(amber + ' ' + y + 'px', 'var(--paper) ' + (y + 60) + 'px');
    else if (name === 'Sunrise') stops.push('var(--paper) ' + (y - 60) + 'px', amber + ' ' + y + 'px');
    else stops.push('var(--night) ' + y + 'px');

    // Keep adjacent labels readable even when dusk falls during a short row.
    const offset = paired(name, next?.name) ? -Math.max(0, 76 - (next.y - y)) / 2 :
      paired(prev?.name, name) ? Math.max(0, 76 - (y - prev.y)) / 2 : 0;
    const centre = Math.max(last + 35, y + offset);
    if (centre + 31 > height) continue;
    const tag = document.createElement('span');
    tag.className = 'solar' + (soft ? ' soft' : '');
    tag.style.top = centre + 'px';
    tag.setAttribute('role', 'img');
    tag.setAttribute('aria-label', name + ' ' + clock(time));
    tag.innerHTML = '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="' + paths[name] + '"/></svg>';
    tag.append(clock(time));
    if (paired(prior, name)) {
      const dots = document.createElement('span');
      dots.className = 'solar-link';
      dots.style.top = last + 'px';
      dots.style.height = centre - last - 31 + 'px';
      layer.append(dots);
    }
    layer.append(tag);
    last = centre + 31;
    prior = name;
  }
  stops.push(colour(start) + ' 100%');
  layer.style.background = 'linear-gradient(' + stops.join(',') + ')';
}
