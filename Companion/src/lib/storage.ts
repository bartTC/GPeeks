import type { Snapshot } from './position.ts';
import type { SpeedChange } from './forecast.ts';

export interface SavedRide {
  speed?: SpeedChange;
  progress?: Snapshot | null;
  liveLocation?: boolean;
}
// One active ride per installation path. Keep GPX bytes separate from small
// progress writes so a location fix never rewrites a multi-megabyte file.
const database = 'gpeeks-companion:' + new URL('.', document.baseURI).pathname;
let connection: Promise<IDBDatabase> | null;

function openDatabase() {
  if (!connection) {
    connection = new Promise<IDBDatabase>((resolve, reject) => {
      const request = indexedDB.open(database, 1);
      request.onupgradeneeded = () => request.result.createObjectStore('active');
      request.onerror = () => reject(request.error);
      request.onblocked = () => {
        request.onsuccess = () => request.result.close();
        reject(new Error('Ride storage blocked'));
      };
      request.onsuccess = () => {
        const db = request.result;
        db.onclose = db.onversionchange = () => {
          db.close();
          connection = null;
        };
        resolve(db);
      };
    }).catch((error) => {
      connection = null;
      throw error;
    });
  }
  return connection;
}

async function transaction<T>(mode: IDBTransactionMode, work: (store: IDBObjectStore) => () => T) {
  const db = await openDatabase();
  return new Promise<T>((resolve, reject) => {
    const tx = db.transaction('active', mode);
    tx.onabort = () => reject(tx.error ?? new Error('Storage write aborted'));
    try {
      const result = work(tx.objectStore('active'));
      tx.oncomplete = () => resolve(result());
    } catch (error) {
      // A synchronous error after the first put must roll back both records.
      tx.abort();
      reject(error);
    }
  });
}

export function loadRide(): Promise<{
  file?: { id: string; name: string; bytes: ArrayBuffer };
  session?: SavedRide & { id: string };
}> {
  return transaction('readonly', (store) => {
    const file = store.get('file');
    const session = store.get('session');
    return () => ({ file: file.result, session: session.result });
  });
}

export function replaceRide(name: string, bytes: ArrayBuffer) {
  const id = crypto.getRandomValues(new Uint32Array(4)).join('-');
  return transaction('readwrite', (store) => {
    store.put({ id, name, bytes }, 'file');
    store.put({ id }, 'session');
    return () => id;
  });
}

// Test ownership inside the same transaction. An old tab may still receive
// fixes after another tab has replaced the ride, even with the same filename.
export function updateRide(id: string, changes: SavedRide) {
  return transaction('readwrite', (store) => {
    const current = store.get('session');
    current.onsuccess = () => {
      if (current.result?.id === id) store.put({ ...current.result, ...changes }, 'session');
    };
    return () => current.result?.id === id;
  });
}
