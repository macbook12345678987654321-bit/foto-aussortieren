# Recherche: Wie machen es die anderen?

Stand Dezember 2026. Grundlage sind Suchergebnisse mit App-Store-Texten und Vergleichsartikeln, keine eigenen Tests der Apps. Einige Vergleiche stammen von Anbietern eigener Foto-Apps. Preise können sich geändert haben.

## Marktüberblick

| App | Bedienung | Löschen | Preis |
|---|---|---|---|
| [Swipewipe](https://magazine.babelgum.com/swipewipe-review/) | Monat für Monat wischen, Fotos für später merken | erst nach einer Übersicht zum Bestätigen, dann „Zuletzt gelöscht“ | begrenzt kostenlos, Werbung, Abo |
| [Slidebox](https://apps.apple.com/us/app/slidebox-photo-cleaner-app/id984305203) | hoch wischen löscht, Alben antippen, Rückgängig | eigener Papierkorb, den man leert | Abo |
| [Gallery Cleaner Swipe](https://apps.apple.com/us/app/-/id6762485184) | wischen, Rückgängig, Gruppen für Screenshots und Doppelte | Ablage zum Prüfen vor dem Löschen | nicht ermittelt |
| [Swipe & Tidy](https://apps.apple.com/app/id6761130588) | wischen | nicht ermittelt | 50 Wischer am Tag frei, sonst 2,99 $ pro Woche, 19,99 $ pro Jahr oder 29,99 $ einmalig |

**Beschwerden** in [gesammelten Nutzerbewertungen zu Swipewipe](https://justuseapp.com/en/app/1583884012/swipewipe/reviews): ungewollte Abbuchungen und Abo-Zwang. Ein Update, das das Wischen durch langsames Scrollen ersetzte, [verärgerte Nutzer](https://kimola.com/reports/unlock-user-insights-on-photo-cleaner-swipewipe-update-app-store-us-147746).

## Was übernommen wurde

| Idee | In dieser App |
|---|---|
| Erst vormerken, dann gesammelt bestätigen | Papierkorb mit Übersicht, einzelne Fotos rettbar |
| Rückgängig | Pfeil in der Mitte, beliebig viele Schritte, auch nach Neustart |
| Monatsweise arbeiten mit Fortschritt | Monatsliste auf der Startseite |
| Behaltenes nicht erneut zeigen | App merkt sich Name und Aufnahmezeit |
| Einfaches, schnelles Wischen | Eine Karte, zwei Richtungen, dazu Knöpfe |

Nur in der Mac-App: Gruppen für Duplikate, ähnliche Fotos, Screenshots, Videos, große und unscharfe Dateien, mit Vorschlag für das beste Bild.

Weggelassen: Abo, Limits, Werbung, Konto.

### Wie die Mac-App Bilder vergleicht

Jedes Bild wird auf 24 × 24 Helligkeiten und 4 × 4 Farben verkleinert, daraus entstehen 112 Ja/Nein-Werte. Die Grenzwerte sind an 17 frei verfügbaren Beispielfotos mit künstlich veränderten Fassungen eingestellt. Bei „Normal“ wurden 88 % der leicht und 53 % der mittel verschobenen Fassungen erkannt und kein fremdes Motiv verwechselt. Das ist eine kleine Stichprobe, deine Fotos können sich anders verhalten.

## Warum der Umweg über Kurzbefehle?

Native Apps dürfen über iOS direkt auf die Mediathek zugreifen. Web-Apps nicht:

- Safari unterstützt die Datei-Schnittstelle zum Öffnen und Ändern echter Dateien [nicht](https://developer.chrome.com/articles/file-system-access/). Es gibt nur einen [abgeschotteten eigenen Speicher](https://web.dev/learn/pwa/os-integration).
- Fotos muss man im Auswahlfenster [selbst markieren](https://developer.apple.com/forums/thread/816515). Die App bekommt davon Kopien.

Kurzbefehle kann Fotos suchen und löschen. Das offene Projekt [photo-curator](https://github.com/TFL600/photo-curator) nutzt ebenfalls eine Wisch-Oberfläche mit Kurzbefehl. Laut Suchergebnis (das Projekt selbst wurde nicht gelesen) sind Dateinamen dort das Problem: Eine Liste mit 229 Namen traf 257 Fotos, unter anderem durch Live Photos, bearbeitete Kopien und erneut importierte Bilder. Daher Zahlenvergleich, kleine Pakete und „Von Hand löschen“.

Weitere Stolperfalle: Steht `image/heic` in der Auswahl, benennt Safari Fotos laut [Apple-Forum](https://developer.apple.com/forums/thread/743049) in `tempImage….heic` um. Die App fragt deshalb nur nach `image/*`.

## Direkt auf die Mediathek zugreifen

Native Apps nutzen Apples PhotoKit: ganze Mediathek, eindeutige Kennung je Foto, eine Nachfrage beim Löschen.

- **Mac:** umgesetzt, liegt in `mac/`. Läuft ohne Entwicklerkonto, nur mit einer Warnung beim ersten Öffnen.
- **iPhone:** technisch genauso möglich. Apple lässt eigene Apps aber nur über Xcode aufs Gerät. Mit kostenlosem Apple-Account läuft die Installation nach 7 Tagen ab und muss erneuert werden. Dauerhaft geht es mit dem Entwicklerprogramm (99 $ im Jahr). Über GitHub Pages ist es nicht möglich.
