import type { Frame } from "./components/PictureSteps.astro";
import waypoints from "../../Screenshots/en/waypoints.png";
import deviceCheck from "../../Screenshots/en/on-the-device.png";
import cutOffs from "../../Screenshots/en/cut-offs.png";
import noStop from "../../Screenshots/en/no-stop.png";
import stop from "../../Screenshots/en/stop.png";
import night from "../../Screenshots/en/daylight-night.png";
import dusk from "../../Screenshots/en/daylight-dusk.png";
import day from "../../Screenshots/en/daylight-day.png";
import route from "../../Screenshots/en/water-route.png";
import search from "../../Screenshots/en/water-search.png";
import filter from "../../Screenshots/en/water-filter.png";
import water from "../../Screenshots/en/water-stops.png";
import appleMaps from "../../Screenshots/en/mountain-quest/apple-maps.png";
import satellite from "../../Screenshots/en/mountain-quest/satellite.png";
import openStreetMap from "../../Screenshots/en/mountain-quest/openstreetmap.png";
import cyclOSM from "../../Screenshots/en/mountain-quest/cyclosm.png";
import profile from "../../Screenshots/en/elevation.png";
import climbs from "../../Screenshots/en/mountain-quest/climbs.png";
import surface from "../../Screenshots/en/mountain-quest/surface.png";
import gradient from "../../Screenshots/en/alps/gradient.png";
import average from "../../Screenshots/en/alps/average.png";
import section from "../../Screenshots/en/section.png";
import cycling from "../../Screenshots/en/sport-cycling.png";
import hiking from "../../Screenshots/en/sport-hiking.png";
import running from "../../Screenshots/en/sport-running.png";

export const pictures = {
  waypoints: {
    image: waypoints, label: "Waypoints",
    alt: "The first three rest stops on the MSR map and all seven in the waypoint list and above the elevation profile.",
    text: "The orange markers are food stops. The sidebar shows when you’ll arrive and when each stop closes.",
  } satisfies Frame,
  deviceCheck: {
    image: deviceCheck, label: "Waypoint check",
    alt: "Hammerhead Karoo Check in GPeeks. Green ticks confirm that all seven MSR rest stops keep their Food type.",
    text: "See how your stops will appear before you send the GPX. The green ticks mean all seven keep their food symbol on the Karoo.",
  } satisfies Frame,
  cutOffs: {
    image: cutOffs,
    alt: "The waypoint list shows seven minutes left at Nossentiner Hütte and a missed cut-off at Alt Schönau.",
  },
};

export const stops: Frame[] = [
  { image: noStop, alt: "The stages without a stop in Röbel, finishing at 21:18.", label: "No stop" },
  { image: stop, alt: "A one-hour stop in Röbel moves the finish to 22:18, after sunset.", label: "1 h stop" },
];

export const daylight: Frame[] = [
  {
    image: night, label: "11:30", alt: "The blue night band covers the final part of the climb.",
    text: "Arrival at 23:34. The last 1.8 km are in darkness.",
  },
  {
    image: dusk, label: "09:30", alt: "Twilight begins at kilometre 21.6, just below the summit.",
    text: "Arrival at 21:34. The sun sets about 18 minutes before you reach the summit.",
  },
  {
    image: day, label: "05:30", alt: "The full elevation profile is in daylight.",
    text: "Arrival at 17:34. The whole ascent is in daylight.",
  },
];

export const supply: Frame[] = [
  { image: route, label: "Route", alt: "The Ring Road across northern Iceland.", text: "Start with the route through northern Iceland." },
  { image: search, label: "Water", alt: "Suggested water points within 500 metres of the route.", text: "Look for water within 500 m of the track." },
  { image: filter, label: "Filter", alt: "The search panel with a 300 metre radius selected.", text: "Narrow the search to 300 m to keep the closer options." },
  { image: water, label: "Add", alt: "Two water waypoints on the Ring Road.", text: "Keep two places as waypoints and turn off the suggestions." },
];

export const analysis = [
  {
    id: "map", title: "Choose your map",
    frames: [
      { image: appleMaps, label: "Apple Maps", alt: "The Mountain Quest route and kilometre markers around Amarante on Apple Maps." },
      { image: satellite, label: "Satellite", alt: "Satellite imagery shows the route through the forests east of Amarante." },
      { image: openStreetMap, label: "OpenStreetMap", alt: "OpenStreetMap shows the roads and villages along the Mountain Quest route." },
      { image: cyclOSM, label: "CyclOSM", alt: "CyclOSM shows the hills and cycle routes around Amarante." },
    ] satisfies Frame[],
    text: "Choose standard, satellite or hybrid view in Apple Maps, or switch to OpenStreetMap or CyclOSM. Add kilometre or mile markers to judge distances.",
  },
  {
    id: "profile", title: "Read the elevation profile", image: profile,
    alt: "The MSR elevation profile with estimated speed in red above the hills in blue.",
    text: "Follow a point from the profile to the map. Switch the axis from distance to elapsed time or clock time, and turn on the speed line to see where you’ll slow down.",
  },
  {
    id: "climbs", title: "Pick out the climbs", image: climbs,
    alt: "Climbs 5 to 8 share the same numbers on the Mountain Quest map, elevation profile and Grades list. Climb 8 gains 631 m over 6.7 km.",
    text: "Set how much height and gradient count as a climb or descent. See its length, the steepest 200 m and, for cycling, its category. Repeated climbs share a label on the map.",
  },
  {
    id: "surface", title: "Check the ground underfoot", image: surface,
    alt: "The Mountain Quest route coloured by surface. Asphalt and gravel each account for 41% of the route.",
    text: "See how much of a section is asphalt, gravel, dirt or cobbles. GPeeks estimates the surface from OpenStreetMap data on your Mac and factors it into the time estimate.",
  },
  {
    id: "gradient", title: "Find the steepest stretches",
    frames: [
      { image: gradient, label: "Gradient", alt: "Bands of colour on the Alpine route and profile show how the gradient changes within each climb." },
      { image: average, label: "Average", alt: "Each climb has a single colour for its average gradient. The two longest climbs appear in yellow." },
    ] satisfies Frame[],
    text: "Colour the track by the gradient at each point to find a steep ramp. Switch to the average to compare whole climbs at a glance.",
  },
  {
    id: "section", title: "Measure any section", image: section,
    alt: "A 44 km section selected from kilometre 78 to 122 with its own profile and figures.",
    text: "Drag across the profile to zoom both views. The figures now cover just that section, including distance, climbing, time in motion and the time you’ll get there.",
  },
];

export const sports: Frame[] = [
  {
    image: cycling, label: "Cycling", alt: "The MSR route with the cycling settings and estimated speed line.",
    text: "At 150 W and 90 kg including bike and luggage, this road bike plan gives 11 h 17 min of riding.",
  },
  {
    image: hiking, label: "Hiking", alt: "The Zugspitze hike with a walking speed of 4 km/h and a climbing limit of 300 metres per hour.",
    text: "At 4 km/h on the flat and up to 300 m of ascent per hour, the hike takes 10 h 21 min in motion.",
  },
  {
    image: running, label: "Running", alt: "The same ascent with a 6 minute pace per kilometre and up to 600 metres of ascent per hour.",
    text: "At 6 min/km on the flat and up to 600 m of ascent per hour, the same route takes 4 h 50 min in motion.",
  },
];
