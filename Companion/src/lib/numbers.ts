// Format display values only. Keep the GPX, geometry and map URLs numeric.
const format = (min: number, max = min) =>
  new Intl.NumberFormat(navigator.language, {
    useGrouping: 'always',
    numberingSystem: 'latn',
    minimumFractionDigits: min,
    maximumFractionDigits: max
  }).format;

export const integer = format(0);
export const speedText = format(0, 1);
const tenth = format(1);
export const km = (metres: number) => tenth(metres / 1000);
export const distanceText = (metres: number) => (metres < 1000 ? integer(metres) + ' m' : km(metres) + ' km');
