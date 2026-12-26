import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import * as K from '../js/kern.js';
import { VERSION } from '../js/version.js';

export function jpegMitDatum(text, le = false) {
  const b = new ArrayBuffer(100), v = new DataView(b), t = 12;
  v.setUint16(0, 0xffd8); v.setUint16(2, 0xffe1); v.setUint16(4, 90); v.setUint32(6, 0x45786966); v.setUint16(t, le ? 0x4949 : 0x4d4d); v.setUint16(t + 2, 42, le); v.setUint32(t + 4, 8, le);
  const eintrag = (o, marke, wert) => { v.setUint16(t + o, 1, le); v.setUint16(t + o + 2, marke, le); v.setUint16(t + o + 4, 4, le); v.setUint32(t + o + 6, 1, le); v.setUint32(t + o + 10, wert, le); };
  eintrag(8, 0x8769, 30); eintrag(30, 0x9003, 60); [...text].forEach((c, i) => v.setUint8(t + 60 + i, c.charCodeAt(0)));
  return b;
}
const foto = (id, name, mehr = {}) => ({ id, name, status: 'weg', datum: null, ...mehr });

test('Exif-Datum, beide Byte-Reihenfolgen und kaputte Dateien', () => {
  for (const le of [true, false]) assert.equal(K.exifDatum(jpegMitDatum('2025:07:04 15:30:10', le)), new Date(2025, 6, 4, 15, 30, 10).getTime());
  assert.equal(K.exifDatum(jpegMitDatum('0000:00:00 00:00:00')), null);
  assert.equal(K.exifDatum(jpegMitDatum('2025:07:04 15:30:10').slice(0, 50)), null);
  assert.equal(K.exifDatum(new ArrayBuffer(0)), null);
});
test('Gleiche oder erfundene Namen kommen nie in den Kurzbefehl', () => {
  const korb = [foto('a', 'IMG_1.jpeg'), foto('b', 'IMG_2.jpeg'), foto('c', 'image.jpg'), foto('d', 'IMG_4.PNG'), foto('e', 'IMG_5.jpg', { hand: true }), foto('f', '')];
  const alle = [...korb, foto('g', 'img_2.heic', { status: 'behalten' })];
  assert.deepEqual([...K.vonHand(korb, alle, [{ name: 'IMG_4.jpeg' }])].sort(), ['b', 'c', 'd', 'e', 'f']);
});
test('Link: ein Name je Zeile, keine Leerzeile, ohne Endung', () => {
  const u = new URL(K.kurzbefehlLink(['IMG_1.jpeg', 'Urlaub & Meer.png']));
  assert.equal(u.searchParams.get('text'), 'IMG_1\nUrlaub & Meer'); assert.equal(u.searchParams.get('name'), K.KURZBEFEHL);
});
test('Wischen: weit, schnell, zu kurz, senkrecht, zurückgezogen', () => {
  assert.equal(K.richtung(130, 5, 0, 390), 'behalten'); assert.equal(K.richtung(-130, 5, 0, 390), 'weg');
  assert.equal(K.richtung(-40, 5, -0.9, 390), 'weg'); assert.equal(K.richtung(40, 5, 0.1, 390), null);
  assert.equal(K.richtung(50, 200, 1, 390), null); assert.equal(K.richtung(60, 0, -0.9, 390), null);
});
test('Zuletzt entschieden und Monate', () => {
  const t = (m) => new Date(2025, m, 3).getTime(), fs = [foto('a', '1', { datum: t(0), wann: 5 }), foto('b', '2', { datum: t(1), wann: 9 }), foto('c', '3', { datum: t(1), status: 'offen', wann: 0 }), foto('d', '4', { wann: 1 })];
  assert.equal(K.zuletzt(fs).id, 'b'); assert.equal(K.zuletzt([]), null);
  assert.deepEqual(K.monate(fs).map((m) => [m.id, m.alle, m.offen]), [['2025-02', 2, 1], ['2025-01', 1, 0], ['ohne', 1, 0]]);
});
test('Offline-Liste vollständig, Versionen gleich', () => {
  const sw = readFileSync(new URL('../sw.js', import.meta.url), 'utf8');
  assert.match(sw, new RegExp(`VERSION = '${VERSION}'`));
  for (const f of ['app', 'seiten', 'stapel', 'kern', 'speicher', 'bilder', 'version']) assert.ok(sw.includes(`js/${f}.js`), f);
});
