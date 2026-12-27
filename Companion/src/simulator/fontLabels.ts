// Match the simulator's stable classes so the same rules apply when a
// waypoint changes role or a sheet opens after the slider was moved.
const styles = getComputedStyle(document.documentElement);

function label(
  name: string,
  selector: string,
  scale: 'xs' | 'sm' | 'base' | 'lg' | 'xl' | '2xl' | '3xl',
  examples = '',
  property = 'font-size'
) {
  // The design guide quotes pixels at a 16 px root. Keep the preview in rem
  // so a different browser text size still scales the whole ride.
  const initial = parseFloat(styles.getPropertyValue('--text-' + scale)) * 16;
  return { name, selector, property, examples, initial, value: initial };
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
      label(
        'Up next label',
        '#timeline-track .waypoint .eyebrow',
        'xs',
        'You are here Arrived'
      ),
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
      label(
        'Time labels',
        '#timeline-track .times dt',
        'xs',
        'Arrival Cut-off Margin Plan From start'
      ),
      label('Arrival times', '#timeline-track dd.timing', 'lg'),
      label('Cut-off times', '#timeline-track dd.deadline', 'base'),
      label('Margins', '#timeline-track dd.margin', 'sm'),
      label('Day offsets', '#timeline-track .times sup', 'xs'),
      label('Start time', '#timeline-track .start small.timing', 'xs'),
      label('Past cut-offs', '#timeline-track .waypoint small.deadline', 'xs')
    ]
  },
  {
    title: 'Menus and pop-ups',
    labels: [
      label(
        'More menu',
        '#ride-timeline .menu button',
        'base',
        '… three dots Alarm Map Back to dashboard'
      ),
      label(
        'Position menu titles',
        '.menu[aria-label="Position options"] button span',
        'base',
        'Ride overview'
      ),
      label(
        'Position menu subtitles',
        '.menu[aria-label="Position options"] small',
        'xs',
        'Waypoint details ETA and stops Arrival and settings'
      ),
      label(
        'Open in Maps links',
        '#map-options .map-link',
        'base',
        'Apple Maps Google Maps'
      )
    ]
  },
  {
    title: 'Waypoint details',
    labels: [
      label('Waypoint type', '#map-detail #point-kind', 'xs', 'Checkpoint'),
      label('Waypoint note', '#map-detail #point-note', 'xl'),
      label(
        'Clock labels',
        '#point-data .interval dt',
        'xs',
        'Arrival Margin Cut-off'
      ),
      label(
        'Clock values',
        '#point-data .interval > div:not(.gap) dd',
        'xl',
        'Arrival Cut-off'
      ),
      label('Clock days', '#point-data .interval .day', 'xs', 'Today Tomorrow'),
      label('Margin value', '#point-data .gap b', 'sm', 'Late Time to finish'),
      label(
        'Field labels',
        '#point-data .fields dt',
        'base',
        'Distance Ascent'
      ),
      label(
        'Field values',
        '#point-data .fields dd',
        'base',
        'Distance Ascent'
      ),
      label('Single clock', '#point-data .fields b', 'lg'),
      label('Single clock day', '#point-data .fields .day', 'sm'),
      label(
        'Planned break label',
        '#map-detail .break-field > span:first-child',
        'base'
      ),
      label(
        'Add break button',
        '#map-detail .break-action',
        'base',
        'duration'
      ),
      label('Planned departure', '#map-detail .leave', 'base'),
      label('Alarm status', '#map-detail .alarm-request', 'base'),
      label('Break removed', '#map-detail .undo', 'base', 'Undo')
    ]
  },
  {
    title: 'Ride progress',
    labels: [
      label(
        'Ride status',
        '#here .eyebrow',
        'xs',
        'Off track Route plan Waypoint Finish'
      ),
      label('Next stop or offset', '#ride-timeline #here .visit', 'sm'),
      label('Distance left', '#here .remaining', '3xl', 'Reached Finished'),
      label('Ride time', '#pace .duration', 'sm'),
      label(
        'Speed or pace',
        '#pace .inline-action',
        'sm',
        'Set average for an estimate'
      ),
      label('Elevation gain', '#pace .gain', 'sm'),
      label('Leg distances', '#leg-labels .leg', 'xs'),
      label('Daylight times', '#daylight .solar', 'xs'),
      label('Warnings', '#ride-timeline #here .warning', 'base'),
      label('Direct distance suffix', '#here .remaining span', 'lg'),
      label('Average speed label', '#pace .pace-label', 'sm', 'Average pace'),
      label(
        'Reset ride capsule',
        '#here .estimate:not(#pace) .inline-action',
        'sm'
      ),
      label('Find me', '#ride-timeline #find-me', 'base', 'Back to start'),
      label('Alarm requested', '#ride-timeline #alarm-request', 'base'),
      label('Invalid cut-off', '#ride-timeline #timeline-track .invalid', 'xs')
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
      label(
        'Departure time',
        '#timeline-track .break-plan .departure',
        'base',
        'Leave'
      )
    ]
  },
  {
    title: 'Dashboard',
    labels: [
      label('GPeeks heading', 'main.phone .home-header > div', 'xl'),
      label('Companion heading', 'main.phone .home-header span', 'lg'),
      label('GPX Loaded badge', '#dashboard #map-heading', 'xs'),
      label('Ride title', '#dashboard #ride-title', '3xl'),
      label('Activity', '#ride-activity', 'sm'),
      label('Ride date', '#dashboard #ride-date', 'sm'),
      // The dashboard tries this size first and steps down until all three numbers fit.
      label(
        'Dashboard numbers',
        '.ride-stats',
        '2xl',
        'Distance Ascent Waypoints',
        '--text-2xl'
      ),
      label('Units', '#dashboard .ride-stats small', 'sm'),
      label(
        'Stat labels',
        '#dashboard .ride-stats',
        'xs',
        'Distance Ascent Waypoints'
      ),
      label('Open timeline', '#dashboard #timeline', 'base'),
      label('Replace GPX', '#dashboard #replace', 'base'),
      label('Storage message', 'main #storage', 'sm'),
      label(
        'Simulator footer',
        'main #release.demo',
        'sm',
        'Open timeline to play'
      ),
      label('Privacy link', '#release a', 'sm')
    ]
  },
  {
    title: 'Sheets',
    labels: [
      label(
        'Sheet titles',
        'dialog header h2',
        'xl',
        'Waypoint details Settings Alarm Ride overview'
      ),
      label(
        'Picker digits',
        'dialog .speed-picker',
        '3xl',
        'Wheels Alarm Break Speed Pace'
      ),
      label(
        'Primary buttons',
        'dialog .sheet .primary',
        'base',
        'Apply from here Choose another file'
      ),
      label('Close symbols', 'dialog header button.round', 'base'),
      label('Ride notes filename', '#ride-notes strong', 'base'),
      label('Ride notes text', '#ride-timeline #ride-notes p', 'lg'),
      label('Reset explanation', '#ride-reset p', 'base'),
      label('Confirm reset', '#ride-reset .capsule', 'base'),
      label('GPX error message', '#error #message', 'base', 'Cannot open GPX'),
      label(
        'Portrait reminder',
        '#turn-phone',
        'base',
        'Turn your phone upright'
      )
    ]
  },
  {
    title: 'Waypoint list',
    labels: [
      label('Finish name', '#map-list .first .name', 'lg'),
      label('Finish distance', '#map-list .first .proposed', 'lg'),
      label('Stop names', '#map-list .stop:not(.first) .name', 'base'),
      label('Stop distances', '#map-list .stop:not(.first) .proposed', 'base'),
      label('List cut-offs', '#map-list .deadline', 'xs'),
      label('List day offsets', '#map-list sup', 'xs'),
      label('List breaks', '#map-list .break-total', 'sm', 'Planned break'),
      label('Off track heading', '#map-list h3', 'sm')
    ]
  },
  {
    title: 'Map',
    labels: [
      label('Start pin', '#map-stage .map-start', 'xs'),
      label('Pin cut-offs', '#map-stage .map-cutoff', 'xs'),
      label('Stage numbers', '#map-stage .map-stage-number', 'xs'),
      label('Zoom buttons', '#map-view #preview-tools button', 'xl')
    ]
  },
  {
    title: 'Ride overview',
    labels: [
      label('Ride subtitle', '#overview-title + p', 'sm'),
      label('Distance covered', '.detail-sheet .progress strong', 'sm'),
      label('Route percentage', '.detail-sheet .progress span', 'sm'),
      label(
        'Surface legend',
        '.detail-sheet .surface-legend span',
        'xs',
        'Asphalt Gravel Dirt'
      ),
      label(
        'Overview labels',
        'dialog:has(#overview-title) .sheet > dl dt',
        'sm',
        'ETA Distance left Ascent left'
      ),
      label(
        'Overview numbers',
        'dialog:has(#overview-title) .sheet > dl dd:not(.extended)',
        '2xl',
        'ETA Distance left Ascent left'
      ),
      label('Long ETA', 'dialog:has(#overview-title) dd.extended', 'lg'),
      label('Overview units', 'dialog:has(#overview-title) dd small', 'base'),
      label(
        'Time breakdown labels',
        'dialog:has(#overview-title) tbody th',
        'sm',
        'Moving time Stop allowance Upcoming planned breaks'
      ),
      label(
        'Time breakdown values',
        'dialog:has(#overview-title) tbody td',
        'sm'
      ),
      label(
        'Time remaining label',
        'dialog:has(#overview-title) tfoot th',
        'base'
      ),
      label(
        'Time remaining value',
        'dialog:has(#overview-title) tfoot td',
        'sm'
      ),
      label('No forecast hint', 'dialog:has(#overview-title) .sheet p', 'sm'),
      label(
        'Ride settings heading',
        'dialog:has(#overview-title) summary',
        'sm'
      ),
      label(
        'Ride setting names',
        'dialog:has(#overview-title) details dt',
        'sm'
      ),
      label(
        'Ride setting values',
        'dialog:has(#overview-title) details dd',
        'sm'
      )
    ]
  },
  {
    title: 'Speed and pace',
    labels: [
      label('Speed prompt', '#speed-reason', 'base'),
      label('Continue without times', 'dialog.speed-sheet .skip', 'sm'),
      label('Speed units', 'dialog.speed-sheet .speed-unit', 'base'),
      label('Forecast names', '#speed-forecast .name', 'base'),
      label('Forecast arrivals', '#speed-forecast .arrival b', 'lg'),
      label('Forecast cut-offs', '#speed-forecast .cutoff', 'sm'),
      label('Forecast margins', '#speed-forecast .margin', 'sm'),
      label(
        'Time difference',
        '#speed-forecast #speed-delta',
        'sm',
        'Earlier Later'
      ),
      label('Total planned breaks', '#speed-forecast .break-total', 'sm')
    ]
  },
  {
    title: 'Break editor',
    labels: [
      label('Stop and arrival', '#break-editor .context', 'xs'),
      label('Break units', '#break-editor .speed-picker > span', 'base'),
      label('Break presets', '#break-editor .presets button', 'sm'),
      label(
        'Departure label',
        '#break-editor .break-total',
        'sm',
        'Planned departure'
      ),
      label('New departure time', '#break-editor .break-total b', 'lg'),
      label('Elapsed and left', '#break-editor .spent', 'sm'),
      label('More stops', '#break-editor .break-more', 'sm'),
      label('Preview finish', '#cutoff-list .first .arrival', 'lg'),
      label(
        'Preview stop names',
        '#cutoff-list .stop:not(.first) .name',
        'base'
      ),
      label(
        'Current arrivals',
        '#cutoff-list .stop:not(.first) .current',
        'base'
      ),
      label(
        'Proposed arrivals',
        '#cutoff-list .stop:not(.first) .proposed',
        'base'
      ),
      label('Preview cut-offs', '#cutoff-list .deadline span', 'xs'),
      label('Preview margins', '#cutoff-list .deadline strong', 'sm'),
      label('Break day offsets', '#break-editor sup', 'xs'),
      label(
        'Save break button',
        '#break-editor .action button',
        'base',
        'Remove break'
      )
    ]
  },
  {
    title: 'Alarm',
    labels: [
      label('Countdown', '#alarm-sheet #alarm-interval', 'sm'),
      label('Tomorrow', 'dialog#alarm-sheet .tomorrow', 'xs'),
      label('Alarm warning', '#alarm-sheet .date-warning', 'base'),
      label('Alarm presets', '#alarm-options button', 'base'),
      label(
        'Set alarm button',
        '#alarm-sheet #set-alarm',
        'base',
        'Preview only'
      )
    ]
  },
  {
    title: 'Settings',
    labels: [
      label(
        'Default alarm duration',
        '#alarm-settings .limit-choice label',
        'base'
      ),
      label('Alarm duration choice', '#alarm-settings select', 'base'),
      label('Appearance and units', '#preferences .segments > span', 'base'),
      label(
        'Appearance choices',
        '#appearance label span',
        'sm',
        'Dark Light Auto'
      ),
      label('Unit choices', '#units label span', 'sm', 'Metric Imperial'),
      label('Apple Maps switch', '#map-settings label', 'base'),
      label('Apple Maps explanation', '#apple-help', 'base', 'Privacy Policy'),
      label(
        'Distance settings',
        '#distances .limit-choice > span',
        'base',
        'Track distance limit Waypoint radius GPS accuracy'
      ),
      label('Distance choices', '#distances select', 'base'),
      label('Distance explanations', '#distances p', 'base'),
      label('Reset distances', '#preferences #reset-distances', 'base'),
      label('Reset ride button', '#preferences #reset-ride', 'base')
    ]
  },
  {
    title: 'Location and GPS',
    labels: [
      label(
        'GPS banner title',
        '#gps-notice strong',
        'base',
        'No GPS Low GPS accuracy'
      ),
      label('GPS banner hint', '#gps-notice .notice-text span', 'xs'),
      label('GPS banner button', '#ride-timeline #gps-notice button', 'sm'),
      label('Location message', '#access-info', 'base'),
      label('Location instructions', '#location-help p', 'base')
    ]
  },
  {
    title: 'Simulator',
    labels: [
      label('Playback clock', '#sim-dock #sim-clock', 'base'),
      label('Simulator heading', '#sim-panel strong', 'base'),
      label('Simulator reset', '#sim-panel #sim-reset', 'base'),
      label('Simulated distance', '#sim-km', 'base'),
      label('Simulated speed', '#sim-panel #sim-speed', 'base'),
      label('App speed and sync', '#sim-panel .sim-link', 'sm'),
      label(
        'Simulator labels',
        '#sim-layer #sim-panel .sim-grid > :is(span, label), #sim-layer #sim-panel .sim-times label',
        'sm'
      ),
      label(
        'Simulator choices',
        '#sim-layer #sim-panel .sim-grid :is(button, select)',
        'base'
      ),
      label('Time inputs', '#sim-layer #sim-panel input[type="time"]', 'base'),
      label('Time error', '#sim-panel #sim-time-error', 'sm')
    ]
  }
];
