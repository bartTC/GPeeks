/**
 * Keeps the one active ride in IndexedDB, so it opens again at the next
 * launch, offline too.
 *
 * The database name includes the installation path, so two installations on
 * one origin keep their own rides. The GPX bytes and the small progress
 * record are separate entries, so a location fix never rewrites a
 * multi-megabyte file. Both carry the same random id; a new file gets a new
 * one, which is how a tab notices that another tab has replaced its ride.
 */
import type { Snapshot } from './position.ts';
import type { SpeedChange } from './forecast.ts';

/**
 * The small, often written part of a saved ride: the latest speed, the route
 * position, edited break durations in seconds and whether live location was on.
 */
export interface SavedRide {
  speed?: SpeedChange;
  /** Once per import, even if the rider continued without times. */
  speedPromptShown?: boolean;
  breaks?: Record<number, number>;
  progress?: Snapshot | null;
  liveLocation?: boolean;
  /** After Reset ride, wait for the rider to enable location on this ride. */
  awaitingStart?: boolean;
}
const database = 'gpeeks-companion:' + new URL('.', document.baseURI).pathname;
let connection: Promise<IDBDatabase> | null;

/**
 * Opens the database once and shares the connection.
 *
 * A connection the browser closes, or one a newer version asks to close, is
 * dropped, and the next call opens a new one. A failed or blocked open is
 * not kept either.
 */
function openDatabase() {
  if (!connection) {
    connection = new Promise<IDBDatabase>((resolve, reject) => {
      const request = indexedDB.open(database, 1);
      request.onupgradeneeded = () =>
        request.result.createObjectStore('active');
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

/**
 * Runs `work` in one transaction and resolves with what its getter reads
 * once the transaction has committed, so a result is reported only for data
 * that is stored. A synchronous error aborts the whole transaction.
 */
async function transaction<T>(
  mode: IDBTransactionMode,
  work: (store: IDBObjectStore) => () => T
) {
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

/** The saved file and progress record; either may be missing. */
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

/**
 * Saves a new file with an empty progress record under a new id, in one
 * transaction, and resolves with the id.
 */
export function replaceRide(name: string, bytes: ArrayBuffer) {
  const id = newId();
  return transaction('readwrite', (store) => {
    store.put({ id, name, bytes }, 'file');
    store.put({ id }, 'session');
    return () => id;
  });
}

const newId = () => crypto.getRandomValues(new Uint32Array(4)).join('-');

/** Give the same GPX a new id so old tabs cannot write back the previous finish. */
export function restartRide(previousId: string, saved: SavedRide) {
  return transaction('readwrite', (store) => {
    const file = store.get('file');
    let id: string | null = null;
    file.onsuccess = () => {
      if (file.result?.id !== previousId) return;
      id = newId();
      store.put({ ...file.result, id }, 'file');
      store.put({ ...saved, id }, 'session');
    };
    return () => id;
  });
}

/**
 * Merges changes into the progress record if `id` still owns it, and
 * resolves with whether it did.
 *
 * Ownership is tested inside the same transaction. An old tab may still
 * receive fixes after another tab has replaced the ride, even with the same
 * filename; its writes must not land on the new ride.
 */
export function updateRide(id: string, changes: SavedRide) {
  return transaction('readwrite', (store) => {
    const current = store.get('session');
    current.onsuccess = () => {
      if (current.result?.id === id)
        store.put({ ...current.result, ...changes }, 'session');
    };
    return () => current.result?.id === id;
  });
}
