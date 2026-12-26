# Fotos aussortieren

App zum Aufräumen der Fotos: nach **rechts** wischen behält, nach **links** wischen legt in den Papierkorb. Gelöscht wird erst, wenn du den Papierkorb geprüft und bestätigt hast.

Läuft offline, ohne Konto, ohne Werbung, ohne Abo. Die Fotos verlassen dein Gerät nicht.

## Zwei Fassungen

| | Mac-App | Web-App fürs iPhone |
|---|---|---|
| Fotos | ganze Mediathek, auch Videos | nur was du auswählst, keine Videos |
| Löschen | direkt, mit Nachfrage von macOS | über einen selbst gebauten Kurzbefehl |
| Erkennung | eindeutige Kennung je Foto | Dateiname, kann doppelt vorkommen |

**Empfehlung: die Mac-App.** Mit eingeschalteten iCloud-Fotos gilt jede Löschung auch auf dem iPhone.

## Mac-App

Braucht macOS 13 oder neuer.

1. [Mac-App unter Actions](../../actions/workflows/mac.yml) öffnen, den obersten grünen Lauf anklicken und unten **Fotos-aussortieren-Mac** laden (bei GitHub angemeldet sein).
2. Entpacken und die App in den Ordner „Programme“ ziehen.
3. Beim ersten Öffnen warnt macOS, weil die App nicht bei Apple angemeldet ist. Dann: **Systemeinstellungen → Datenschutz & Sicherheit → Dennoch öffnen**.
4. Zugriff auf Fotos erlauben.

Bedienung: Pfeiltasten ← →, ziehen oder mit zwei Fingern wischen. ⌘Z macht rückgängig. Der Papierkorb löscht erst nach deiner Bestätigung.

Wer der fertigen Datei nicht traut, baut sie selbst: `mac/bauen.sh` (braucht Apples Befehlszeilenwerkzeuge). Mit erfundenen Bildern ausprobieren: `"mac/bau/Fotos aussortieren.app/Contents/MacOS/FotosAussortieren" --probe`

GitHub baut die App bei jeder Änderung neu, prüft Regeln und Ablauf mit erfundenen Fotos und startet sie einmal. **Mit einer echten Mediathek ist sie noch nicht getestet.** Nach einer neuen Fassung kann macOS erneut nach dem Zugriff fragen. Deine Entscheidungen bleiben erhalten.

# Web-App fürs iPhone

## So läuft es ab

1. **Auswählen:** 50 bis 200 Fotos aus der Mediathek holen.
2. **Wischen:** rechts behalten, links Papierkorb. Knöpfe gehen auch. Antippen vergrößert, der Pfeil macht rückgängig.
3. **Prüfen:** Im Papierkorb alles noch einmal ansehen und einzelne Fotos retten.
4. **Löschen:** in der App bestätigen, danach fragt iOS noch einmal nach.
5. Gelöschte Fotos liegen normalerweise noch 30 Tage in der Fotos-App unter „Zuletzt gelöscht“.

Du kannst jederzeit aufhören, der Stand bleibt. Fotos sind nach Monaten geordnet. Was du behalten hast, zeigt die App beim nächsten Auswählen nicht noch einmal.

## Aufs iPhone bringen

1. **Repo öffentlich machen** (bei kostenlosem GitHub-Konto nötig): Settings → General → Danger Zone → Change visibility. Im Repo liegt nur der Code, keine Fotos.
2. **Settings → Pages:** Source „Deploy from a branch“, Branch `main`, Ordner `/ (root)`, Save.
3. Nach ein bis zwei Minuten läuft sie unter https://macbook12345678987654321-bit.github.io/foto-aussortieren/
4. Adresse in **Safari** öffnen → Teilen → **Zum Home-Bildschirm**. Danach nur noch über das Symbol starten.

## Löschen einrichten (einmal)

Eine Web-App darf auf dem iPhone keine Fotos aus der Mediathek löschen. Die App übergibt deshalb die Dateinamen an einen Kurzbefehl, den du einmal selbst baust:

1. Neuer Kurzbefehl mit genau diesem Namen: **Fotos aussortieren**
2. **Text teilen:** Kurzbefehleingabe, Trennung „Neue Zeilen“
3. **Mit jedem wiederholen:** über den geteilten Text
4. Darin **Fotos suchen:** Filter „Name“ „ist“ „Wiederholungsobjekt“, Limit aus
5. Nach „Wiederholen beenden“ **Fotos löschen:** „Wiederholungsergebnisse“

**Zuerst mit zwei Screenshots testen.** „Löschen ohne Bestätigung“ in den Einstellungen von Kurzbefehle nie einschalten.

### Schutz vor falschen Löschungen

Dateinamen wie `IMG_1234` können in der Mediathek mehrfach vorkommen. Deshalb:

- Die App nennt die erwartete Anzahl. Zeigt iOS eine andere Zahl, lehnst du ab. Die App halbiert dann das Paket, bis das betroffene Foto gefunden ist.
- Fotos, deren Name in der App doppelt vorkommt oder von iOS erfunden ist (`image.jpg`), gehen nie an den Kurzbefehl. Sie stehen unter „Von Hand löschen“.
- Höchstens 20 Fotos je Durchgang.

**Restrisiko:** Die Anzahl kann zufällig stimmen, obwohl ein anderes Foto gemeint ist. Schau dir die Nachfrage von iOS deshalb an.

## Noch nicht geprüft

Getestet ist die App in Chromium mit erzeugten Bildern. **Auf einem echten iPhone ist noch offen:**

- ob der Kurzbefehl so funktioniert und seine Aktionen genau so heißen
- ob iOS beim Auswählen die echten Dateinamen und das Aufnahmedatum mitgibt
- wie schnell das Holen vieler Fotos ist, vor allem wenn sie in iCloud liegen

## Grenzen

- Nur Fotos, keine Videos.
- iOS gibt keinen Zugriff auf die ganze Mediathek. Die Fotos musst du auswählen.
- Doppelte, ähnliche oder unscharfe Fotos sucht die App nicht von selbst.

## Aufbau

Web-App: nur HTML, CSS und JavaScript, ohne Build und ohne fremde Bibliotheken, wie bei der Workout-App.

| Ort | Inhalt |
|---|---|
| `js/kern.js` | Regeln: Wischen, Namen prüfen, Datum lesen, Link zum Kurzbefehl |
| `js/app.js` | Steuerung |
| `js/seiten.js` | Alle Seiten |
| `js/stapel.js` | Kartenstapel und Wischgeste |
| `js/bilder.js` | Fotos einlesen und verkleinern (höchstens 1600 Pixel) |
| `js/speicher.js` | IndexedDB, nur auf dem Gerät |
| `sw.js` | Offline-Betrieb und Updates |
| `mac/` | Mac-App in Swift. `Kern.swift` Regeln, `Mediathek.swift` Zugriff auf Fotos, `Modell.swift` Ablauf, `Ansichten.swift` Oberfläche |

**Bei jeder Änderung** die Nummer in `js/version.js` **und** `sw.js` erhöhen, sonst bekommt das iPhone die neue Fassung nicht. Neue Dateien in die Liste in `sw.js` eintragen.

```
npm start    # http://localhost:8080/foto-aussortieren/
npm test     # Regeln und kompletter Durchlauf im Browser (braucht Playwright)
```

Marktvergleich und Begründungen: [RECHERCHE.md](RECHERCHE.md)
