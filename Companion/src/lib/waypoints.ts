// Match WaypointMapping.swift in order. A device's symbol and type win over the name.
const symbols: [string, string[]][] = [
  ['toilet', ['restroom', 'toilet', 'wc']],
  ['water', ['water', 'wasser', 'drinking']],
  ['checkpoint', ['control', 'checkpoint', 'kontroll', 'aid station', 'first aid', 'assistance']],
  ['danger', ['danger', 'caution', 'alert', 'warning', 'hazard', 'gefahr']],
  ['camping', ['camp', 'zelt']],
  ['lodging', ['lodging', 'hotel', 'shelter', 'unterkunft']],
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
  ['food', ['food', 'restaurant', 'verpflegung', 'feed', 'cafe', 'coffee', 'bar', 'pub', 'winery', 'rest stop']]
];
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
const stages = new Set(['checkpoint', 'food', 'lodging', 'camping', 'ferry', 'transport']);

export function waypointKind(saved: string | null, hints: string[], name: string) {
  if (saved && (saved === 'other' || symbols.some(([kind]) => kind === saved))) return saved;
  const text = hints.join(' ').toLowerCase().replace(/[_-]/g, ' ');
  for (const [kind, words] of symbols) {
    if (words.some((word) => text.includes(word))) return kind;
  }
  return warnings.some((word) => name.toLowerCase().includes(word)) ? 'danger' : 'other';
}

export function endsStage(kind: string, stageEnd: boolean | null) {
  return stageEnd ?? stages.has(kind);
}
