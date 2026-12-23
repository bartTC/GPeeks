// Static responses shared by the phone preview and the WebKit test server.
import type { IncomingMessage, ServerResponse } from 'node:http';

const types: Record<string, string> = {
  css: 'text/css',
  gpx: 'application/gpx+xml',
  html: 'text/html',
  ico: 'image/vnd.microsoft.icon',
  js: 'text/javascript',
  json: 'application/json',
  png: 'image/png',
  svg: 'image/svg+xml',
  txt: 'text/plain',
  webmanifest: 'application/manifest+json',
  webp: 'image/webp',
  woff2: 'font/woff2',
  xml: 'application/xml'
};

function contentType(url: string) {
  const name = url.endsWith('/') ? 'index.html' : url;
  const extension = /\.([^./]+)$/.exec(name)?.[1].toLowerCase() ?? '';
  return types[extension] ?? 'application/octet-stream';
}

/** Serve only exact paths in the current build. Never resolve a request on disk. */
export function serveFiles(
  request: IncomingMessage,
  response: ServerResponse,
  files: ReadonlyMap<string, Buffer>
) {
  const raw = request.url ?? '/';
  let url: string;
  try {
    url = decodeURIComponent(raw.split('?')[0]);
  } catch {
    url = '';
  }
  const data =
    request.method === 'GET' || request.method === 'HEAD'
      ? files.get(url)
      : undefined;
  if (!data) {
    const body =
      '<!DOCTYPE html><title>Error response</title><p>Error code: 404</p>';
    response.writeHead(404, {
      'Content-Type': 'text/html;charset=utf-8',
      'Content-Length': Buffer.byteLength(body)
    });
    response.end(request.method === 'HEAD' ? undefined : body);
    return;
  }
  response.writeHead(200, {
    'Content-Type': contentType(url),
    'Content-Length': data.length,
    'Cache-Control': 'no-store'
  });
  response.end(request.method === 'HEAD' ? undefined : data);
}
