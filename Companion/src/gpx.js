export function inspectGPX(xml) {
  if (/<!DOCTYPE/i.test(xml)) return null;
  const doc = new DOMParser().parseFromString(xml, 'application/xml');
  const root = doc.documentElement;
  if (root.localName !== 'gpx' || doc.querySelector('parsererror')) return null;
  const children = (parent, name) => Array.from(parent.children).filter(
    child => child.localName === name && child.namespaceURI === root.namespaceURI
  );
  function coordinate(point, name, limit) {
    const value = point.getAttribute(name)?.trim();
    return !!value && /^[+-]?(?:\d+\.?\d*|\.\d+)$/.test(value) && Math.abs(Number(value)) <= limit;
  }
  function count(groups, pointName) {
    let count = 0;
    for (const group of groups) {
      const points = children(group, pointName);
      if (points.length >= 2 && points.every(point =>
        coordinate(point, 'lat', 90) && coordinate(point, 'lon', 180))) count += points.length;
    }
    return count;
  }
  const segments = children(root, 'trk').flatMap(track => children(track, 'trkseg'));
  const track = count(segments, 'trkpt');
  const points = track || count(children(root, 'rte'), 'rtept');
  if (!points) return null;
  const waypoints = children(root, 'wpt').length;
  return { points, kind: track ? 'track' : 'route', waypoints };
}
