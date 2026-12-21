// FileReader honours the byte order mark in UTF-16 exports. Blob.text() assumes UTF-8.
export function readGPX(file) {
  return new Promise((resolve, reject) => {
    const reader = new FileReader();
    reader.onload = () => resolve(reader.result);
    reader.onerror = () => reject(reader.error);
    reader.readAsText(file);
  });
}

export function inspectGPX(xml) {
  if (/<!DOCTYPE/i.test(xml)) return null;
  const doc = new DOMParser().parseFromString(xml, 'application/xml');
  const root = doc.documentElement;
  if (root.localName !== 'gpx' || doc.querySelector('parsererror')) return null;
  const children = (parent, name, namespace = root.namespaceURI) =>
    Array.from(parent.children).filter(child => child.localName === name && child.namespaceURI === namespace);

  function coordinate(point, name, limit) {
    const value = point.getAttribute(name)?.trim();
    return !!value && /^[+-]?(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?$/.test(value) && Math.abs(Number(value)) <= limit;
  }
  const located = point => coordinate(point, 'lat', 90) && coordinate(point, 'lon', 180);

  // As on the Mac, keep usable points from incomplete segments and prefer a
  // track over the planning route. Never join separate singletons into a line.
  const segments = children(root, 'trk').flatMap(track => children(track, 'trkseg'));
  const lengths = (groups, name) => groups.map(group => children(group, name).filter(located).length);
  const tracks = lengths(segments, 'trkpt');
  const hasTrack = tracks.some(count => count > 0);
  const counts = hasTrack ? tracks : lengths(children(root, 'rte'), 'rtept');
  const points = counts.reduce((total, count) => total + count, 0);
  if (!points) return null;

  const hidden = children(root, 'metadata')
    .flatMap(metadata => children(metadata, 'extensions'))
    .flatMap(extensions => children(extensions, 'hidden', 'urn:gpeeks:gpx:1'));
  const waypoints = [...children(root, 'wpt'), ...hidden].filter(located).length;
  return { points, kind: hasTrack ? 'track' : 'route', waypoints, hasLine: counts.some(count => count >= 2) };
}
