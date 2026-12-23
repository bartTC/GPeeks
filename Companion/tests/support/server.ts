/**
 * The preview's static responses plus test-only redirects and release swaps.
 * Close connections so pages cannot reuse them after a test stops the server.
 */
import { serveFiles } from '../../tools/server.ts';
import { createServer, type Server } from 'node:http';
import type { AddressInfo } from 'node:net';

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
      serveFiles(request, response, this.files);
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
