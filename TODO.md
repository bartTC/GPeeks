# GPeeks

Ziel: ein GPX-Viewer für Ultracycling-Events. Stand 8. Dezember 2026.

## To-do

Konkrete offene Punkte am jetzigen Stand: bekannte Schwächen und Entscheidungen.

### Bekannte Schwächen

- [ ] Zeitschätzung: Der Hilfetext im Fahr-Panel (`RidePanel.swift`) sagt noch, der Untergrund werde nicht berücksichtigt; seit den Faktoren je Untergrund stimmt das nicht mehr.
- [ ] Untergrund: Zuordnung über den nächsten, gleich laufenden Weg innerhalb von 30 m; an Kreuzungen und bei Radweg neben Straße kann sie danebenliegen. Wege ohne `surface`-Angabe werden nach Straßentyp geschätzt (Straße = Asphalt, `track` = Schotter, `path` = Naturweg).
- [ ] Höhenprofil: Die Symbole der Wegpunkte weichen den Nummern der Anstiege nicht aus und können sie überdecken.
- [ ] Höhenprofil: Muss ein Cut-off oder eine Pause einem Wegpunkt-Symbol nach oben ausweichen, kommt eine zweite Zeile dazu und das Profil wird 22 Punkte niedriger; beim Zoomen kann es dadurch springen.

- [ ] Ausblenden: Der Wegpunkt wird beim Sichern aus seinem `<wpt>` in ein eigenes Element umgeschrieben. Was andere Programme an ihm ergänzt hatten (Links, Zeitstempel, fremde Extensions), geht dabei verloren, auch wenn er später wieder eingeblendet wird. Andere Programme sehen ausgeblendete Wegpunkte nicht; sichern sie die Datei neu, können sie fehlen.
- [ ] „Strecke ersetzen": Die übernommenen Wegpunkte werden in der neuen Datei neu geschrieben. Was andere Programme in der alten Datei an ihnen ergänzt hatten (Links, Zeitstempel, fremde Extensions), geht dabei verloren.
- [ ] Ist das Fenster vollständig verdeckt oder der Bildschirm gesperrt, zeichnet MapKit weder Karte noch Track (nur die Marken erscheinen). Zweimal beobachtet; ob sich das Fenster von selbst erholt, sobald es sichtbar wird, ist nicht geprüft.
- [ ] Anstiegs-Etiketten weichen nur einander aus und können Ortsnamen, Kilometermarken und den Track verdecken.
- [ ] Kacheln von OpenStreetMap und CyclOSM werden auf Retina-Displays in einfacher Auflösung gezeichnet.

- [ ] Bedienung: Was etwas ausgraut, steht oft an einer ganz anderen Stelle des Fensters, und nichts sagt, wo. Zwei Fälle: „Uhrzeit" als Achse im Profil (unten) braucht die eingeschaltete Startzeit (Seitenpanel links); „Anstiege einfärben" ist ausgegraut, solange die Farbe auf Untergrund steht. Man muss wissen, was zu aktivieren ist, und dafür quer durchs Fenster. Zu lösen: am ausgegrauten Element sagen, was fehlt, oder es von dort aus einschalten lassen.

### Aufräumen

- [ ] Helle Farbvarianten entfernen: Die App läuft immer dunkel (`NSApp.appearance` in `main.swift`), die hellen Zweige (Streckenfarben, Karte, Höhenprofil) werden nicht mehr benutzt. Nicht wichtig.

### Entscheidungen


## Ideen

Mögliche Funktionen, noch nicht begonnen.

### Strecke und Versorgung

- **Tag/Nacht auf der Karte:** Nachtabschnitte bisher nur im Profil.

### Bedienung

- **Feste Markierungen:** Klick im Profil oder auf dem Track setzt einen Punkt. Zwischen zwei Punkten Distanz, Höhenmeter und Zeit anzeigen.
- **„Wegpunkt hierher":** Rechtsklick auf die Karte versetzt den aktiven Wegpunkt an diese Stelle.
- **Sortierung der Anstiegs-Etiketten** wahlweise rein nach Höhenmetern (bisher Höhenmeter × Durchschnittssteigung).

### Ausgabe

- **Export:** Profil mit Anstiegen als Bild oder PDF; Anstiegstabelle zum Ausdrucken für den Vorbau.

### Karten

- **OpenTopoMap:** Kein Key nötig, wenige Zeilen.
- **Kacheln vorab laden:** Kacheln entlang der Route in den Cache holen. Bei CyclOSM wegen des langsamen Servers nur für kurze Abschnitte vertretbar.

## Verworfen

- **Etappen von selbst teilen** (nach Fahrzeit, Kilometern oder Höhenmetern): Etappen enden an Wegpunkten, das genügt.
- **Wind und Wetter entlang der Route:** bewusst gestrichen.
- **Google Maps:** kein natives macOS-SDK, Key und Rechnungskonto nötig; Apples Satellitenbild deckt den Bedarf.
