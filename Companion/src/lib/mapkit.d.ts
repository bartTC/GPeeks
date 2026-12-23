// Surface used by the optional MapKit JS script loaded from Apple's CDN.

/** A selectable waypoint pin or the moving rider dot. */
interface Annotation extends EventTarget {
  selected: boolean;
  coordinate: object;
}
/** A track segment whose stroke changes when the map goes full screen. */
interface Overlay {
  style: { strokeColor: string };
}
/** The constructors and events used by the online map renderer. */
interface MapKit extends EventTarget {
  Coordinate: new (latitude: number, longitude: number) => object;
  Style: new (style: {
    strokeColor: string;
    lineWidth: number;
    lineCap: string;
    lineJoin: string;
  }) => object;
  PolylineOverlay: new (line: object[], options: { style: object }) => Overlay;
  Annotation: new (
    coordinate: object,
    makeElement: () => HTMLElement,
    options: {
      title: string;
      anchorOffset: DOMPoint;
      enabled?: boolean;
      calloutEnabled: boolean;
      displayPriority?: number;
    }
  ) => Annotation;
  Padding: new (
    top: number,
    right: number,
    bottom: number,
    left: number
  ) => object;
  Map: new (
    element: HTMLElement,
    options: {
      showsUserLocation: boolean;
      showsUserLocationControl: boolean;
      showsMapTypeControl: boolean;
      showsZoomControl: boolean;
      showsCompass: 'hidden' | 'visible' | 'adaptive';
      showsScale: 'hidden' | 'visible' | 'adaptive';
      colorScheme?: string;
    }
  ) => {
    colorScheme: string;
    mapType: string;
    center: object;
    cameraDistance: number;
    padding: object;
    addAnnotations(items: Annotation[]): void;
    removeAnnotations(items: Annotation[]): void;
    addOverlays(lines: Overlay[]): void;
    showItems(
      items: (Annotation | Overlay)[],
      options: { animate: boolean; padding: object }
    ): void;
    destroy(): void;
  };
}
/** The script installs mapkit and calls the loader's readiness callback. */
interface Window {
  mapkit: MapKit;
  gpeeksMapReady: () => void;
}
/** The Apple Maps token for the selected build, or an empty string. */
declare const __MAPKIT_TOKEN__: string;
