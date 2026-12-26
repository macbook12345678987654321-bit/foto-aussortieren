// Bilder einlesen, verkleinern und anzeigen.
import { exifDatum } from './kern.js';
import * as DB from './speicher.js';

async function kleiner(img, seite, guete) {
  const f = Math.min(1, seite / Math.max(img.naturalWidth, img.naturalHeight));
  const c = document.createElement('canvas');
  c.width = Math.max(1, Math.round(img.naturalWidth * f)); c.height = Math.max(1, Math.round(img.naturalHeight * f));
  const x = c.getContext('2d'); x.fillStyle = '#fff'; x.fillRect(0, 0, c.width, c.height); x.drawImage(img, 0, 0, c.width, c.height);
  const b = await new Promise((ok) => c.toBlob(ok, 'image/jpeg', guete));
  c.width = c.height = 0; // Safari gibt den Speicher sonst erst spät frei.
  if (!b) throw new Error('Bild ließ sich nicht verkleinern');
  return b.arrayBuffer();
}
export async function aufnahme(datei) {
  const exif = exifDatum(await datei.slice(0, 262144).arrayBuffer());
  // Ohne Exif gilt das Dateidatum, aber nur wenn es nicht gerade erst beim Übergeben entstanden ist.
  return exif ?? (datei.lastModified && Date.now() - datei.lastModified > 600000 ? datei.lastModified : null);
}
export async function einlesen(datei) {
  const url = URL.createObjectURL(datei), img = new Image();
  try { img.src = url; await img.decode(); return { gross: await kleiner(img, 1600, 0.85), klein: await kleiner(img, 320, 0.8) }; } finally { URL.revokeObjectURL(url); img.src = ''; }
}

const urls = new Map(); // Neueste hinten, höchstens 8 große Bilder gleichzeitig.
const holeUrl = async (id, art) => URL.createObjectURL(new Blob([(await DB.bild(id))[art]], { type: 'image/jpeg' }));
export function grossUrl(id) {
  const u = urls.get(id) ?? holeUrl(id, 'gross');
  urls.delete(id); urls.set(id, u);
  if (urls.size > 8) { const [alt, v] = urls.entries().next().value; urls.delete(alt); v.then(URL.revokeObjectURL, () => {}); }
  return u;
}
let waechter;
/** Kleine Bilder erst laden, wenn sie in Sicht kommen. */
export function kleineLaden(wurzel) {
  waechter?.disconnect();
  waechter = new IntersectionObserver((es) => es.forEach(async (e) => {
    if (!e.isIntersecting) return;
    waechter.unobserve(e.target);
    try { const u = await holeUrl(e.target.dataset.klein, 'klein'); e.target.onload = e.target.onerror = () => URL.revokeObjectURL(u); e.target.src = u; } catch { /* inzwischen entfernt */ }
  }), { rootMargin: '300px' });
  wurzel.querySelectorAll('img[data-klein]').forEach((i) => waechter.observe(i));
}
