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

```
git clone https://github.com/macbook12345678987654321-bit/foto-aussortieren.git
open "foto-aussortieren/Fotos aussortieren.app"
```

Oder im Finder auf **Fotos aussortieren** doppelklicken. Danach den Zugriff auf Fotos erlauben, fertig. Du kannst die App auch in den Ordner „Programme“ ziehen.

Nimm `git clone` und nicht „Download ZIP“: Bei Dateien aus dem Browser warnt macOS, weil die App nicht bei Apple angemeldet ist. Dann hilft Systemeinstellungen → Datenschutz & Sicherheit → **Dennoch öffnen**.

### Was sie kann

| Bereich | Was passiert |
|---|---|
| **Alle durchwischen** | Links zum Löschen vormerken, rechts behalten: Pfeiltasten, ziehen oder zwei Finger. Auch nach Monaten |
| **Vergleichsbilder** | Beim Durchwischen siehst du links die Aufnahme davor und rechts die danach, mit Zeitabstand und ob sie schon behalten oder vorgemerkt ist. Darunter steht, ob es noch ähnliche gibt oder ob es das letzte ist |
| **Reihenfolge** | Der Reihe nach, Älteste zuerst, Größte zuerst oder Zufällig. Die Wahl bleibt gespeichert |
| **An diesem Tag** | Aufnahmen vom heutigen Datum aus früheren Jahren |
| **Jahre und Monate** | Nur einen Zeitraum durchwischen |
| **Herz** | Taste F oder das Herz oben markiert das Bild als Favorit, auch in der Fotos-App. Favoriten werden nie zum Sammellöschen angeboten |
| **Duplikate** | Gleiche Bilder in der ganzen Mediathek, auch verkleinerte Kopien. Alles außer dem besten ist vorgemerkt |
| **Ähnliche** | Fast gleiche Fotos, höchstens 10 Minuten auseinander. Vergleich in drei Stufen: streng, normal, locker |
| **Größer und kleiner** | Schieber oben rechts oder ⌘+ und ⌘− ändern die Bildgröße. In der großen Ansicht (Lupe) zoomst du mit + und −, Spreizen oder Doppelklick, Ziehen verschiebt den Ausschnitt |
| **Screenshots, Videos, Große Dateien** | Einzeln, als Bereich (⇧) oder alle auswählen |
| **Motive** | Selfies, eine Person, mehrere Personen, Gebäude und Stadt, Landschaft, Tiere, Essen, Pflanzen, Fahrzeuge, Dokumente, Panoramen, Serien- und Bildschirmaufnahmen. Jede Gruppe lässt sich gesammelt auswählen oder einzeln durchwischen |
| **Vielleicht unscharf** | Nur ein Hinweis, bitte selbst ansehen |
| **Löschauswahl** | Hier sammelt sich alles Markierte. Alles prüfen, einzelne retten, dann gesammelt löschen |

- Was du behalten hast, ist gespeichert und kommt beim Durchwischen nicht noch einmal, auch nach einem Neustart. Als Vergleichsbild kann es weiter erscheinen. Menü Fotos → „Behaltene wieder zeigen“ fängt neu an.
- Aktualisieren mit `git pull` behält deinen Fortschritt: Er liegt nicht im Ordner der App, sondern unter `~/Library/Application Support/Fotos aussortieren`.
- ⌘Z macht jeden Schritt rückgängig, auch das Sammeln vieler Fotos.
- Als „bestes“ gilt: Favorit, dann höhere Auflösung, dann Schärfe, dann Dateigröße.
- Favoriten werden nie zum Löschen vorgeschlagen.
- **Zwei Schritte:** Markieren löscht nichts. Gelöscht wird erst in der Löschauswahl: Die App fragt nach, danach fragt macOS. Gelöschte Fotos liegen normalerweise noch 30 Tage in Fotos unter „Zuletzt gelöscht“. **Mit iCloud-Fotos verschwinden sie auf allen Geräten.**
- Alles wird auf dem Mac berechnet, nichts wird hochgeladen. Der erste Durchgang dauert bei großen Mediatheken länger, danach kommen nur neue Fotos dazu.

### Was getestet ist

GitHub prüft bei jeder Änderung auf einem echten Mac (macOS 26, Intel) mit **erfundenen Bildern**: alle Regeln, 50.000 Aufnahmen, kaputte Dateien, leere Mediathek, jede Seite, Pfeiltasten, ⌘Z, Ziehen, Anklicken, Sammelauswahl, Videos abspielen, Nachfrage und Löschen. Die Motiverkennung läuft zusätzlich über eine kleine Auswahl echter Beispielfotos. Bildschirmfotos: [mac/nachweis](mac/nachweis).

**Nicht getestet:** das Löschen in einer echten Fotos-Mediathek, Videos aus iCloud, das Setzen von Favoriten, Selfies, Panoramen, Serien und Bildschirmaufnahmen in einer echten Mediathek, Wischen auf dem Trackpad und Macs mit Apple-Chip (die App enthält eine Fassung dafür). Fang deshalb mit zwei unwichtigen Screenshots an.

### Grenzen

- Fotos, die nur in iCloud liegen und keine Vorschau auf dem Mac haben, werden nicht verglichen. Durchwischen geht trotzdem.
- Ähnliche Fotos mit stark geändertem Bildausschnitt werden nicht immer erkannt.
- Motive wie Gebäude oder Tiere schätzt Apples Bilderkennung auf deinem Mac. Einzelne Bilder fehlen oder landen falsch. Nach Namen lässt sich nicht sortieren, die gibt Apple nicht an andere Apps weiter.
- Dateigrößen sind ungefähr.

### Selbst bauen und testen

```
mac/bauen.sh         # baut nach mac/bau/ (braucht Apples Befehlszeilenwerkzeuge)
mac/bauen.sh test    # prüft Regeln und Ablauf mit erfundenen Fotos
"Fotos aussortieren.app/Contents/MacOS/FotosAussortieren" --probe    # ausprobieren mit erfundenen Bildern
```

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
| `mac/` | Mac-App in Swift. `Kern.swift` Regeln und Speicher, `Vergleich.swift` Bildvergleich, `Mediathek.swift` Zugriff auf Fotos, `Modell.swift` Ablauf, `Ansichten.swift` und `Kategorien.swift` Oberfläche |
| `Fotos aussortieren.app` | Fertige Mac-App, gebaut von GitHub aus `mac/` |

**Bei jeder Änderung** die Nummer in `js/version.js` **und** `sw.js` erhöhen, sonst bekommt das iPhone die neue Fassung nicht. Neue Dateien in die Liste in `sw.js` eintragen.

```
npm start    # http://localhost:8080/foto-aussortieren/
npm test     # Regeln und kompletter Durchlauf im Browser (braucht Playwright)
```

Marktvergleich und Begründungen: [RECHERCHE.md](RECHERCHE.md)
