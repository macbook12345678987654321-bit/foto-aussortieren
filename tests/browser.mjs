// Klickt die App in Chromium durch. Bilder landen in tests/bilder. Alle Testfotos sind erzeugt.
import { createRequire } from 'node:module';
import { mkdirSync } from 'node:fs';
import assert from 'node:assert/strict';
import { server } from './server.mjs';
const { chromium } = createRequire('/')('playwright');
const ORDNER = new URL('./bilder', import.meta.url).pathname; mkdirSync(ORDNER, { recursive: true });
let neueVersion = false;
const s = server((p, b) => (neueVersion && p === 'sw.js' ? String(b).replace(/VERSION = '[^']+'/, "VERSION = '99'") : b)); await new Promise((r) => s.listen(0, r));
const URL_ = `http://localhost:${s.address().port}/foto-aussortieren/`;
const browser = await chromium.launch(), fehler = [];
async function neu({ w = 390, h = 844, dunkel = false, ua } = {}) {
  const k = await browser.newContext({ viewport: { width: w, height: h }, hasTouch: true, isMobile: true, colorScheme: dunkel ? 'dark' : 'light', locale: 'de-DE', userAgent: ua });
  const p = await k.newPage(); p.on('pageerror', (e) => fehler.push(e.message)); p.on('console', (m) => { if (['error', 'warning'].includes(m.type()) && !/shortcuts:/.test(m.text())) fehler.push(`${m.text()} ${m.location().url}`); }); p.on('requestfailed', (r) => fehler.push(`Laden: ${r.url()} ${r.failure()?.errorText}`));
  await p.goto(URL_); await p.locator('h1').waitFor(); return { k, p };
}
async function fotos(p, namen) {
  const roh = await p.evaluate(async (ns) => Promise.all(ns.map(async (n, i) => {
    const c = document.createElement('canvas'); c.width = i % 2 ? 1200 : 900; c.height = i % 2 ? 900 : 1200; const x = c.getContext('2d');
    x.fillStyle = `hsl(${i * 47} 60% 55%)`; x.fillRect(0, 0, c.width, c.height); x.fillStyle = '#fff'; x.font = '120px sans-serif'; x.fillText(n, 80, 500);
    const b = await new Promise((r) => c.toBlob(r, 'image/jpeg')); return [...new Uint8Array(await b.arrayBuffer())];
  })), namen);
  return namen.map((name, i) => ({ name, mimeType: 'image/jpeg', buffer: Buffer.from(roh[i]) }));
}
const holen = (p, d) => p.locator('[data-wahl]').setInputFiles(d);
const tap = (p, a, x) => p.locator(`[data-a="${a}"]${x === undefined ? '' : `[data-x="${x}"]`}`).first().tap();
const bild = (p, n) => p.screenshot({ path: `${ORDNER}/${n}.png` });
const oben = async (p) => { await p.locator('.karte.oben').waitFor(); return p.locator('.karte.oben').getAttribute('data-id'); };
async function wischen(p, dx) { const b = await p.locator('.karte.oben').boundingBox(), x = b.x + b.width / 2, y = b.y + b.height / 2; await p.mouse.move(x, y); await p.mouse.down(); await p.mouse.move(x + dx, y, { steps: 6 }); await p.waitForTimeout(150); return () => p.mouse.up(); }
const zahl = async (p, soll) => { await p.waitForFunction((t) => document.querySelector('[data-rest]')?.textContent === t, `noch ${soll}`); };
const breite = async (p, wo) => assert.ok(await p.evaluate(() => document.documentElement.scrollWidth <= innerWidth), `${wo} ragt heraus`);
const proben = {
  async 'Wischen, zurück, Neustart, Papierkorb, Löschen'() {
    const { k, p } = await neu(); await bild(p, '01-start');
    const d = await fotos(p, ['IMG_1.jpeg', 'IMG_2.jpeg', 'IMG_3.jpeg', 'IMG_4.jpeg', 'IMG_5.jpeg', 'image.jpg']);
    await holen(p, d); await zahl(p, 6);
    const erstes = await oben(p); (await wischen(p, 30))(); await p.waitForTimeout(250); assert.equal(await oben(p), erstes, 'kurzes Ziehen ändert nichts');
    const los = await wischen(p, -160); await bild(p, '02-wischen-links'); await los(); await zahl(p, 5);
    assert.equal(await p.locator('[data-korb]').textContent(), '1');
    await tap(p, 'rueckgaengig'); await zahl(p, 6); assert.equal(await oben(p), erstes);
    (await wischen(p, -160))(); await zahl(p, 5); (await wischen(p, 160))(); await zahl(p, 4);
    await p.waitForTimeout(300); await bild(p, '03-sortieren');
    await p.locator('.karte.oben').tap(); await p.locator('.lupe img').waitFor(); await tap(p, 'lupe-zu');
    await p.reload(); await tap(p, 'sortieren'); await zahl(p, 4);
    for (let n = 4; n > 0; n--) { await tap(p, 'wisch', 'weg'); if (n > 1) await zahl(p, n - 1); }
    await p.getByRole('heading', { name: 'Papierkorb' }).waitFor(); assert.equal(await p.locator('.gitter li').count(), 4); assert.equal(await p.locator('.hand li').count(), 1);
    await p.waitForFunction(() => [...document.querySelectorAll('.gitter img')].every((i) => i.naturalWidth)); await p.waitForTimeout(300); await bild(p, '04-papierkorb'); await breite(p, 'Papierkorb');
    await tap(p, 'ansehen'); await bild(p, '05-ansehen'); await tap(p, 'retten'); await p.waitForFunction(() => document.querySelectorAll('.gitter li').length === 3);
    await tap(p, 'loeschen'); await p.getByText('Einmal einrichten').waitFor(); await bild(p, '06-einrichten'); await tap(p, 'kb-fertig');
    const link = p.locator('a[data-a=lauf-start]'); assert.equal(new URL(await link.getAttribute('href')).searchParams.get('text').split('\n').length, 3); await bild(p, '07-bestaetigen');
    await p.evaluate(() => document.addEventListener('click', (e) => { if (e.target.closest('a')) e.preventDefault(); }));
    await link.tap(); await p.getByText('Hat es geklappt?').waitFor(); await bild(p, '08-ergebnis');
    await p.reload(); await p.getByText('Hat es geklappt?').waitFor();
    await tap(p, 'lauf-zahl'); await p.getByText('Die ersten 2 löschen').waitFor(); assert.equal(await p.locator('.gitter li').count(), 3);
    await p.evaluate(() => document.addEventListener('click', (e) => { if (e.target.closest('a')) e.preventDefault(); }));
    await tap(p, 'loeschen'); await tap(p, 'lauf-start'); await tap(p, 'lauf-ja'); await p.waitForFunction(() => document.querySelectorAll('.gitter li').length === 1);
    await tap(p, 'hand-fertig'); await tap(p, 'hand-ja'); await p.waitForFunction(() => !document.querySelector('.hand')); assert.equal(await p.locator('.gitter li').count(), 1);
    // Behaltene kommen nicht noch einmal, gelöschte wären neu.
    await tap(p, 'seite', 'start'); await holen(p, d); await p.getByText(/3 schon bekannt/).waitFor(); await zahl(p, 3);
    await k.close();
  },
  async 'Schnell hintereinander tippen verliert nichts'() {
    const { k, p } = await neu(); await holen(p, await fotos(p, Array.from({ length: 12 }, (_, i) => `IMG_${i}.jpeg`))); await zahl(p, 12);
    await p.evaluate(() => { for (let i = 0; i < 10; i++) document.querySelector('[data-a=wisch][data-x=weg]').click(); }); await zahl(p, 2);
    await p.waitForTimeout(300); await p.reload(); await p.getByText('Papierkorb (10)').waitFor(); await k.close();
  },
  async 'Kaputte Datei stört die anderen nicht'() {
    const { k, p } = await neu(); await holen(p, [{ name: 'x.jpg', mimeType: 'image/jpeg', buffer: Buffer.from('kaputt') }, ...await fotos(p, ['IMG_9.jpeg'])]);
    await p.getByText('1 Foto geholt, 1 nicht lesbar.').waitFor(); fehler.splice(0, fehler.length, ...fehler.filter((f) => !/decode|EncodingError/i.test(f))); await k.close();
  },
  async 'Klein, dunkel, iPhone-Hinweis'() {
    const { k, p } = await neu({ w: 320, h: 568, dunkel: true, ua: 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X)' });
    await p.getByText('Zuerst als App ablegen').waitFor(); await breite(p, 'Start'); await bild(p, '10-klein-start'); await tap(p, 'install-weg');
    await holen(p, await fotos(p, ['IMG_1.jpeg', 'IMG_2.jpeg'])); await zahl(p, 2); await p.waitForTimeout(400); await breite(p, 'Sortieren'); await bild(p, '11-klein-sortieren');
    await tap(p, 'seite', 'start'); await tap(p, 'seite', 'mehr'); await breite(p, 'Mehr'); await bild(p, '12-klein-mehr'); await tap(p, 'leeren'); await tap(p, 'leeren-ja'); await p.getByText('Fotos auswählen', { exact: true }).waitFor(); await k.close();
  },
  async 'Offline und Update ohne Datenverlust'() {
    const { k, p } = await neu(); await p.evaluate(() => navigator.serviceWorker.ready); await p.reload(); await p.waitForFunction(() => navigator.serviceWorker.controller);
    await holen(p, await fotos(p, ['IMG_1.jpeg'])); await zahl(p, 1); await k.setOffline(true); await p.reload(); await p.getByText('1 Foto offen').waitFor(); await k.setOffline(false);
    neueVersion = true; await p.reload(); await p.getByText('Neue Version ist da').waitFor(); await Promise.all([p.waitForEvent('load'), tap(p, 'update')]); await p.getByText('1 Foto offen').waitFor(); await k.close();
  },
};
let schlecht = 0;
for (const [n, f] of Object.entries(proben)) { fehler.length = 0; try { await f(); assert.deepEqual(fehler, []); console.log('ok  ', n); } catch (e) { schlecht++; console.log('FEHL', n, '\n', e.message, fehler); } }
await browser.close(); s.close(); process.exit(schlecht ? 1 : 0);
