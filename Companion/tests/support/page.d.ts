// Globals the app tests read or set inside the page, beside the DOM.
export {};

declare global {
  /** The app's modules, exposed by the test releases (releases.ts). */
  var rideTest: any;
  /** Sends a position from the geolocation stand-ins the tests install. */
  var sendFix: (...args: any[]) => void;
  interface Window {
    rideTest: any;
    sendFix: (...args: any[]) => void;
    testURL?: string;
    promptCopy?: string;
  }
}
