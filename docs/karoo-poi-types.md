# Hammerhead Karoo: Typen von Wegpunkten

Die Typen, die das Hammerhead-Dashboard beim Bearbeiten einer Strecke für einen Wegpunkt (POI) anbietet: die Werte des Dropdowns „Type", abgelesen am 8. Dezember 2026 aus dem HTML der Seite. 35 Einträge, in der Reihenfolge des Dropdowns.

| Wert | Anzeige | GPeeks liest ihn als | Im GPX-Import bestätigt |
| --- | --- | --- | --- |
| `aid_station` | Aid Station | Checkpoint |  |
| `atm` | ATM | Sonstiges |  |
| `auto_lap` | Auto Lap | Sonstiges |  |
| `bar` | Bar | Verpflegung |  |
| `bike_parking` | Bike Parking | Parkplatz |  |
| `bike_share` | Bike Share | Sonstiges |  |
| `bike_shop` | Bike Shop | Laden |  |
| `camping` | Camping | Camping | ja |
| `caution` | Caution | Gefahr |  |
| `coffee` | Coffee | Verpflegung |  |
| `control` | Control | Checkpoint |  |
| `convenience_store` | Convenience Store | Laden |  |
| `ferry` | Ferry | Sonstiges |  |
| `first_aid` | First Aid | Checkpoint |  |
| `food` | Food | Verpflegung | ja |
| `gas_station` | Gas Station | Laden |  |
| `generic` | Generic | Sonstiges | ja |
| `geocache` | Geocache | Sonstiges | ja |
| `hospital` | Hospital | Sonstiges |  |
| `library` | Library | Sonstiges |  |
| `lodging` | Lodging | Unterkunft | ja |
| `monument` | Monument | Sonstiges |  |
| `park` | Park | Sonstiges |  |
| `parking` | Parking | Parkplatz | ja |
| `rest_stop` | Rest Stop | Verpflegung |  |
| `restroom` | Restroom | Toilette |  |
| `shopping` | Shopping | Laden |  |
| `shower` | Shower | Sonstiges |  |
| `summit` | Summit | Gipfel | ja |
| `swimming` | Swimming | Sonstiges |  |
| `trailhead` | Trailhead | Sonstiges |  |
| `transit_center` | Transit Center | Sonstiges |  |
| `viewpoint` | Viewpoint | Sonstiges |  |
| `water` | Water | Wasser | ja |
| `winery` | Winery | Verpflegung |  |

## Was die Spalten sagen

- **Wert** ist das `data-value` des Eintrags, wie das Dashboard ihn intern führt; **Anzeige** ist der Text im Dropdown.
- **GPeeks liest ihn als:** die Art, die `WaypointMapping` (`Sources/GPeeks/WaypointMapping.swift`) aus diesem Wort in `<sym>` oder `<type>` macht. Ob der Karoo beim Export genau diese Wörter schreibt, ist nicht geprüft: Der bisher einzige Export vom Karoo (eine Route ohne Wegpunkte) enthielt keine.
- **Im GPX-Import bestätigt:** Beim Test am 7. Dezember 2026 zeigte das Dashboard importierte Wegpunkte nur, wenn `<sym>` und `<type>` einer von neun Namen waren: Food, Water, Parking, Camping, Lodging, Geocache, Summit, Generic, Danger. Acht davon stehen in dieser Liste. „Danger" steht nicht im Dropdown; dort heißt der Eintrag „Caution".

## Von GPeeks zum Karoo

Was GPeeks für den Karoo in `<sym>` und `<type>` schreibt (`WaypointKind.gpxName(for:)` in `Sources/GPeeks/Waypoints.swift`). Nur Namen, die der Import annimmt: Ein Wegpunkt mit einem anderen Namen kommt auf dem Gerät gar nicht an. Die Art selbst steht daneben in `gpeeks:waypoint` und geht beim Zurücklesen nicht verloren.

| GPeeks | Karoo |
| --- | --- |
| Verpflegung, Laden | Food |
| Wasser | Water |
| Unterkunft | Lodging |
| Camping | Camping |
| Gipfel | Summit |
| Gefahr | Danger |
| Parkplatz | Parking |
| Checkpoint, Toilette, Sonstiges | Generic |

Passender wären Control für den Checkpoint, Restroom für die Toilette und Convenience Store für den Laden; der Import verwirft sie (siehe Test).

## Test des Imports (8. Dezember 2026)

Eine Datei mit je einem Wegpunkt pro Typ, der Anzeigetext in `<sym>` und `<type>` („Aid Station", „Control" …), ins Dashboard importiert: Angekommen sind nur die acht schon bekannten, jeder mit seinem Symbol: Camping, Food, Generic, Geocache, Lodging, Parking, Summit, Water. Die anderen 27 fehlen, auch Caution, Control, Aid Station, Restroom und Convenience Store. Mit „Danger" aus dem früheren Test bleibt es bei neun Namen, die der Import annimmt.

## Offen

- Ob der GPX-Import auch die übrigen Typen annimmt, etwa Control, Aid Station, Restroom, Convenience Store, Gas Station, Caution. Dann könnte GPeeks für den Karoo genauer schreiben: Checkpoint als Control statt Generic, Toilette als Restroom, Laden als Convenience Store statt Food (`WaypointKind.gpxName(for:)` in `Sources/GPeeks/Waypoints.swift`).
- In welcher Schreibweise der Import die Namen erwartet: wie die Anzeige („Aid Station") oder wie der Wert (`aid_station`).
