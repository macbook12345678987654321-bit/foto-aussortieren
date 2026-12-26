// Regeln ohne Bezug zur Oberfläche.
export const KURZBEFEHL = 'Fotos aussortieren';
export const PAKET = 20;

/** Kurzbefehle vergleicht den Namen ohne Endung. */
export const stamm = (name) => String(name ?? '').replace(/\.[a-z0-9]{2,5}$/i, '').trim();
const gleich = (name) => stamm(name).toLowerCase();
export const schluessel = (f) => `${gleich(f.name)}|${f.datum ?? `g${f.groesse}`}`;
/** Namen, die iOS beim Übergeben erfindet. Damit findet Kurzbefehle das Original nicht. */
const ERFUNDEN = /^(image|tempimage.*|bild|photo|foto|unknown)?$/i;

/** Welche Fotos darf der Kurzbefehl nicht anfassen? Ihr Name trifft auch ein anderes Foto oder gar keins. */
export function vonHand(papierkorb, alle, gesehen = []) {
  const zahl = new Map();
  for (const f of [...alle, ...gesehen]) zahl.set(gleich(f.name), (zahl.get(gleich(f.name)) ?? 0) + 1);
  return new Set(papierkorb.filter((f) => f.hand || ERFUNDEN.test(stamm(f.name)) || /[\r\n]/.test(f.name) || zahl.get(gleich(f.name)) > 1).map((f) => f.id));
}
export const kurzbefehlLink = (namen) => `shortcuts://run-shortcut?name=${encodeURIComponent(KURZBEFEHL)}&input=text&text=${encodeURIComponent(namen.map(stamm).join('\n'))}`;

export const zuletzt = (fotos) => fotos.reduce((a, f) => (f.status !== 'offen' && f.wann && (!a || f.wann > a.wann) ? f : a), null);
export const sortiert = (fotos) => [...fotos].sort((a, b) => (b.datum ?? 0) - (a.datum ?? 0) || a.name.localeCompare(b.name, 'de', { numeric: true }));
export function monatVon(f) { if (!f.datum) return 'ohne'; const d = new Date(f.datum); return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}`; }
export const monatName = (m) => (m === 'ohne' ? 'Ohne Datum' : new Date(`${m}-15T12:00`).toLocaleDateString('de-DE', { month: 'long', year: 'numeric' }));
export function monate(fotos) {
  const m = new Map();
  for (const f of sortiert(fotos)) { const e = m.get(monatVon(f)) ?? { id: monatVon(f), alle: 0, offen: 0 }; e.alle++; if (f.status === 'offen') e.offen++; m.set(e.id, e); }
  return [...m.values()];
}
/** Wohin geht die Karte? Weit genug gezogen oder schnell genug geworfen, sonst zurück. */
export function richtung(dx, dy, tempo, breite) {
  if (Math.abs(dx) < Math.abs(dy)) return null;
  const weit = Math.abs(dx) > Math.min(120, breite * 0.28), schnell = Math.abs(tempo) > 0.5 && Math.abs(dx) > 30 && Math.sign(tempo) === Math.sign(dx);
  return weit || schnell ? (dx > 0 ? 'behalten' : 'weg') : null;
}

/** Aufnahmezeit aus den Exif-Daten eines JPEG, sonst null. */
export function exifDatum(puffer) {
  try {
    const v = new DataView(puffer);
    if (v.getUint16(0) !== 0xffd8) return null;
    for (let p = 2; p + 4 < v.byteLength;) {
      const marke = v.getUint16(p), lang = v.getUint16(p + 2);
      if (marke === 0xffe1 && v.getUint32(p + 4) === 0x45786966) return ausTiff(v, p + 10);
      if ((marke & 0xff00) !== 0xff00 || marke === 0xffda) return null;
      p += 2 + lang;
    }
  } catch { /* abgeschnitten oder kaputt: kein Datum */ }
  return null;
}
function ausTiff(v, t) {
  const le = v.getUint16(t) === 0x4949;
  const suche = (ort, marke) => { for (let i = 0, n = v.getUint16(t + ort, le); i < n; i++) { const e = t + ort + 2 + i * 12; if (v.getUint16(e, le) === marke) return v.getUint32(e + 8, le); } return null; };
  const erstes = v.getUint32(t + 4, le), exif = suche(erstes, 0x8769);
  const ort = (exif !== null ? suche(exif, 0x9003) : null) ?? suche(erstes, 0x0132);
  if (ort === null) return null;
  let s = ''; for (let i = 0; i < 19; i++) s += String.fromCharCode(v.getUint8(t + ort + i));
  const m = /^(\d{4}):(\d\d):(\d\d) (\d\d):(\d\d):(\d\d)$/.exec(s);
  if (!m || m[1] === '0000') return null;
  return new Date(+m[1], m[2] - 1, +m[3], +m[4], +m[5], +m[6]).getTime();
}
