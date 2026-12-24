// Formats numbers for display, in the phone's language. Format display values
// only. Keep the GPX, geometry and map URLs numeric.

/** A formatter with grouping and always Latin digits, whatever the language's own digits. */
const format = (min: number, max = min) =>
  new Intl.NumberFormat(navigator.language, {
    useGrouping: 'always',
    numberingSystem: 'latn',
    minimumFractionDigits: min,
    maximumFractionDigits: max
  }).format;

/** A whole number, such as "1,234". */
export const integer = format(0);

const decimal = format(0, 1);
const tenth = format(1);
/** The separator between the whole and fractional speed wheels in this locale. */
export const decimalSeparator = decimal(1.5).slice(1, -1);

/** Minutes and two-digit seconds per kilometre or mile. */
export function formatPace(value: number) {
  if (!Number.isFinite(value)) return '–';
  const seconds = Math.round(value);
  return Math.floor(seconds / 60) + ':' + String(seconds % 60).padStart(2, '0');
}

/** Inputs are always metres and km/h. Only the speed wheels accept display units. */
function displayUnits(imperial: boolean) {
  const distanceUnit = imperial ? 'mi' : 'km';
  const shortUnit = imperial ? 'ft' : 'm';
  const speedUnit = imperial ? 'mph' : 'km/h';
  const metresPerUnit = imperial ? 1609.344 : 1000;
  const speedFactor = metresPerUnit / 1000;
  const distance = (m: number) => tenth(m / metresPerUnit);
  const height = (m: number) => integer(imperial ? m / 0.3048 : m);
  const short = (m: number) => height(m) + ' ' + shortUnit;
  const dashboard = (m: number) =>
    m >= 100 * metresPerUnit ? integer(m / metresPerUnit) : distance(m);
  const speedTenths = (kmh: number) => Math.round((kmh * 10) / speedFactor);

  const paceSeconds = (kmh: number) => Math.round((3600 * speedFactor) / kmh);
  const pace = (kmh: number) => formatPace(paceSeconds(kmh));
  const paceUnit = 'min/' + distanceUnit;
  return {
    paceSeconds,
    pace,
    paceUnit,
    // Preserve the model or saved speed if the displayed second is unchanged.
    paceKmh: (seconds: number, current: number | null) => {
      if (current != null && seconds === paceSeconds(current)) return current;
      const speed = (3600 * speedFactor) / seconds;
      return speed >= 0.1 && speed <= 99.9 ? speed : 0;
    },
    imperial,
    distanceUnit,
    shortUnit,
    speedUnit,
    distance,
    height,
    short,
    dashboard,
    distanceText: (m: number) =>
      m < metresPerUnit ? short(m) : distance(m) + ' ' + distanceUnit,
    fromStart: (m: number) => {
      if (!m) return '0 ' + distanceUnit;
      return m < metresPerUnit ? short(m) : dashboard(m) + ' ' + distanceUnit;
    },
    leg: (m: number, active: boolean) => {
      if (active) return distance(m) + ' ' + distanceUnit;
      return m > 10 * metresPerUnit ? integer(m / metresPerUnit) : distance(m);
    },
    speedTenths,
    speedText: (kmh: number, sport?: string) =>
      sport === 'running'
        ? pace(kmh) + ' ' + paceUnit
        : decimal(speedTenths(kmh) / 10) + ' ' + speedUnit,
    // Preserve the saved tenth of a km/h when the rounded mph value is unchanged.
    speedKmh: (tenths: number, current: number | null) =>
      current != null && tenths === speedTenths(current)
        ? current
        : Math.round(tenths * speedFactor) / 10
  };
}

/** Display distances in kilometres and metres, speeds in km/h. */
export const metric = displayUnits(false);
/** Display distances in miles and feet, speeds in mph. */
export const imperial = displayUnits(true);
/** Unit labels, formatters and speed conversions shared by both display systems. */
export type DisplayUnits = typeof metric;
