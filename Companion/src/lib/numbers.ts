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
/** A speed in km/h with at most one decimal, without the unit. */
export const speedText = format(0, 1);
const tenth = format(1);
/** Metres as kilometres with one decimal, without the unit. */
export const km = (metres: number) => tenth(metres / 1000);
/** Dashboard kilometres, rounded to whole kilometres on longer rides. */
export const dashboardKm = (metres: number) =>
  metres >= 100_000 ? integer(metres / 1000) : km(metres);
/** A distance with its unit: metres below 1 km, kilometres with one decimal from there. */
export const distanceText = (metres: number) =>
  metres < 1000 ? integer(metres) + ' m' : km(metres) + ' km';
