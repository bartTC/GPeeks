import { expect, test } from 'vitest';
import {
  surfaceBands,
  surfaceAhead,
  type Surface
} from '../../src/lib/surface.ts';

test('the legend adds separate stretches and includes exactly one percent of the full profile', () => {
  const ground: Surface[] = Array(200).fill('asphalt');
  ground[50] = ground[150] = 'gravel';
  ground[199] = 'unknown';
  const bands = surfaceBands(ground, 20000);
  const ahead = (at: number) => surfaceAhead(bands, at, 20000);
  expect(ahead(5000)).toEqual([
    { kind: 'asphalt', metres: 14700, showInLegend: true },
    { kind: 'gravel', metres: 200, showInLegend: true },
    { kind: 'unknown', metres: 100, showInLegend: false }
  ]);
  expect(ahead(5001)[1]).toEqual({
    kind: 'gravel',
    metres: 199,
    showInLegend: false
  });
  expect(ahead(19900)).toEqual([
    { kind: 'unknown', metres: 100, showInLegend: false }
  ]);
  expect(ahead(20000)).toEqual([]);
});
