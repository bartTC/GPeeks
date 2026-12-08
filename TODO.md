# GPeeks

Ziel: ein GPX-Viewer für Ultracycling-Events. Stand 8. Dezember 2026.

## To-do

Konkrete offene Punkte am jetzigen Stand: Prüfungen, bekannte Schwächen und Entscheidungen.

### Prüfen

- [ ] Untergrund im Fenster durchspielen: Auswahl „Farben" auf „Untergrund", Nachfrage mit Größe, Download mit Fortschritt. Geprüft sind der Kommandozeilenlauf (`GPeeks --surface datei.gpx`) und die Anzeige eines fertigen Ergebnisses.

- [ ] Manuelle Wegpunkte von Hand durchspielen: Rechtsklick-Menü auf der Karte, Editor im Reiter „Wegpunkte", Sichern (⌘S) und die Nachfrage bei ungesicherten Änderungen. Automatisch geprüft sind nur Liste, Kartenmarken und das Schreiben der Datei. Das Ziehen der Marke des aktiven Wegpunkts ist von Hand geprüft (7.12.2026).
- [ ] Sperre eines Wegpunkts (Schloss im Editor) durchspielen: gesperrt lässt sich die Marke nicht ziehen, und die Sperre steht nach dem Sichern und erneuten Öffnen noch in der Datei (`locked="true"`).
- [ ] Karoo: ob eine Datei mit dem Attribut `locked` in `gpeeks:waypoint` genauso importiert wird wie bisher.
- [ ] Karoo: ob eine Datei mit `gpeeks:settings` in den `<extensions>` von `<metadata>` importiert wird.
- [ ] Einstellungen in der Datei im Fenster durchspielen: Startzeit und Annahmen der Zeitschätzung ändern, sichern, andere Datei öffnen, zurückkehren. Geprüft ist nur das Schreiben und Zurücklesen per Kommandozeile (`GPeeks --settings-test ein.gpx aus.gpx`).
- [x] Karoo-Test (7.12.2026): Das Hammerhead-Dashboard zeigt GPX-Wegpunkte nur, wenn `<sym>` und `<type>` genau einer der neun Typen sind (Food, Water, Parking, Camping, Lodging, Geocache, Summit, Generic, Danger); andere Namen werden verworfen. Unsere `<extensions>`-Zeile (`gpeeks:waypoint`) stört den Import nicht. Offen: ob der Karoo `<cmt>` (Cut-off, Pause) irgendwo anzeigt.
- [ ] Drag-and-drop einer Datei ins Fenster ausprobieren.
- [ ] Menü „Zuletzt geöffnet" ausprobieren.

### Bekannte Schwächen

- [ ] Untergrund: Die heruntergeladenen OSM-Auszüge (`~/Library/Caches/GPeeks/osm`, je Region 100 MB bis über 1 GB) werden nie aktualisiert und lassen sich in der App nicht löschen. Es fehlt eine Verwaltung in den Einstellungen.
- [ ] Untergrund: Zuordnung über den nächsten, gleich laufenden Weg innerhalb von 30 m; an Kreuzungen und bei Radweg neben Straße kann sie danebenliegen. Wege ohne `surface`-Angabe werden nach Straßentyp geschätzt (Straße = Asphalt, `track` = Schotter, `path` = Naturweg).
- [ ] Untergrund: fließt nicht in die Zeitschätzung ein.
- [ ] Höhenprofil: Die Symbole der Wegpunkte weichen den Nummern der Anstiege nicht aus und können sie überdecken.
- [ ] Höhenprofil: Muss ein Cut-off oder eine Pause einem Wegpunkt-Symbol nach oben ausweichen, kommt eine zweite Zeile dazu und das Profil wird 22 Punkte niedriger; beim Zoomen kann es dadurch springen.

- [ ] „Strecke ersetzen": Die übernommenen Wegpunkte werden in der neuen Datei neu geschrieben. Was andere Programme in der alten Datei an ihnen ergänzt hatten (Links, Zeitstempel, fremde Extensions), geht dabei verloren.
- [ ] Uhrzeiten gelten in der Zeitzone des Macs, nicht in der des Streckenpunkts.
- [ ] Ist das Fenster vollständig verdeckt oder der Bildschirm gesperrt, zeichnet MapKit weder Karte noch Track (nur die Marken erscheinen). Zweimal beobachtet; ob sich das Fenster von selbst erholt, sobald es sichtbar wird, ist nicht geprüft.
- [ ] Anstiegs-Etiketten weichen nur einander aus und können Ortsnamen, Kilometermarken und den Track verdecken.
- [ ] Kacheln von OpenStreetMap und CyclOSM werden auf Retina-Displays in einfacher Auflösung gezeichnet.

### Geplant

- [ ] Einheiten umschaltbar: metrisch (km, m, km/h) oder imperial (mi, ft, mph), Voreinstellung nach der Region des Systems. Betrifft Statuszeile, Höhenprofil-Achsen, Kilometermarken, Anstiegsliste und -schwellen, Wegpunkte und die Einstellungen.

### Entscheidungen

- [ ] OpenCycleMap: Thunderforest-Key besorgen, falls die Karte gewünscht ist.
- [ ] Abfahrten: Farbe und Fähnchen sind seit 7.12.2026 abgeschaltet und aus dem Panel genommen, der Code ist noch da (`ViewerModel.descentsShown`). Entscheiden, ob sie ganz herausfallen; in der Seitenleiste stehen sie weiterhin.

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

- **OpenCycleMap:** Key in den Einstellungen eintragbar machen. Hängt an der Entscheidung oben.
- **OpenTopoMap:** Kein Key nötig, wenige Zeilen.
- **Kacheln vorab laden:** Kacheln entlang der Route in den Cache holen. Bei CyclOSM wegen des langsamen Servers nur für kurze Abschnitte vertretbar.

### Weitergabe

- **App-Icon, Signierung, Notarisierung:** braucht volles Xcode; bisher wird nur mit den Command Line Tools gebaut.

## Verworfen

- **Wind und Wetter entlang der Route:** bewusst gestrichen.
- **Google Maps:** kein natives macOS-SDK, Key und Rechnungskonto nötig; Apples Satellitenbild deckt den Bedarf.
