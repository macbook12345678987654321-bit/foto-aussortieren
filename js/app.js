// Steuerung: Zustand, Eingaben, Offline-Dienst.
import * as K from './kern.js';
import * as DB from './speicher.js';
import * as B from './bilder.js';
import * as Seiten from './seiten.js';
import * as Stapel from './stapel.js';

const app = document.querySelector('#app');
const istIOS = /iPhone|iPad|iPod/.test(navigator.userAgent) || (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);
const installiert = navigator.standalone === true || matchMedia('(display-mode: standalone)').matches;
const kennung = () => crypto.randomUUID?.() ?? `${Date.now()}-${Math.random().toString(36).slice(2)}`;

const S = {
  seite: 'start', monat: null, vorn: null, blatt: null, lupe: null, update: null, fotos: [], gesehen: [],
  einst: { kurzbefehl: false, paket: K.PAKET, lauf: null, geloescht: 0, installWeg: false },
  get installieren() { return istIOS && !installiert && !this.einst.installWeg; },
  korb() { return K.sortiert(this.fotos.filter((f) => f.status === 'weg')); },
  hand() { return K.vonHand(this.korb(), this.fotos, this.gesehen); },
  /** Zurückgeholte Fotos (vorn) liegen immer obenauf. */
  offen() { const l = K.sortiert(this.fotos.filter((f) => f.status === 'offen' && (!this.monat || K.monatVon(f) === this.monat))); return [...l.filter((f) => f.id === this.vorn), ...l.filter((f) => f.id !== this.vorn)]; },
};

// ---------- Zeichnen ----------
let ort = '';
function malen() {
  const sortiert = S.seite === 'sortieren', korb = S.korb().length, y = ort === S.seite ? scrollY : 0;
  const leiste = [['start', 'Start'], ['korb', 'Papierkorb'], ['mehr', 'Mehr']].map(([s, t]) => `<button type="button" data-a="seite" data-x="${s}"${S.seite === s ? ' aria-current="page"' : ''}>${Seiten.icon(s)}<span>${t}${s === 'korb' && korb ? ` (${korb})` : ''}</span></button>`).join('');
  app.innerHTML = `${S.update && !sortiert && !S.blatt ? '<div class="update" role="status"><span>Neue Version ist da</span><button type="button" class="k" data-a="update">Jetzt laden</button></div>' : ''}
    <main class="${sortiert ? 'sortieren' : 'seite'}">${Seiten[S.seite](S)}</main>${sortiert ? '' : `<nav class="leiste" aria-label="Bereiche">${leiste}</nav>`}
    ${S.blatt ? Seiten.blatt(S) : ''}${S.lupe ? Seiten.lupe(S.lupe) : ''}`;
  document.body.classList.toggle('fest-body', sortiert || !!S.blatt);
  if (sortiert) { Stapel.bedienen(app.querySelector('[data-stapel]'), { entscheiden, antippen: (id) => { S.lupe = S.fotos.find((f) => f.id === id); malen(); } }); stand(); }
  B.kleineLaden(app);
  app.querySelectorAll('img[data-gross]').forEach(async (i) => { try { i.src = await B.grossUrl(i.dataset.gross); await i.decode(); const l = i.closest('.lupe-feld'); if (l) l.scrollTo((l.scrollWidth - l.clientWidth) / 2, (l.scrollHeight - l.clientHeight) / 2); } catch { /* nicht mehr da */ } });
  (app.querySelector('.lupe button') ?? app.querySelector('.blatt'))?.focus({ preventScroll: true });
  scrollTo(0, y); ort = S.seite;
}
const gehe = (seite) => { S.seite = seite; S.blatt = S.lupe = null; malen(); };
const blatt = (b) => { document.querySelector('.meldung')?.remove(); S.blatt = b; malen(); };
function melden(text) {
  document.querySelector('.meldung')?.remove();
  const m = document.createElement('div'); m.className = 'meldung'; m.setAttribute('role', 'status'); m.textContent = text;
  document.body.append(m); setTimeout(() => m.remove(), 4500);
}

// ---------- Sortieren ----------
function stand() {
  const offen = S.offen();
  if (!offen.length) { const m = S.monat; S.monat = null; const korb = S.korb().length; gehe(!S.offen().length && korb ? 'korb' : 'start'); melden(m && S.offen().length ? `${K.monatName(m)} ist fertig.` : 'Alles durchgesehen.'); return; }
  const f = offen[0], t = (w, x) => { app.querySelector(`[data-${w}]`).textContent = x; };
  Stapel.auflegen(app.querySelector('[data-stapel]'), offen, (x) => `Foto vom ${Seiten.datum(x)}`);
  t('titel', Seiten.datum(f)); t('rest', `noch ${offen.length}`); t('korb', S.korb().length || '');
  app.querySelector('[data-a=rueckgaengig]').disabled = !K.zuletzt(S.fotos);
}
/** Erst anzeigen, dann speichern. Misslingt das Speichern, gilt wieder der alte Stand. */
async function aendern(f, neu) {
  const alt = { status: f.status, wann: f.wann };
  Object.assign(f, neu);
  try { await DB.fotoSpeichern(f); } catch (e) { console.warn(e); Object.assign(f, alt); malen(); melden('Speichern hat nicht geklappt. Das Foto ist wieder offen.'); }
}
let letzteZeit = 0;
function entscheiden(id, status) {
  const f = S.fotos.find((x) => x.id === id); if (f?.status !== 'offen') return;
  letzteZeit = Math.max(Date.now(), letzteZeit + 1);
  const k = app.querySelector('.karte.oben'); if (k) Stapel.wegwerfen(k, status);
  aendern(f, { status, wann: letzteZeit }); stand();
}

// ---------- Fotos holen ----------
let stopp = false;
async function holen(dateien) {
  if (!dateien.length) return;
  stopp = false; S.blatt = { art: 'einlesen', i: 0, n: dateien.length }; malen();
  let neu = 0, schon = 0, kaputt = 0, voll = false;
  try { await behalteneAblegen(); } catch (e) { console.warn(e); }
  const bekannt = new Set([...S.gesehen.map((g) => g.key), ...S.fotos.map((f) => f.key)]);
  for (const [i, d] of dateien.entries()) {
    if (stopp || voll) break;
    try {
      const f = { id: kennung(), name: d.name, groesse: d.size, datum: await B.aufnahme(d), status: 'offen', wann: 0, hand: false };
      f.key = K.schluessel(f);
      if (bekannt.has(f.key)) schon++;
      else {
        const b = await B.einlesen(d);
        try { await DB.neuesFoto(f, b); S.fotos.push(f); bekannt.add(f.key); neu++; } catch (e) { console.warn(e); voll = true; }
      }
    } catch (e) { console.warn(e); kaputt++; }
    S.blatt.i = i + 1;
    app.querySelector('[data-stand]').textContent = `${i + 1} von ${dateien.length}`; app.querySelector('.blatt progress').value = i + 1;
  }
  S.blatt = null; S.monat = null; gehe(neu && !voll && !kaputt ? 'sortieren' : 'start');
  const teile = [`${Seiten.viele(neu)} geholt`]; if (schon) teile.push(`${schon} schon bekannt`); if (kaputt) teile.push(`${kaputt} nicht lesbar`);
  melden(voll ? `Der Speicher ist voll. ${teile.join(', ')}.` : `${teile.join(', ')}.`);
}
/** Behaltene Fotos brauchen keine Kopie mehr. Nur der Name bleibt gemerkt. */
async function behalteneAblegen(weg = [], einst = S.einst) {
  const alt = S.fotos.filter((f) => f.status === 'behalten'), merken = alt.map(({ key, name }) => ({ key, name })), ids = new Set([...weg, ...alt.map((f) => f.id)]);
  await DB.abschliessen([...ids], merken, einst);
  S.fotos = S.fotos.filter((f) => !ids.has(f.id)); S.einst = einst;
  S.gesehen = [...new Map([...S.gesehen, ...merken].map((g) => [g.key, g])).values()];
}
const einst = async (neu) => { const e = { ...S.einst, ...neu }; await DB.einstSpeichern(e); S.einst = e; };
async function geloescht(ids) {
  await behalteneAblegen(ids, { ...S.einst, lauf: null, geloescht: S.einst.geloescht + ids.length });
  gehe(S.korb().length ? 'korb' : 'start'); melden(`${Seiten.viele(ids.length)} erledigt.`);
}

// ---------- Eingaben ----------
const TUN = {
  seite: (x) => gehe(x),
  sortieren: (x) => { S.monat = x || null; gehe('sortieren'); },
  wisch: (x) => { const f = S.offen()[0]; if (f) entscheiden(f.id, x); },
  rueckgaengig: () => { const f = K.zuletzt(S.fotos); if (!f) return; if (S.monat && K.monatVon(f) !== S.monat) S.monat = null; S.vorn = f.id; aendern(f, { status: 'offen', wann: 0 }); stand(); },
  ansehen: (x) => { blatt({ art: 'foto', id: x }); },
  retten: async (x) => { S.blatt = null; letzteZeit = Math.max(Date.now(), letzteZeit + 1); await aendern(S.fotos.find((f) => f.id === x), { status: 'behalten', wann: letzteZeit }); malen(); },
  'blatt-zu': () => { S.blatt = null; malen(); },
  'lupe-zu': () => { S.lupe = null; malen(); },
  'install-weg': async () => { await einst({ installWeg: true }); malen(); },
  'einlesen-stopp': () => { stopp = true; },
  loeschen: () => {
    const hand = S.hand(), fs = S.korb().filter((f) => !hand.has(f.id)).slice(0, S.einst.paket);
    blatt({ art: 'loeschen', ids: fs.map((f) => f.id), link: K.kurzbefehlLink(fs.map((f) => f.name)) });
  },
  'kb-fertig': async () => { await einst({ kurzbefehl: true }); malen(); },
  // Der Link selbst öffnet Kurzbefehle. Hier wird nur gemerkt, was gerade läuft, damit die Frage auch nach einem Neustart kommt.
  'lauf-start': async () => { const ids = S.blatt.ids; S.einst.lauf = ids; await einst({ lauf: ids }); setTimeout(() => gehe('korb'), 300); },
  'lauf-ja': () => geloescht(S.einst.lauf),
  'lauf-nein': async () => { await einst({ lauf: null, kurzbefehl: false }); malen(); melden('Nichts geändert. Beim nächsten Versuch siehst du die Anleitung noch einmal.'); },
  'lauf-zahl': async () => {
    const ids = S.einst.lauf;
    if (ids.length === 1) { const f = S.fotos.find((x) => x.id === ids[0]); f.hand = true; await DB.fotoSpeichern(f); await einst({ lauf: null, paket: K.PAKET }); melden('Dieses Foto löschst du von Hand.'); } else { await einst({ lauf: null, paket: Math.ceil(ids.length / 2) }); melden('Nächster Versuch mit weniger Fotos.'); }
    malen();
  },
  'hand-fertig': () => { blatt({ art: 'frage', titel: 'Wirklich alle gelöscht?', text: 'Die App nimmt diese Fotos dann aus dem Papierkorb.', ja: 'hand-ja', knopf: 'Ja, alle gelöscht' }); },
  'hand-ja': () => geloescht([...S.hand()]),
  'gesehen-leeren': async () => { await DB.gesehenLeeren(); S.gesehen = []; malen(); },
  leeren: () => { blatt({ art: 'frage', titel: 'App leeren?', text: 'Alle Entscheidungen und der Papierkorb gehen verloren. In deiner Fotos-App wird nichts gelöscht.', ja: 'leeren-ja', knopf: 'Ja, leeren' }); },
  'leeren-ja': async () => { const e = { ...S.einst, lauf: null, paket: K.PAKET }; await DB.abschliessen(S.fotos.map((f) => f.id), [], e); S.fotos = []; S.einst = e; gehe('start'); },
  update: () => { neuLaden = true; S.update.postMessage('jetzt-laden'); },
};
app.addEventListener('click', async (e) => {
  const k = e.target.closest('[data-a]'); if (!k) return;
  try { await TUN[k.dataset.a](k.dataset.x); } catch (f) { console.warn(f); melden('Das hat nicht geklappt. Versuch es noch einmal.'); }
});
app.addEventListener('change', (e) => { if (e.target.matches('[data-wahl]')) holen([...e.target.files]); });
addEventListener('keydown', (e) => {
  if (e.key === 'Escape' && S.lupe) TUN['lupe-zu'](); else if (e.key === 'Escape' && S.blatt && S.blatt.art !== 'einlesen') TUN['blatt-zu']();
  else if (S.seite === 'sortieren' && !S.lupe && !S.blatt) { if (e.key === 'ArrowRight') TUN.wisch('behalten'); if (e.key === 'ArrowLeft') TUN.wisch('weg'); if (e.key === 'Backspace') TUN.rueckgaengig(); }
});

// ---------- Start ----------
let neuLaden = false;
async function offline() {
  if (!('serviceWorker' in navigator)) return;
  navigator.serviceWorker.addEventListener('controllerchange', () => { if (neuLaden) location.reload(); });
  try {
    const d = await navigator.serviceWorker.register('sw.js', { updateViaCache: 'none' });
    const da = () => { if (d.waiting && navigator.serviceWorker.controller) { S.update = d.waiting; if (S.seite !== 'sortieren' && !S.blatt) malen(); } };
    da(); d.addEventListener('updatefound', () => { const n = d.installing; n.addEventListener('statechange', () => { if (n.state === 'installed') da(); }); });
    document.addEventListener('visibilitychange', () => { if (!document.hidden) d.update().catch(() => {}); });
  } catch (e) { console.warn('Offline-Betrieb nicht verfügbar', e); }
}
try {
  await DB.oeffnen();
  const d = await DB.alles();
  S.fotos = d.fotos; S.gesehen = d.gesehen; Object.assign(S.einst, d.einst);
  if (S.einst.lauf) S.seite = 'korb';
  navigator.storage?.persist?.().catch(() => {});
  malen(); offline();
} catch (e) {
  console.error(e);
  app.innerHTML = '<main class="seite"><h1>Das hat nicht geklappt</h1><p>Der Speicher lässt sich nicht öffnen. Schließ die App ganz und öffne sie neu. Im privaten Modus funktioniert sie nicht.</p></main>';
}
