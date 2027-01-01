// Guesses the kind of a waypoint from what other programs wrote, for its
// symbol on the map and in the timeline. Match WaypointMapping.swift in order:
// the first kind with a matching word wins. A device's symbol and type win over
// the name.
const symbols: [string, string[]][] = [
  ['toilet', ['restroom', 'toilet', 'wc']],
  ['water', ['water', 'wasser', 'drinking']],
  [
    'checkpoint',
    [
      'control',
      'checkpoint',
      'kontroll',
      'aid station',
      'first aid',
      'assistance'
    ]
  ],
  ['danger', ['danger', 'caution', 'alert', 'warning', 'hazard', 'gefahr']],
  ['camping', ['camp', 'zelt']],
  ['shelter', ['shelter', 'unterstand', 'schutzhütte']],
  [
    'turnaround',
    ['turnaround', 'turn around', 'u turn', 'uturn', 'wendepunkt']
  ],
  ['lodging', ['lodging', 'hotel', 'unterkunft']],
  ['parking', ['parking', 'parkplatz']],
  ['ferry', ['ferry', 'fähre']],
  [
    'transport',
    [
      'transport',
      'transit',
      'train',
      'railway',
      'bahnhof',
      'bus stop',
      'bus station',
      'haltestelle',
      'tram',
      'cable car',
      'gondola',
      'seilbahn',
      'shuttle'
    ]
  ],
  ['summit', ['summit', 'peak', 'gipfel']],
  ['fuel', ['gas station', 'petrol', 'fuel', 'tankstelle']],
  ['shop', ['store', 'shop', 'supermarket', 'laden']],
  [
    'food',
    [
      'food',
      'restaurant',
      'verpflegung',
      'feed',
      'cafe',
      'coffee',
      'bar',
      'pub',
      'winery',
      'rest stop'
    ]
  ]
];
/** All waypoint types supported by the GPX reader, in picker order. */
export const waypointKinds = [...symbols.map(([kind]) => kind).sort(), 'other'];
const warnings = [
  'caution',
  'danger',
  'warning',
  'hazard',
  'crossing',
  'achtung',
  'vorsicht',
  'gefahr',
  'kreuzung',
  'bahnübergang'
];
const stages = new Set([
  'checkpoint',
  'food',
  'lodging',
  'camping',
  'ferry',
  'transport'
]);

/**
 * The kind of a waypoint: the kind GPeeks saved, else the first kind whose
 * words appear in the file's `sym` or `type`, else "danger" when the name
 * warns of something, else "other".
 */
export function waypointKind(
  saved: string | null,
  hints: string[],
  name: string
) {
  if (saved && (saved === 'other' || symbols.some(([kind]) => kind === saved)))
    return saved;
  const text = hints.join(' ').toLowerCase().replace(/[_-]/g, ' ');
  for (const [kind, words] of symbols) {
    if (words.some((word) => text.includes(word))) return kind;
  }
  return warnings.some((word) => name.toLowerCase().includes(word))
    ? 'danger'
    : 'other';
}

/**
 * Whether a waypoint ends a stage: the file's own choice, else true for the
 * kinds in `stages` (checkpoints, food, lodging, camping, ferries and
 * transport).
 */
export function endsStage(kind: string, stageEnd: boolean | null) {
  return stageEnd ?? stages.has(kind);
}
