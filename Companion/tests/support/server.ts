/**
 * A file server for the app tests that answers like the preview server in
 * Tools/companion-preview.py: only the files of the published release, each
 * with `Cache-Control: no-store` and its content type, HEAD without a body,
 * and 404 for everything else. A test can add redirects, as Cloudflare Pages
 * sends for `index.html`, and swap the whole file map at once to publish a
 * new release, the way a deployment switches over.
 *
 * Every response closes its connection, as the HTTP/1.0 server in Python does,
 * so stopping the server leaves no connection a page could still reuse.
 */
import { createServer, type Server } from 'node:http';
import type { AddressInfo } from 'node:net';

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

export class TestServer {
  files = new Map<string, Buffer>();
  /** Raw request paths, query included, answered with a 307 to the target. */
  redirects = new Map<string, string>();
  origin = '';
  private server: Server;

  constructor() {
    this.server = createServer((request, response) => {
      response.setHeader('Connection', 'close');
      const raw = request.url ?? '/';
      const target = this.redirects.get(raw);
      if (target) {
        response.writeHead(307, { Location: target });
        response.end();
        return;
      }
      let url: string;
      try {
        url = decodeURIComponent(raw.split('?')[0]);
      } catch {
        url = raw;
      }
      const data =
        request.method === 'GET' || request.method === 'HEAD'
          ? this.files.get(url)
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
    });
  }

  async start() {
    await new Promise<void>((resolve) =>
      this.server.listen(0, '127.0.0.1', resolve)
    );
    this.origin = `http://127.0.0.1:${(this.server.address() as AddressInfo).port}`;
  }

  async stop() {
    this.server.closeAllConnections();
    await new Promise<void>((resolve) => this.server.close(() => resolve()));
  }
}
