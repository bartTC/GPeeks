import type { ImageMetadata } from "astro";
import overview from "../../Screenshots/en/overview.png";
import stages from "../../Screenshots/en/stages.png";
import supply from "../../Screenshots/en/supply.png";
import type { Frame } from "./components/PictureSteps.astro";

interface Picture {
  image: ImageMetadata;
  alt: string;
}

export interface Feature {
  id: string;
  title: string;
  text: string;
  picture: Picture;
  // What the picture of this feature is to show once it is taken. As long as it is here, the
  // picture above it is a stand-in, and the page says so below the picture.
  shows?: string;
  // Several pictures, shown step by step, in place of the one.
  frames?: Frame[];
}

// The pictures there are so far, with what is to be seen in each.
export const pictures = {
  overview: {
    image: overview,
    alt: "The window of GPeeks with a route of 306 km on the map, its rest stops with their cut-off times in a list beside it, and the elevation profile below.",
  },
  stages: {
    image: stages,
    alt: "The window of GPeeks with the route on the map and below it the table of its stages, with sunrise and sunset marked between the rows.",
  },
  supply: {
    image: supply,
    alt: "The ring road of Iceland on the map with the petrol stations along it, and the panel that chooses which places of supply are suggested.",
  },
};

// What GPeeks does, one feature for each, in the order of the page of the features. A feature
// is to have a picture of its own; until those are taken, the three there are stand in, and
// `picture` names the nearest one. `id` is its name in a link.
const all: Feature[] = [
  {
    id: "map",
    title: "The route on the map",
    shows:
      "The whole route on the map, coloured by gradient, with the kilometre markers and no panel open.",
    text: "The track on Apple's maps, OpenStreetMap or CyclOSM, with its kilometre markers. It can be coloured by gradient or by surface, so that the hard parts show at a glance.",
    picture: pictures.overview,
  },
  {
    id: "profile",
    title: "The profile and its climbs",
    shows:
      "The profile below the map with the climbs numbered, and the list of climbs beside it with one selected.",
    text: "The elevation profile of the whole route, and in it the climbs and descents GPeeks finds, numbered and categorised. You know what is coming and how long it lasts.",
    picture: pictures.overview,
  },
  {
    id: "waypoints",
    title: "Waypoints",
    shows:
      "A waypoint selected on the map with its callout open (name, kind, time of arrival), and the same one marked in the list.",
    text: "Checkpoints, food, water, lodging and whatever else the road book names, set on the map where they are. They are saved in the GPX file itself, so a Hammerhead Karoo shows them too.",
    picture: pictures.overview,
  },
  {
    id: "cut-offs",
    title: "Cut-offs and the time in hand",
    shows:
      "The list of waypoints with the cut-off of each checkpoint and the time in hand: one in green, one in yellow, one that is missed.",
    text: "A checkpoint can have a cut-off time. GPeeks sets it against the time you will get there and shows the buffer at each one: hours ahead, or cutting it close.",
    picture: pictures.overview,
  },
  {
    id: "stops",
    title: "Planned stops",
    shows:
      "Two steps of the same view: a rest stop without a stop, and with a stop of an hour, where every time after it has moved.",
    text: "Say where you will stop and for how long: an hour at a rest stop, a night in a bed. Every time after it moves along, down to the finish.",
    picture: pictures.stages,
  },
  {
    id: "time-estimate",
    title: "A time estimate",
    shows:
      "The panel Speed open, with power, weight and bike, and the riding time and arrival it gives in the row above the profile.",
    text: "From your power, your weight and your bike GPeeks works out how long each part of the route takes. With the start time, that gives the time of day at every place along it.",
    picture: pictures.overview,
  },
  {
    id: "day-and-night",
    title: "Day and night",
    shows:
      "The profile with the night as a dark stretch, and the map with the part ridden in the dark drawn darker.",
    text: "With a start time the route has its sunrises and sunsets. GPeeks marks the parts you will ride at dusk and in the dark, and counts the hours of riding at night.",
    picture: pictures.stages,
  },
  {
    id: "stages",
    title: "Stages",
    shows:
      "The table of the stages in place of the profile, with sunrise and sunset between the rows.",
    text: "The route cut at the waypoints where you stop, as a table: length, ascent, riding time, arrival and departure of each stage. The plan of the whole ride at one look.",
    picture: pictures.stages,
    // First the profile below the map, then the table in its place.
    frames: [
      {
        ...pictures.overview,
        text: "Below the map is the elevation profile, with the waypoints and the time in hand at each.",
      },
      {
        ...pictures.stages,
        text: "A click on Stages puts the table in its place: a row for each stage, with sunrise and sunset between them.",
      },
    ],
  },
  {
    id: "surface",
    title: "The surface",
    shows:
      "The track coloured by surface, a stretch of gravel in view, and the legend with the share of each surface.",
    text: "Asphalt, gravel, cobbles or a path through the woods: GPeeks reads the surface of the route from OpenStreetMap and colours the track by it. The data is downloaded and read on your Mac.",
    picture: pictures.overview,
  },
  {
    id: "supply",
    title: "Water, food and a bed",
    shows:
      "The suggestions along the route on the map, one open with its opening hours at the time of arrival, and the longest stretch without water.",
    text: "Places of supply along the route, from OpenStreetMap: water, shops, petrol stations, food and lodging. Their opening hours are checked against the time you get there, and the longest stretch without one is named.",
    picture: pictures.supply,
  },
  {
    id: "cue-sheet",
    title: "A cue sheet",
    shows:
      "The cue sheet as a text beside the window, with the stages and waypoints of the route in it.",
    text: "The whole plan as a text, to take along on the phone. It needs no app to read.",
    picture: pictures.stages,
  },
];

export const features = all;

// The ones the home page shows in full, in this order; it names the others and links to them.
const first = ["cut-offs", "stops", "day-and-night"];
export const mainFeatures = first.map((id) =>
  all.find((feature) => feature.id === id)!,
);
export const otherFeatures = all.filter(
  (feature) => !first.includes(feature.id),
);
