# Fotos aussortieren

Handy-App zum Aufräumen der Fotos: nach **rechts** wischen behält, nach **links** wischen legt in den Papierkorb. Gelöscht wird erst, wenn du den Papierkorb geprüft und bestätigt hast.

Läuft offline, ohne Konto, ohne Werbung, ohne Abo. Die Fotos verlassen das Handy nicht.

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

Nur HTML, CSS und JavaScript, ohne Build und ohne fremde Bibliotheken, wie bei der Workout-App.

| Ort | Inhalt |
|---|---|
| `js/kern.js` | Regeln: Wischen, Namen prüfen, Datum lesen, Link zum Kurzbefehl |
| `js/app.js` | Steuerung |
| `js/seiten.js` | Alle Seiten |
| `js/stapel.js` | Kartenstapel und Wischgeste |
| `js/bilder.js` | Fotos einlesen und verkleinern (höchstens 1600 Pixel) |
| `js/speicher.js` | IndexedDB, nur auf dem Gerät |
| `sw.js` | Offline-Betrieb und Updates |

**Bei jeder Änderung** die Nummer in `js/version.js` **und** `sw.js` erhöhen, sonst bekommt das iPhone die neue Fassung nicht. Neue Dateien in die Liste in `sw.js` eintragen.

```
npm start    # http://localhost:8080/foto-aussortieren/
npm test     # Regeln und kompletter Durchlauf im Browser (braucht Playwright)
```

Marktvergleich und Begründungen: [RECHERCHE.md](RECHERCHE.md)
