// Alle Seiten als HTML-Text.
import { KURZBEFEHL, monate, monatName, stamm } from './kern.js';
import { VERSION } from './version.js';

export const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]);
export const viele = (n) => (n === 1 ? '1 Foto' : `${n} Fotos`);
export const datum = (f) => (f.datum ? new Date(f.datum).toLocaleDateString('de-DE', { day: 'numeric', month: 'long', year: 'numeric' }) : 'Ohne Datum');
const PFADE = {
  start: 'M4 5h16v14H4zM4 16l5-5 4 4 3-3 4 4M15.500 9h.5', korb: 'M4 7h16M9 7V4h6v3M6 7l1 13h10l1-13M10 11v5M14 11v5', mehr: 'M4 7h16M4 12h16M4 17h16',
  ok: 'M5 13l4 4L19 7', zurueck: 'M4 9h11a5 5 0 0 1 0 10H9M4 9l4-4M4 9l4 4', plus: 'M12 5v14M5 12h14', zu: 'M6 6l12 12M18 6 6 18', links: 'M15 5l-7 7 7 7',
};
export const icon = (n) => `<svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="${PFADE[n]}"/></svg>`;
const knopf = (a, text, { x = '', k = '', i = '' } = {}) => `<button type="button" class="k ${k}" data-a="${a}"${x ? ` data-x="${esc(x)}"` : ''}>${i ? icon(i) : ''}<span>${text}</span></button>`;
const waehlen = (text, k) => `<label class="k ${k}">${icon('plus')}<span>${text}</span><input type="file" accept="image/*" multiple data-wahl></label>`;

export function start(S) {
  const offen = S.fotos.filter((f) => f.status === 'offen').length, korb = S.korb().length, ms = monate(S.fotos);
  return `<h1>Fotos aussortieren</h1>
  ${S.installieren ? `<section class="kasten wichtig"><h2>Zuerst als App ablegen</h2><p>Tippe in Safari auf <b>Teilen</b> und dann auf <b>Zum Home-Bildschirm</b>. Öffne die App danach nur noch über das Symbol. Safari und die App haben getrennte Daten.</p>${knopf('install-weg', 'Trotzdem hier weitermachen')}</section>` : ''}
  ${offen ? `${knopf('sortieren', `Weiter sortieren <small>${viele(offen)} offen</small>`, { k: 'haupt' })}${waehlen('Mehr Fotos holen', '')}`
    : `${S.fotos.length ? '<p class="gut">Alles durchgesehen.</p>' : `<ol class="schritte"><li>Fotos auswählen, am besten 50 bis 200 auf einmal.</li><li>Nach <b>rechts</b> wischen behält, nach <b>links</b> wischen legt in den Papierkorb.</li><li>Papierkorb prüfen, erst dann wird gelöscht.</li></ol>`}
    ${korb ? knopf('seite', `Papierkorb prüfen <small>${viele(korb)}</small>`, { x: 'korb', k: 'haupt' }) : ''}${waehlen('Fotos auswählen', korb ? '' : 'haupt')}`}
  ${ms.length ? `<h2>Monate</h2><ul class="liste">${ms.map((m) => `<li><button type="button" data-a="sortieren" data-x="${m.id}"${m.offen ? '' : ' disabled'}><span><b>${monatName(m.id)}</b><small>${m.offen ? `${m.offen} von ${m.alle} offen` : `${viele(m.alle)}, fertig`}</small></span><progress max="${m.alle}" value="${m.alle - m.offen}" aria-label="Fortschritt"></progress></button></li>`).join('')}</ul>` : ''}
  ${S.einst.geloescht ? `<p class="klein">Bisher gelöscht: ${viele(S.einst.geloescht)}.</p>` : ''}
  <p class="klein">Deine Fotos verlassen das iPhone nicht. Die App arbeitet mit verkleinerten Kopien.</p>`;
}

export const sortieren = (S) => `<div class="s-kopf"><button type="button" class="rund klein-r" data-a="seite" data-x="start" aria-label="Zur Übersicht">${icon('links')}</button><p><b data-titel></b><small data-rest></small></p><button type="button" class="rund klein-r korb-k" data-a="seite" data-x="korb" aria-label="Papierkorb">${icon('korb')}<span data-korb></span></button></div>
  <div class="stapel" data-stapel></div>
  <div class="s-knoepfe"><button type="button" class="rund nein" data-a="wisch" data-x="weg" aria-label="In den Papierkorb">${icon('korb')}</button><button type="button" class="rund klein-r" data-a="rueckgaengig" aria-label="Rückgängig">${icon('zurueck')}</button><button type="button" class="rund ja" data-a="wisch" data-x="behalten" aria-label="Behalten">${icon('ok')}</button></div>
  <p class="s-hilfe" aria-hidden="true"><span>← Papierkorb</span><span>Behalten →</span></p>`;

const gitter = (fs) => `<ul class="gitter">${fs.map((f) => `<li><button type="button" data-a="ansehen" data-x="${f.id}" aria-label="${esc(f.name)}, ${datum(f)}"><img data-klein="${f.id}" alt=""></button></li>`).join('')}</ul>`;
export function korb(S) {
  const alle = S.korb(), hand = S.hand(), auto = alle.filter((f) => !hand.has(f.id)), manuell = alle.filter((f) => hand.has(f.id));
  if (!alle.length) return '<h1>Papierkorb</h1><p class="leer">Hier ist nichts. Fotos, die du nach links wischst, landen hier.</p>';
  if (S.einst.lauf) return ergebnis(S);
  const n = Math.min(S.einst.paket, auto.length);
  return `<h1>Papierkorb</h1><p>${viele(alle.length)}. Noch ist nichts gelöscht. Tippe ein Foto an, um es anzusehen oder zu behalten.</p>
  ${auto.length ? `${gitter(auto)}<div class="fest">${knopf('loeschen', auto.length > n ? `Die ersten ${n} löschen` : `${viele(n)} löschen`, { k: 'gefahr', i: 'korb' })}</div>` : ''}
  ${manuell.length ? `<h2>Von Hand löschen</h2><p>Der Dateiname dieser Fotos ist nicht eindeutig. Damit kein falsches Foto verschwindet, löschst du sie selbst in der Fotos-App.</p><ul class="hand">${manuell.map((f) => `<li><button type="button" data-a="ansehen" data-x="${f.id}" aria-label="Ansehen"><img data-klein="${f.id}" alt=""></button><span><b>${datum(f)}</b><small>${esc(stamm(f.name))}</small></span></li>`).join('')}</ul>${knopf('hand-fertig', 'Habe ich von Hand gelöscht')}` : ''}`;
}
function ergebnis(S) {
  const n = S.einst.lauf.length;
  return `<h1>Hat es geklappt?</h1><p>iOS sollte gefragt haben, ob <b>genau ${viele(n)}</b> gelöscht ${n === 1 ? 'werden darf' : 'werden dürfen'}.</p>
  ${knopf('lauf-ja', `Ja, ${viele(n)} gelöscht`, { k: 'haupt' })}
  ${knopf('lauf-zahl', 'Die Zahl war anders, ich habe abgelehnt')}
  ${knopf('lauf-nein', 'Es ist nichts passiert')}
  <p class="klein">Bei einer anderen Zahl gibt es Fotos mit gleichem Namen. Die App versucht es dann mit kleineren Paketen, bis das betroffene Foto gefunden ist.</p>
  <p class="klein">Aus Versehen etwas Falsches gelöscht? In der Fotos-App liegt es normalerweise 30 Tage unter „Zuletzt gelöscht“.</p>`;
}

export const anleitung = () => `<p>Eine Web-App darf auf dem iPhone keine Fotos löschen. Das übernimmt ein kleiner Kurzbefehl. Du baust ihn einmal, das dauert etwa fünf Minuten.</p>
  <ol class="schritte"><li>App <b>Kurzbefehle</b> öffnen, auf <b>+</b> tippen und den Kurzbefehl genau so nennen: <b>${KURZBEFEHL}</b></li>
  <li>Aktion <b>Text teilen</b>: Text = <b>Kurzbefehleingabe</b>, Trennung = <b>Neue Zeilen</b>.</li>
  <li>Aktion <b>Mit jedem wiederholen</b>: über den geteilten Text.</li>
  <li>In die Wiederholung hinein: Aktion <b>Fotos suchen</b> mit Filter <b>Name</b> – <b>ist</b> – <b>Wiederholungsobjekt</b>. Nicht „enthält“. Limit aus.</li>
  <li>Hinter „Wiederholen beenden“: Aktion <b>Fotos löschen</b> mit <b>Wiederholungsergebnisse</b>.</li></ol>
  <p><b>Zum Testen</b> mach zwei Screenshots und lösche nur diese beiden über die App. iOS muss dann genau 2 Fotos nennen.</p>
  <p>Lass in den Einstellungen von Kurzbefehle das Löschen <b>ohne Bestätigung</b> ausgeschaltet. Diese Nachfrage ist dein letzter Schutz.</p>
  <p class="klein">Je nach iOS-Version können die Aktionen etwas anders heißen.</p>`;

export const mehr = (S) => `<h1>Mehr</h1>
  <h2>Löschen einrichten</h2>${anleitung()}
  <h2>Schon sortierte Fotos</h2><p>Fotos, die du behalten hast, zeigt die App beim nächsten Auswählen nicht noch einmal. Gemerkt: ${S.gesehen.length}.</p>
  ${S.gesehen.length ? knopf('gesehen-leeren', 'Alle wieder zeigen') : ''}
  <h2>App leeren</h2><p>Entfernt alle Fotos und Entscheidungen aus dieser App. Deine Fotos-App bleibt unverändert.</p>${S.fotos.length ? knopf('leeren', 'App leeren', { k: 'rand' }) : ''}
  <p class="klein">Version ${VERSION}. Alles bleibt auf diesem Gerät.</p>`;

export function blatt(S) {
  const b = S.blatt; let h = '';
  if (b.art === 'loeschen') {
    h = S.einst.kurzbefehl ? `<h2>${viele(b.ids.length)} wirklich löschen?</h2><p>Gleich fragt iOS noch einmal nach. Erlaube es nur, wenn dort <b>genau ${b.ids.length}</b> steht.</p><a class="k gefahr" data-a="lauf-start" href="${esc(b.link)}">${icon('korb')}<span>Ja, löschen</span></a>${knopf('blatt-zu', 'Abbrechen')}`
      : `<h2>Einmal einrichten</h2>${anleitung()}${knopf('kb-fertig', 'Kurzbefehl ist fertig', { k: 'haupt' })}${knopf('blatt-zu', 'Später')}`;
  }
  if (b.art === 'foto') {
    const f = S.fotos.find((x) => x.id === b.id);
    h = `<div class="gross"><img data-gross="${f.id}" alt="${esc(f.name)}"></div><p><b>${datum(f)}</b><br><small>${esc(stamm(f.name))}</small></p>${f.status === 'weg' ? `${knopf('retten', 'Doch behalten', { x: f.id, k: 'haupt', i: 'ok' })}${knopf('blatt-zu', 'Im Papierkorb lassen')}` : knopf('blatt-zu', 'Schließen')}`;
  }
  if (b.art === 'frage') h = `<h2>${b.titel}</h2><p>${b.text}</p>${knopf(b.ja, b.knopf, { k: 'gefahr' })}${knopf('blatt-zu', 'Abbrechen')}`;
  if (b.art === 'einlesen') h = `<h2>Fotos werden geholt</h2><p data-stand role="status">${b.i} von ${b.n}</p><progress max="${b.n}" value="${b.i}"></progress><p class="klein">Lass die App solange offen.</p>${knopf('einlesen-stopp', 'Anhalten')}`;
  return `<div class="decke"><div class="blatt" role="dialog" aria-modal="true" tabindex="-1">${h}</div></div>`;
}
export const lupe = (f) => `<div class="lupe" role="dialog" aria-modal="true" aria-label="Foto vergrößert"><div class="lupe-feld"><img data-gross="${f.id}" alt="${esc(f.name)}"></div><button type="button" class="rund klein-r" data-a="lupe-zu" aria-label="Schließen">${icon('zu')}</button></div>`;
