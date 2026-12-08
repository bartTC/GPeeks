# GPeeks

Ziel: ein GPX-Viewer für Ultracycling-Events. Stand 8. Dezember 2026.

## To-do

Konkrete offene Punkte am jetzigen Stand: Prüfungen, bekannte Schwächen und Entscheidungen.

### Prüfen


- [ ] Manuelle Wegpunkte von Hand durchspielen: Rechtsklick-Menü auf der Karte, Editor im Reiter „Wegpunkte", Sichern (⌘S) und die Nachfrage bei ungesicherten Änderungen. Automatisch geprüft sind nur Liste, Kartenmarken und das Schreiben der Datei. Das Ziehen der Marke des aktiven Wegpunkts ist von Hand geprüft (7.12.2026).
- [ ] Sperre eines Wegpunkts (Schloss im Editor) durchspielen: gesperrt lässt sich die Marke nicht ziehen, und die Sperre steht nach dem Sichern und erneuten Öffnen noch in der Datei (`locked="true"`).
- [ ] Ausblenden eines Wegpunkts durchspielen: Auge beim Überfahren des Symbols in der Liste, Wischen in der Liste, ausgegraute Zeile, Marke auf Karte und im Höhenprofil weg. Geprüft ist nur das Schreiben und Zurücklesen: Ein ausgeblendeter Wegpunkt steht nicht als `<wpt>` in der Datei, sondern als `gpeeks:hidden` in den `<extensions>` von `<metadata>` (`GPeeks --edit-test`).
- [ ] Karoo: ob eine Datei mit dem Attribut `locked` in `gpeeks:waypoint` genauso importiert wird wie bisher.
- [ ] Karoo: ob eine Datei mit `gpeeks:settings` und `gpeeks:hidden` in den `<extensions>` von `<metadata>` importiert wird, und ob die ausgeblendeten Wegpunkte dort wirklich fehlen.
- [ ] Einstellungen in der Datei im Fenster durchspielen: Startzeit und Annahmen der Zeitschätzung ändern, sichern, andere Datei öffnen, zurückkehren. Geprüft ist nur das Schreiben und Zurücklesen per Kommandozeile (`GPeeks --settings-test ein.gpx aus.gpx`).
- [x] Karoo-Test (7.12.2026): Das Hammerhead-Dashboard zeigt GPX-Wegpunkte nur, wenn `<sym>` und `<type>` genau einer der neun Typen sind (Food, Water, Parking, Camping, Lodging, Geocache, Summit, Generic, Danger); andere Namen werden verworfen. Unsere `<extensions>`-Zeile (`gpeeks:waypoint`) stört den Import nicht. Offen: ob der Karoo `<cmt>` (Cut-off, Pause) irgendwo anzeigt.
- [ ] Mehrere Fenster durchspielen: „Neues Fenster" (⌘N), Datei aufs Dock-Symbol bei offener Datei (neues Fenster) und bei leerem Fenster (geht dort hinein), dieselbe Datei ein zweites Mal öffnen (ihr Fenster kommt nach vorn), „Datei schließen" (⇧⌘W, zurück zur Liste), ⌘W und roter Knopf mit ungesicherten Änderungen (Nachfrage), Sichern im richtigen Fenster nach Fensterwechsel, Beenden mit ungesicherten Änderungen in zwei Fenstern. Geprüft ist nur, dass die App startet und die übergebene Datei in einem Fenster öffnet.
- [ ] Zwei Dateien mit verschiedenen Startzeiten und Fahreinstellungen nebeneinander: Eine Änderung in einem Fenster darf das andere nicht neu rechnen.
- [ ] Widerrufen und Wiederholen (⌘Z, ⇧⌘Z) durchspielen: Wegpunkt hinzufügen, verschieben, umbenennen (ein Schritt je Name, nicht je Buchstabe), löschen, aus- und einblenden, Startzeit und Fahreinstellungen. Nach dem Sichern weiter zurückgehen und erneut sichern: Die Datei muss die Wegpunkte richtig enthalten. ⌘Z in den Einstellungen und im Sichern-Dialog gilt dem getippten Text. Nichts davon ist im Fenster geprüft.
- [ ] „Höhendaten nachladen" im Fenster durchspielen (Datei ohne `<ele>`, z. B. Routen-Export vom Karoo): Fortschritt, danach Profil, Anstiege, Farben und Zeitschätzung; sichern, neu öffnen. Geprüft ist nur per Kommandozeile (`GPeeks --elevation-test ein.gpx aus.gpx`): Laden, Schreiben, Zurücklesen. Gegen eine gemessene Fahrt (Morning_Ride, 83 km) ergeben die geladenen Höhen 1108 statt 1224 Hm.
- [ ] Fenster „Hammerhead Karoo Check" (Knopf mit Checkliste in der Symbolleiste) mit den anderen Fällen durchspielen: ausgeblendete Wegpunkte bei beiden Einstellungen von „Wegpunkte für das Gerät", „Einfache Namen" als Ziel, Datei schließen bei offenem Fenster.
- [ ] Drag-and-drop einer Datei ins Fenster ausprobieren.
- [ ] Menü „Zuletzt geöffnet" ausprobieren.

### Bekannte Schwächen

- [ ] Untergrund: Zuordnung über den nächsten, gleich laufenden Weg innerhalb von 30 m; an Kreuzungen und bei Radweg neben Straße kann sie danebenliegen. Wege ohne `surface`-Angabe werden nach Straßentyp geschätzt (Straße = Asphalt, `track` = Schotter, `path` = Naturweg).
- [ ] Untergrund: fließt nicht in die Zeitschätzung ein.
- [ ] Höhenprofil: Die Symbole der Wegpunkte weichen den Nummern der Anstiege nicht aus und können sie überdecken.
- [ ] Höhenprofil: Muss ein Cut-off oder eine Pause einem Wegpunkt-Symbol nach oben ausweichen, kommt eine zweite Zeile dazu und das Profil wird 22 Punkte niedriger; beim Zoomen kann es dadurch springen.

- [ ] Ausblenden: Der Wegpunkt wird beim Sichern aus seinem `<wpt>` in ein eigenes Element umgeschrieben. Was andere Programme an ihm ergänzt hatten (Links, Zeitstempel, fremde Extensions), geht dabei verloren, auch wenn er später wieder eingeblendet wird. Andere Programme sehen ausgeblendete Wegpunkte nicht; sichern sie die Datei neu, können sie fehlen.
- [ ] „Strecke ersetzen": Die übernommenen Wegpunkte werden in der neuen Datei neu geschrieben. Was andere Programme in der alten Datei an ihnen ergänzt hatten (Links, Zeitstempel, fremde Extensions), geht dabei verloren.
- [ ] Uhrzeiten gelten in der Zeitzone des Macs, nicht in der des Streckenpunkts.
- [ ] Ist das Fenster vollständig verdeckt oder der Bildschirm gesperrt, zeichnet MapKit weder Karte noch Track (nur die Marken erscheinen). Zweimal beobachtet; ob sich das Fenster von selbst erholt, sobald es sichtbar wird, ist nicht geprüft.
- [ ] Anstiegs-Etiketten weichen nur einander aus und können Ortsnamen, Kilometermarken und den Track verdecken.
- [ ] Kacheln von OpenStreetMap und CyclOSM werden auf Retina-Displays in einfacher Auflösung gezeichnet.

- [ ] Bedienung: Was etwas ausgraut, steht oft an einer ganz anderen Stelle des Fensters, und nichts sagt, wo. Zwei Fälle: „Uhrzeit" als Achse im Profil (unten) braucht die eingeschaltete Startzeit (Seitenpanel links); „Anstiege einfärben" ist ausgegraut, solange die Farbe auf Untergrund steht. Man muss wissen, was zu aktivieren ist, und dafür quer durchs Fenster. Zu lösen: am ausgegrauten Element sagen, was fehlt, oder es von dort aus einschalten lassen.

### Aufräumen

- [ ] Helle Farbvarianten entfernen: Die App läuft immer dunkel (`NSApp.appearance` in `main.swift`), die hellen Zweige (Streckenfarben, Karte, Höhenprofil) werden nicht mehr benutzt. Nicht wichtig.

### Entscheidungen


## Ideen

Mögliche Funktionen, noch nicht begonnen.

### Planung über mehrere Tage

- **Etappenteiler:** Tour nach Fahrzeit, Kilometern oder Höhenmetern in Tage teilen. Eigene Kennzahlen je Etappe, Trennmarken auf Karte und Profil.
- **Schlafpausen:** Längere Stopps an frei wählbaren Punkten einplanen, damit Uhrzeiten und Tag/Nacht bei Mehrtagestouren stimmen. Bisher gibt es nur gleichmäßig verteilte Pausen je Stunde Fahrzeit.

### Strecke und Versorgung

- **Versorgungspunkte aus OpenStreetMap:** Wasser, Supermärkte, Tankstellen, Radläden, Unterkünfte im Korridor um die Route (Overpass-API). Längste Strecke ohne Versorgung ausweisen.
- **Öffnungszeiten:** Bei Versorgungspunkten prüfen, ob sie zur geschätzten Ankunft offen haben.
- **Untergrund in der Zeitschätzung:** Schotter und Naturweg langsamer rechnen als Asphalt.
- **Tag/Nacht auf der Karte:** Nachtabschnitte bisher nur im Profil.

### Bedienung

- **Feste Markierungen:** Klick im Profil oder auf dem Track setzt einen Punkt. Zwischen zwei Punkten Distanz, Höhenmeter und Zeit anzeigen.
- **Mehrere Dateien:** Varianten oder Etappen gleichzeitig laden und vergleichen.
- **Wegpunkt per Kilometer setzen:** Feld im Editor, das die Position entlang des Tracks als Kilometer zeigt und ändern lässt.
- **„Wegpunkt hierher":** Rechtsklick auf die Karte versetzt den aktiven Wegpunkt an diese Stelle.
- **Sortierung der Anstiegs-Etiketten** wahlweise rein nach Höhenmetern (bisher Höhenmeter × Durchschnittssteigung).

### Ausgabe

- **Export:** Profil mit Anstiegen als Bild oder PDF; Anstiegstabelle zum Ausdrucken für den Vorbau.

### Karten

- **OpenTopoMap:** Kein Key nötig, wenige Zeilen.
- **Kacheln vorab laden:** Kacheln entlang der Route in den Cache holen. Bei CyclOSM wegen des langsamen Servers nur für kurze Abschnitte vertretbar.

### Weitergabe

- **App-Icon, Signierung, Notarisierung:** braucht volles Xcode; bisher wird nur mit den Command Line Tools gebaut.

## Verworfen

- **Wind und Wetter entlang der Route:** bewusst gestrichen.
- **Google Maps:** kein natives macOS-SDK, Key und Rechnungskonto nötig; Apples Satellitenbild deckt den Bedarf.
