/* IndexedDB: one snapshot of the app state, plus waveforms kept separately. */
const DB_NAME = 'segue';
let dbp: Promise<IDBDatabase> | null = null;

function open(): Promise<IDBDatabase> {
  if (dbp) return dbp;
  dbp = new Promise((resolve, reject) => {
    const req = indexedDB.open(DB_NAME, 1);
    req.onupgradeneeded = () => {
      const db = req.result;
      if (!db.objectStoreNames.contains('kv')) db.createObjectStore('kv');
      if (!db.objectStoreNames.contains('waveforms')) db.createObjectStore('waveforms');
    };
    req.onsuccess = () => {
      const db = req.result;
      db.onversionchange = () => { db.close(); dbp = null; };
      db.onclose = () => { dbp = null; };
      resolve(db);
    };
    req.onerror = () => { dbp = null; reject(req.error); };
    req.onblocked = () => { dbp = null; reject(new Error('Storage is blocked by another tab')); };
  });
  return dbp;
}

function tx<T>(store: string, mode: IDBTransactionMode, fn: (s: IDBObjectStore) => IDBRequest<T>): Promise<T> {
  return open().then(db => new Promise<T>((resolve, reject) => {
    let t: IDBTransaction;
    try { t = db.transaction(store, mode); } catch (e) { dbp = null; reject(e); return; }
    const r = fn(t.objectStore(store));
    r.onsuccess = () => resolve(r.result);
    r.onerror = () => reject(r.error);
  }));
}

export const kvGet = <T>(key: string) => tx<T | undefined>('kv', 'readonly', s => s.get(key) as IDBRequest<T | undefined>);
export const kvSet = (key: string, value: unknown) => tx('kv', 'readwrite', s => s.put(value, key));
export const wfGet = (key: string) => tx<Uint8Array | undefined>('waveforms', 'readonly', s => s.get(key) as IDBRequest<Uint8Array | undefined>);
export const wfSet = (key: string, value: Uint8Array) => tx('waveforms', 'readwrite', s => s.put(value, key));
export const wfDelete = (key: string) => tx('waveforms', 'readwrite', s => s.delete(key));
export const wfClear = () => tx('waveforms', 'readwrite', s => s.clear());
