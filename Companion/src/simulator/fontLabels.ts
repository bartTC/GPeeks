// Match the simulator's stable classes so the same rules apply when a
// waypoint changes role or a sheet opens after the slider was moved.
const styles = getComputedStyle(document.documentElement);

function label(
  name: string,
  selector: string,
  scale: string,
  property = 'font-size'
) {
  // The design guide quotes pixels at a 16 px root. Keep the preview in rem
  // so a different browser text size still scales the whole ride.
  const initial = parseFloat(styles.getPropertyValue('--text-' + scale)) * 16;
  return { name, selector, property, initial, value: initial };
}

/** The order of the groups and sliders in the font preview. */
export const fontGroups = [
  {
    title: 'Waypoints',
    labels: [
      label('Active waypoint', '#timeline-track .target strong', 'xl'),
      label(
        'Past waypoints',
        '#timeline-track .waypoint:not(.target, .upcoming) strong',
        'base'
      ),
      label('Upcoming waypoints', '#timeline-track .upcoming strong', 'base'),
      label('Up next label', '#timeline-track .waypoint .eyebrow', 'xs'),
      label('Active note', '#timeline-track .target .note', 'xl'),
      label(
        'Past notes',
        '#timeline-track .waypoint:not(.target, .upcoming) .note',
        'base'
      ),
      label('Upcoming notes', '#timeline-track .upcoming .note', 'base')
    ]
  },
  {
    title: 'Times',
    labels: [
      label('Time labels', '#timeline-track .times dt', 'xs'),
      label('Arrival times', '#timeline-track dd.timing', 'lg'),
      label('Cut-off times', '#timeline-track dd.deadline', 'base'),
      label('Margins', '#timeline-track dd.margin', 'sm'),
      label('Day offsets', '#timeline-track .times sup', 'xs'),
      label('Start time', '#timeline-track .start small.timing', 'xs'),
      label('Past cut-offs', '#timeline-track .waypoint small.deadline', 'xs')
    ]
  },
  {
    title: 'Ride progress',
    labels: [
      label('Ride status', '#here .eyebrow', 'xs'),
      label('Next stop or offset', '#ride-timeline #here .visit', 'sm'),
      label('Distance left', '#here .remaining', '3xl'),
      label('Ride time', '#pace .duration', 'sm'),
      label('Speed or pace', '#pace .inline-action', 'sm'),
      label('Elevation gain', '#pace .gain', 'sm'),
      label('Leg distances', '#leg-labels .leg', 'xs'),
      label('Daylight times', '#daylight .solar', 'xs'),
      label('Warnings', '#ride-timeline #here .warning', 'base')
    ]
  },
  {
    title: 'Planned breaks',
    labels: [
      label('Break label', '#timeline-track .break-plan .planned', 'xs'),
      label(
        'Active break',
        '#timeline-track .target .break-plan .duration',
        'base'
      ),
      label(
        'Other breaks',
        '#timeline-track .waypoint:not(.target) .break-plan .duration',
        'sm'
      ),
      label('Departure time', '#timeline-track .break-plan .departure', 'base')
    ]
  },
  {
    title: 'Dashboard',
    labels: [
      label('Ride title', '#dashboard #ride-title', '3xl'),
      label('Activity', '#ride-activity', 'sm'),
      // The dashboard tries this size first and steps down until all three numbers fit.
      label('Dashboard numbers', '.ride-stats', '2xl', '--text-2xl'),
      label('Units', '#dashboard .ride-stats small', 'sm'),
      label('Stat labels', '#dashboard .ride-stats', 'xs')
    ]
  },
  {
    title: 'Sheets',
    labels: [
      label('Sheet titles', 'dialog header h2', 'xl'),
      label('Waypoint type', '#map-detail #point-kind', 'xs'),
      label('Waypoint note', '#map-detail #point-note', 'xl'),
      label('Clock labels', '#point-data .interval dt', 'xs'),
      label('Clock values', '#point-data .interval dd', 'xl'),
      label('Picker digits', 'dialog .speed-picker', '3xl'),
      label('Primary buttons', 'dialog .sheet .primary', 'base')
    ]
  }
];
