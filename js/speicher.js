// IndexedDB: nur auf diesem Gerät. Bilder als ArrayBuffer, weil Safari mit gespeicherten Blobs Ärger macht.
let db;
const warte = (r) => new Promise((ok, nein) => { r.onsuccess = () => ok(r.result); r.onerror = () => nein(r.error); });
const schreibe = (stores, f) => new Promise((ok, nein) => {
  const t = db.transaction(stores, 'readwrite');
  t.oncomplete = () => ok(); t.onerror = () => nein(t.error); t.onabort = () => nein(t.error ?? new Error('Speichern abgebrochen'));
  f((n) => t.objectStore(n));
});
export async function oeffnen() {
  const r = indexedDB.open('foto-aussortieren', 1);
  r.onupgradeneeded = () => {
    r.result.createObjectStore('fotos', { keyPath: 'id' });
    r.result.createObjectStore('bilder');
    r.result.createObjectStore('gesehen', { keyPath: 'key' });
    r.result.createObjectStore('einstellungen');
  };
  db = await warte(r);
  db.onversionchange = () => db.close();
}
export async function alles() {
  const t = db.transaction(['fotos', 'gesehen', 'einstellungen']);
  const [fotos, gesehen, einst] = await Promise.all([warte(t.objectStore('fotos').getAll()), warte(t.objectStore('gesehen').getAll()), warte(t.objectStore('einstellungen').get('alle'))]);
  return { fotos, gesehen, einst };
}
export const bild = (id) => warte(db.transaction('bilder').objectStore('bilder').get(id));
export const neuesFoto = (f, b) => schreibe(['fotos', 'bilder'], (s) => { s('fotos').put(f); s('bilder').put(b, f.id); });
export const fotoSpeichern = (f) => schreibe(['fotos'], (s) => s('fotos').put(f));
export const einstSpeichern = (e) => schreibe(['einstellungen'], (s) => s('einstellungen').put(structuredClone(e), 'alle'));
/** Fotos aus der App nehmen; behaltene merken; Einstellungen dazu. Ganz oder gar nicht. */
export const abschliessen = (ids, merken, e) => schreibe(['fotos', 'bilder', 'gesehen', 'einstellungen'], (s) => {
  ids.forEach((id) => { s('fotos').delete(id); s('bilder').delete(id); });
  merken.forEach((g) => s('gesehen').put(g));
  s('einstellungen').put(structuredClone(e), 'alle');
});
export const gesehenLeeren = () => schreibe(['gesehen'], (s) => s('gesehen').clear());
