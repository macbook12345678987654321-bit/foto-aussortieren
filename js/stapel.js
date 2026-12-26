// Der Kartenstapel: ziehen, werfen, antippen.
import { richtung } from './kern.js';
import { grossUrl } from './bilder.js';

const ruhig = () => matchMedia('(prefers-reduced-motion: reduce)').matches;
function karte(f, text) {
  const k = document.createElement('div');
  k.className = 'karte'; k.dataset.id = f.id;
  k.innerHTML = '<img alt="" draggable="false"><b class="stempel ja">Behalten</b><b class="stempel nein">Weg</b>';
  const img = k.querySelector('img'); img.alt = text;
  grossUrl(f.id).then((u) => { if (!k.classList.contains('fliegt')) img.src = u; }, () => k.classList.add('fehlt'));
  return k;
}
/** Zeigt die ersten Karten. Vorhandene bleiben stehen, damit nichts flackert. */
export function auflegen(feld, fotos, beschreibung) {
  const da = new Map([...feld.querySelectorAll('.karte:not(.fliegt)')].map((k) => [k.dataset.id, k])), soll = fotos.slice(0, 3);
  soll.forEach((f, i) => {
    const k = da.get(f.id) ?? karte(f, beschreibung(f)); da.delete(f.id);
    k.style.zIndex = 3 - i; k.classList.toggle('oben', i === 0); k.classList.toggle('naechste', i === 1); k.setAttribute('aria-hidden', String(i !== 0));
    if (!k.isConnected) feld.append(k);
  });
  da.forEach((k) => k.remove());
}
const stellen = (k, dx, dy) => {
  k.style.transform = dx || dy ? `translate(${dx}px, ${dy}px) rotate(${dx / 22}deg)` : '';
  k.style.setProperty('--ja', Math.min(1, Math.max(0, dx / 90))); k.style.setProperty('--nein', Math.min(1, Math.max(0, -dx / 90)));
};
export function wegwerfen(k, wohin) {
  k.classList.add('fliegt'); k.classList.remove('oben', 'zieht');
  if (ruhig()) { k.remove(); return; }
  k.getBoundingClientRect(); // Startpunkt festhalten
  stellen(k, (wohin === 'behalten' ? 1 : -1) * innerWidth * 1.3, 0);
  setTimeout(() => k.remove(), 260);
}
export function bedienen(feld, { entscheiden, antippen }) {
  let g = null;
  feld.addEventListener('pointerdown', (e) => {
    const k = e.target.closest('.karte.oben');
    if (!k || g || !e.isPrimary || e.button) return;
    g = { k, id: e.pointerId, x: e.clientX, y: e.clientY, spur: [[e.timeStamp, e.clientX]], weit: 0 };
    feld.setPointerCapture(e.pointerId); k.classList.add('zieht');
  });
  feld.addEventListener('pointermove', (e) => {
    if (e.pointerId !== g?.id) return;
    const dx = e.clientX - g.x, dy = e.clientY - g.y;
    g.weit = Math.max(g.weit, Math.hypot(dx, dy)); g.spur.push([e.timeStamp, e.clientX]); if (g.spur.length > 5) g.spur.shift();
    stellen(g.k, dx, dy * 0.4);
  });
  const ende = (e) => {
    if (e.pointerId !== g?.id) return;
    const { k, x, y, spur, weit } = g; g = null; k.classList.remove('zieht');
    if (!k.isConnected || !k.classList.contains('oben')) return;
    const [t0, x0] = spur[0], tempo = (e.clientX - x0) / Math.max(1, e.timeStamp - t0);
    const wohin = e.type === 'pointerup' ? richtung(e.clientX - x, e.clientY - y, tempo, innerWidth) : null;
    if (wohin) { entscheiden(k.dataset.id, wohin); return; }
    stellen(k, 0, 0);
    if (e.type === 'pointerup' && weit < 8) antippen(k.dataset.id);
  };
  feld.addEventListener('pointerup', ende); feld.addEventListener('pointercancel', ende);
}
