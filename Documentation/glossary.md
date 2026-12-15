# Glossary

The words GPeeks uses for its things, in the code, in the interface and in these
documents. One thing has one name: a new word for something that has one already
makes the next reader look for a difference that is not there.

German is what the interface says (`Resources/de.lproj/Localizable.strings`).
Where there is no German word, the thing does not appear in the interface.

Use the English and German columns for wording in the interface and
documentation. “What it is” explains the user-facing meaning; the last column
locates the corresponding code. Start with route and waypoint terms, then
planning, supply and window terms.

## The route

| Word | German | What it is | In the code |
| -- | -- | -- | -- |
| track | Strecke | The line of the route, whatever the file calls it: `<trk>` or `<rte>`. "Route" is used for the trip as a whole, with its waypoints and plan. | `GPXTrack` |
| segment |  | A part of the track that the file keeps apart (`<trkseg>`, `<rte>`). Between two segments is a gap. | `GPXTrack.segments` |
| point |  | A point of the track as it is in the file, with its distance from the start. | `TrackPoint` |
| distance |  | Metres along the track from its start. Every place on the track is named by it. | `distance` |
| stretch |  | One of the equally long pieces, about 100 m, the track is cut into. The basis of gradient, time, surface and daylight. | `GradeSegment`, `GPXTrack.stretches` |
| run |  | Neighbouring points of one gradient band: one line on the map. | `TrackRun` |
| gradient, grade | Steigung | Rise over run in per cent; negative downhill. | `grade` |
| band |  | A range of gradients with one colour. There are two scales of them, for a bike and on foot. | `GradePalette.Band` |
| section | Abschnitt | The part of the track that is chosen or zoomed to. | `zoom`, `SectionStats` |
| climb | Anstieg | A part of the track that goes up enough to count. | `Climb` |
| descent | Gefälle | The same downhill. In the code a descent is a `Climb` with a negative gain. | `Climb.isDescent` |
| category |  | 4 to 1 and HC, as in road racing. None on a route on foot. | `Climb.category` |
| elevation, height | Höhe | Metres above sea level. | `elevation` |
| ascent | Anstieg | The metres climbed in all, on a track or a part of it. German has one word for this and for a climb. | `ascent` |
| elevation profile | Höhenprofil | The picture of height over distance, below the map. | `ElevationPanel` |
| surface | Untergrund | What the road is made of: asphalt, cobbles & paving, compacted, gravel, dirt, unknown. | `SurfaceKind` |

## Waypoints

| Word | German | What it is | In the code |
| -- | -- | -- | -- |
| waypoint | Wegpunkt | A place the file names: a `<wpt>`, or a hidden one. | `Waypoint` |
| kind |  | What a waypoint is: food, water, shop, toilet, lodging, camping, checkpoint, summit, danger, parking, ferry, transport, gas station, other. | `WaypointKind` |
| checkpoint | Checkpoint | Where an event checks, feeds or repairs. The kind that usually has a cut-off. | `.checkpoint` |
| cut-off | Cut-off | When the athlete has to be through a waypoint at the latest. | `Waypoint.cutoff` |
| finish time | Zielzeit | When the finish closes: the cut-off of the finish, which the file and the code call so, under the name it has in the interface. A setting of the route, set in the finish's row of the list of waypoints, by a button as the start's time is. | `FileSettings.cutoff` |
| stop | Pause | The time the athlete plans to stay at a waypoint: a meal, a sleep. | `Waypoint.stop` |
| breaks | Pausen je Stunde | Minutes of stopping per hour in motion that nobody plans. A setting of the route, not of a waypoint. | `RideSettings.pauseMinutes`, `FootSettings.pauseMinutes` |
| reserve, buffer | Puffer | The time between the estimated arrival and the cut-off. "Reserve" in the code, "Buffer" in the interface. | `cutoffReserve` |
| hidden | ausgeblendet | A waypoint not drawn on the map or in the profile. It stays in the list and still counts for the times. | `Waypoint.hidden` |
| off the track | abseits der Strecke | A waypoint further from the track than the limit: it has no distance and no times. | `Waypoint.distance == nil` |
| note | Notiz | A waypoint's `<desc>`. | `Waypoint.note` |
| source |  | Which of the file's `<wpt>` elements a waypoint is. The writer needs it. | `Waypoint.source` |
| stage | Etappe | A part of the track that ends at a waypoint where the athlete stops, or at the finish. | `Stage` |
| ends a stage | Etappenziel | Said of a waypoint, by its kind or set by hand. | `Waypoint.endsStage` |
| device | Gerät | The GPS device the waypoints are written for. | `WaypointTarget` |

## The plan

| Word | German | What it is | In the code |
| -- | -- | -- | -- |
| time estimate |  | The model that gives a speed for every stretch. | `TimeEstimate` |
| sport | Sportart | What a route is for: cycling, hiking or running. A setting of the route; it says which model the time estimate uses. | `Sport`, `FileSettings.sport` |
| riding time, walking time, running time | Fahrzeit, Gehzeit, Laufzeit | Time in motion, without breaks and stops, as the interface calls it for each sport. The code and the tools for an assistant say moving time for all (`moving_s`). | `TimeEstimate.movingTime`, `Sport.movingTime` (the name in the interface) |
| speed on the flat, pace on the flat | Tempo in der Ebene, Pace in der Ebene | On foot: the speed on flat, firm ground, the one number the model starts from. Hiking sets it in km/h, running as a pace (minutes for a kilometre or a mile); it is kept in km/h. On a bike it is a result, shown in the panel. | `FootSettings.pace` |
| elapsed |  | Time since the start: moving time, breaks and planned stops. | `elapsed(at:)` |
| start | Start | The planned start of the route, a date and a time. | `FileSettings.start` |
| arrival, departure | Ankunft, Abfahrt | The time of day at a waypoint, before and after its stop. | `clockTime(at:)` |
| maximum ascent per hour | Max. Aufstieg je Stunde | On foot: the most metres of height gained in an hour, a setting of the route. A limit, not an average. Uphill no stretch is walked faster than it allows. | `FootSettings.climbRate` |
| settings of the route |  | What the file keeps of the plan: start, day and night, the sport and what the estimate assumes for it (rider and bike, or a speed on foot). | `FileSettings` |
| notes | Notizen | What the athlete has written down about the route as a whole: plain text on the Route tab of the side panel and in the route plan, kept in the file (`gpeeks:notes`). No device shows them. Not a waypoint's note, which is its `<desc>`. | `ViewerModel.notes` |
| offset |  | Two things. Of the rider, walker or runner: km/h added to the speed of the model. Of a place of supply: metres from the track. | `RideSettings.offset`, `FootSettings.offset`, `SupplyPlace.offset` |
| dusk, dawn, night | Dämmerung, Nacht | Sun below the horizon; night from 6° below. | `DarkSpan` |
| route plan | Routenplan | The route as a text for the phone. | `RoutePlan` |

## Supply

| Word | German | What it is | In the code |
| -- | -- | -- | -- |
| supply | Versorgung | Where an athlete gets water, food or a bed. | `SupplyLoader` |
| place, suggestion | Versorgungspunkt | A place from OpenStreetMap near the track. A suggestion until it is taken over as a waypoint. | `SupplyPlace` |
| reach |  | How far from the track a place may be. | `SupplyLoader.reach` |
| rank |  | How much a place has to offer, 1 to 4. | `SupplyPlace.rank` |
| gap |  | The longest part of the track without a place of the chosen kinds. | `supplyGap` |
| extract |  | The OpenStreetMap data of one region, as Geofabrik offers it. "Map data" in the interface. | `OSMExtract` |

## The window

| Word | German | What it is | In the code |
| -- | -- | -- | -- |
| start window |  | The window without a file: the recently opened files as cards. | `Dashboard` |
| display panel | Anzeige | The panel on the map, shown and hidden by its button in the toolbar. The one place that says how the route is drawn on the map and in the profile: what the colours show (the surface, and on it the gradient of the climbs and descents, each switched by itself) and which marks stand on it (kilometre markers, waypoints, climbs, descents). An assistant sets them with `set_display`. | `ContentView.displayPanel`, `DisplaySetting`, `ViewerModel.fill` |
| side panel | Seitenleiste | The panel on the right, with three tabs: Route, for what belongs to the route as a whole (what the time estimate assumes, and the notes); Grades, the climbs in route order and below them the descents; and Waypoints, those on the track in route order and below them those off the track. The lower part of each list is folded away under its heading until the heading is clicked, or one of its entries on the map or above the profile. | `SidePanel` |
| flag | Fähnchen | A numbered label of a climb, or the label of a suggestion, on the map. |  |
| assistant | KI-Agent | A program such as Claude Desktop that reads and changes the open routes for the user, through the tools GPeeks gives it. "AI agent" in the interface. | `MCPTools`, `AgentAccess` |
| tool |  | One thing an assistant can ask of GPeeks or have it do, such as `get_waypoints`. | `MCPTools.definitions` |
| prompt |  | A text GPeeks gives an assistant for its user to pick instead of typing it, such as `route_report`. It says which tools to read and what to make of their answers. | `MCPPrompts.definitions` |
| picture |  | The map or the elevation profile of a route as a file, the map a JPEG and the profile a PNG, which an assistant asks for with `take_picture` and the athlete saves with File › Save Picture. Drawn at a size of its own, 2400 by 1600 pixels for the map and 2000 by 600 for the profile, not taken of the window. | `RoutePicture` |
| id of a route, id of a waypoint |  | What an assistant names a route or a waypoint by: the first eight hex digits of the SHA-256 of the file's path; the waypoint's number after a mark that is another each time the file is read. | `MCPTools.routeID`, `MCPTools.waypointID` |
| marker |  | A waypoint on the map: its symbol in a pill on a line, followed by its cut-off and stop, and at the end the number of the stage it ends, white on dark. |  |
