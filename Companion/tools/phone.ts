// Pick a phone address and draw its QR code for both Vite and the built preview.
import { execFile } from 'node:child_process';
import { isIPv4 } from 'node:net';
import { resolve } from 'node:path';
import { promisify } from 'node:util';

const run = promisify(execFile);
const script = resolve(import.meta.dirname, '../../Tools/companion-qr.swift');

/** Pick one Mac Wi-Fi or Ethernet URL, keeping the port assigned at bind time. */
export function phoneUrl({
  network,
  networkInterfaceNames
}: {
  network: string[];
  networkInterfaceNames?: string[];
}) {
  return network.find((url, i) => {
    const host = new URL(url).hostname;
    return (
      /^en\d+$/.test(networkInterfaceNames?.[i] ?? '') &&
      isIPv4(host) &&
      !host.startsWith('169.254.')
    );
  });
}

/** Allow a longer timeout in tests where Swift may compile modules first. */
export async function renderQR(url: string, timeout: number) {
  return (await run('swift', [script, url], { timeout })).stdout;
}

/** The printed URL remains usable if Swift is missing, slow or fails. */
export async function terminalQR(url: string, render = renderQR) {
  try {
    return await render(url, 10_000);
  } catch {
    return '';
  }
}
