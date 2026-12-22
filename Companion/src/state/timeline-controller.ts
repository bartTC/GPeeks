/**
 * Drives the open timeline: the texts of the rows, the rider between two
 * waypoints, the daylight, and the scroll position.
 *
 * The timeline runs upwards, from the start at the bottom to the finish at
 * the top. Svelte renders the rows from `timeline`. This controller fills
 * that state on every fix and clock tick, then measures the rendered rows to
 * place the rider on the leg by the share of it ridden, and keeps the active
 * leg in view unless the rider has scrolled away.
 */
import type { Ride, PointID, Target } from '../lib/types.ts';
import type { RideSession, Forecast, Timing } from '../lib/forecast.ts';
import type { PositionState } from '../lib/position.ts';
import type SpeedPicker from '../components/SpeedPicker.svelte';
import type AlarmPicker from '../components/AlarmPicker.svelte';
import { clock } from '#ride-runtime';
import { distanceText, integer, km, speedText } from '../lib/numbers.ts';
import { currentPosition, positionEvents } from './location.svelte.ts';
import { offsetMinutes, duration } from '../lib/time.ts';
import { showDetails } from './map.svelte.ts';
import { flushSync } from 'svelte';
import { timeline as trip } from './timeline.svelte.ts';
import { settings } from './settings.svelte.ts';
import { sectionStats } from '../lib/track.ts';
import { along, daylight, type Sample } from '../lib/daylight.ts';

const margin = (s: number) =>
  duration(Math.abs(s)) + (s < 0 ? ' late' : ' margin');
const now = clock.now;

/**
 * The rows of the timeline: the start, each visible waypoint on the track,
 * and the finish.
 *
 * Off-route waypoints have no place on a distance axis. They remain in the
 * map list. Preserve distinct GPX waypoints at the same track position. A
 * waypoint at the very end of the track becomes the finish row, with its
 * name and details but the route's cut-off first; `timingId` then names its
 * forecast row.
 */
function makeRows(ride: Ride) {
  const points = ride.waypoints.filter(
    (p): p is Target => !p.hidden && p.distance !== null
  );
  const start: Target = {
    ...ride.points[0],
    hidden: false,
    offset: 0,
    id: 'start',
    name: 'Start',
    kind: 'start'
  };
  const last = points.at(-1);
  const destination =
    last?.distance === ride.totalDistance ? points.pop() : null;
  const finish: Target = {
    ...ride.points.at(-1)!,
    hidden: false,
    offset: 0,
    name: 'Finish',
    kind: 'finish',
    ...destination,
    cutoff: ride.settings?.cutoff ?? destination?.cutoff,
    id: 'finish'
  };
  return [start, ...points, finish].map((point, index, list) => {
    const metres = index ? point.distance - list[index - 1].distance : 0;
    return {
      point,
      metres,
      id: point.id,
      timingId: point === finish ? destination?.id : null
    };
  });
}

/** The rendered elements of a row, found again after each change of layout, and the timing it shows. */
class LayoutRow {
  row!: HTMLElement;
  pin!: HTMLElement;
  pause: Element | null = null;
  leg?: HTMLElement;
  timing?: Timing;
}
type MeasuredRow = LayoutRow & ReturnType<typeof makeRows>[number];

/**
 * The forecast the timeline shows, at the rider's speed when one is set.
 * Until the first fix we show the plan, never a made-up rider location.
 */
function projection(session: RideSession, speed?: number) {
  if (currentPosition!.state.distance != null)
    return currentPosition!.forecast(now(), speed);
  const manual = speed ?? session.speedChanges.at(-1)?.speed;
  return manual ? session.planAtSpeed(manual) : session.plan;
}

/**
 * How long before the forecast arrival at the next waypoint the rider and its
 * pin begin to turn gold, in seconds. Not a setting: a value to try others
 * with. Documentation/companion.md and DESIGN.md give it in words.
 */
export const glowLeadSeconds = 5 * 60;

/** The forecast rows by waypoint id, the finish included. */
function times(result: Forecast | null): Map<PointID, Timing> {
  if (!result) return new Map();
  const map = new Map(result.waypoints.map((row) => [row.id, row]));
  map.set('finish', result.finish);
  return map;
}

/**
 * Opens the timeline dialog for a ride and keeps it up to date until it is
 * closed.
 *
 * It renders again on a position change, a clock tick while riding, a
 * resize and on return to the page, at most once per animation frame. Times
 * are shown in the offset of the planned start, or in the phone's zone for
 * an undated file, with "+1" for the next day. Returns what the timeline's
 * controls do, and `close`, which stops all of it.
 */
export function openTimeline(
  view: HTMLDialogElement,
  session: RideSession,
  speedPicker: SpeedPicker,
  openAlarm: AlarmPicker['open']
) {
  const find = (selector: string) => view.querySelector<HTMLElement>(selector)!;
  const track = find('#timeline-track');
  const active = find('#leg-focus');
  const here = find('#here');
  const rider = find('#rider');
  const { ride } = session;
  const rows = makeRows(ride).map((item) =>
    Object.assign(new LayoutRow(), item)
  );
  const start = ride.settings?.start;
  const shift = offsetMinutes(start);
  const minutes = (t: number) =>
    Math.round(t / 60) +
    (start ? shift : -new Date(t * 1000).getTimezoneOffset());
  let day: number;
  const time = (seconds: number) => {
    const m = minutes(seconds);
    const days = Math.floor(m / 1440) - day;
    const stamp = new Date(m * 60000).toISOString().slice(11, 16);
    return (
      stamp +
      (days && Math.abs(days) < 100 ? (days > 0 ? ' +' : ' ') + days : '')
    );
  };
  const alarm = (stop?: Target | null) =>
    openAlarm(session, stop ?? null, () => projection(session), time);
  const plan = times(session.plan);
  let distanceLeft = false,
    timeLeft = false;
  let home = 0,
    following = true;
  let previousKey: string | undefined, previousIndex: number | undefined;
  /** Where layout() places the rider, kept to glide there after a relayout. */
  let riderShift = '0px';
  /** The size of the track at the last render, and the glides under way. */
  let size = '';
  let glides: Animation[] = [];
  const clip = new IntersectionObserver(
    (entries) => {
      for (const entry of entries)
        (entry.target as HTMLElement).style.opacity =
          entry.intersectionRatio >= 0.98 ? '1' : '0';
    },
    { root: track, threshold: 0.98 }
  );
  let frame = 0;
  trip.rows = rows.map((item, index) => {
    const { point, metres, id } = item;
    return {
      index,
      metres,
      reached: false,
      label: '',
      arrival: '',
      deadline: '',
      buffer: '',
      urgency: '',
      departure: '',
      name: point.name,
      kind: point.kind,
      note: point.note ?? '',
      endpoint: id === 'start' || id === 'finish' ? id : '',
      stop: point.stop && id !== 'finish' ? duration(point.stop) : '',
      inspect: () => showDetails(session, point, item.timing),
      alarm: () => alarm(point)
    };
  });

  /**
   * Finds the rendered elements of each row. Svelte owns the rows. Refresh
   * layout references only when a waypoint moves between the upcoming,
   * active and passed groups.
   */
  function measureRows() {
    const nodes = [
      ...track.querySelectorAll<HTMLElement>('.waypoint')
    ].reverse();
    rows.forEach((item, i) => {
      item.row = nodes[i];
      item.pin = item.row.querySelector<HTMLElement>('.waypoint-pin')!;
      const before = item.row.previousElementSibling;
      item.pause = before?.classList.contains('break-row') ? before : null;
    });
    if (!previousKey) {
      for (const leg of track.querySelectorAll<HTMLElement>('.leg')) {
        rows[Number(leg.dataset.index)].leg = leg;
        clip.observe(leg);
      }
    }
  }

  /**
   * The arrival, cut-off, margin and departure texts of every row. A passed
   * row shows how far back it is and the plan; an upcoming one the forecast.
   */
  function updateRows(
    index: number,
    forecast: Forecast | null,
    state: PositionState,
    rough: string,
    stationary: boolean,
    atStart: boolean
  ) {
    const future = times(forecast);
    for (const [i, item] of rows.entries()) {
      const { point, id, timingId } = item;
      const row = trip.rows[i];
      const passed = i < index && !atStart;
      const target = i === index;
      const key = timingId && !ride.settings?.cutoff ? timingId : id;
      const predicted = future.get(key);
      const timing = (item.timing = predicted ?? plan.get(key));
      const label = target
        ? state.status === 'finished'
          ? 'Arrived'
          : stationary
            ? 'You are here'
            : 'Up next'
        : '';
      row.label = label;
      row.reached =
        (passed && state.distance != null) || (target && stationary);
      const approx = predicted ? rough : '';
      let arrival = '';
      if (i === 0) arrival = start ? time(Date.parse(start) / 1000) : '';
      else if (timing?.arrival != null) {
        const planned = passed || !predicted || state.distance == null;
        arrival =
          (planned ? 'Plan ' : 'Arrival ' + approx) + time(timing.arrival);
      } else if (timing) arrival = duration(timing.elapsed) + ' from start';
      if (target && stationary) arrival = '';
      if (passed && state.distance != null) {
        arrival =
          distanceText(state.distance - point.distance) +
          ' ago' +
          (arrival ? ' · ' + arrival : '');
      }
      row.arrival = arrival;
      row.deadline = point.cutoff
        ? 'Cut-off ' + time(Date.parse(point.cutoff) / 1000)
        : point.unreadableCutoff
          ? 'Invalid cut-off'
          : '';
      const buffer =
        target && stationary && point.cutoff
          ? Date.parse(point.cutoff) / 1000 - state.timestamp!
          : timing?.margin;
      row.buffer = !passed && buffer != null ? approx + margin(buffer) : '';
      row.urgency =
        buffer == null
          ? ''
          : buffer < 0
            ? 'late'
            : buffer < 1200
              ? 'tight'
              : 'ok';
      row.departure = passed
        ? 'Planned'
        : timing?.departure != null
          ? 'Leave ' + approx + time(timing.departure)
          : '';
    }
  }

  /**
   * The panel of the current leg: the distance and climbing left to the next
   * waypoint, or the break, the finish or being off track.
   */
  function updateHere(
    index: number,
    forecast: Forecast | null,
    state: PositionState,
    off: boolean,
    done: boolean,
    resting: boolean
  ) {
    const { point, metres, timing } = rows[index];
    const planned = state.distance == null;
    const remaining = state.remaining ?? metres;
    const speed = session.speedChanges.at(-1)?.speed ?? forecast?.speed;
    trip.speed = speed ? speedText(speed) + ' km/h' : '';
    trip.editable = !off && !state.at && !done;
    let message = '';
    if (resting && forecast?.critical && forecast.critical.margin < 1200) {
      const critical = rows.find(
        (item) =>
          item.id === forecast.critical!.id ||
          item.timingId === forecast.critical!.id
      );
      if (critical)
        message =
          critical.point.name + ' · ' + margin(forecast.critical.margin);
    }
    trip.warning = message;
    trip.label = off
      ? 'Off track'
      : done
        ? 'Finish'
        : resting
          ? 'Planned break'
          : state.at
            ? 'Waypoint'
            : planned
              ? 'Route plan'
              : 'To waypoint';
    trip.remaining = done
      ? 'Finished!'
      : resting
        ? duration(point.stop!)
        : !off && state.at
          ? 'Reached'
          : distanceText(remaining) + (off || planned ? '' : ' left');
    trip.gain = '';
    trip.visit = '';
    if (off) {
      trip.visit = integer(state.offset!) + ' m from track';
      trip.gain = 'Times are approximate';
    } else if (done) trip.visit = km(ride.totalDistance) + ' km';
    else if (state.at)
      trip.visit = 'Next · ' + (rows[index + 1]?.point.name ?? 'Finish');
    else {
      const seconds = timing?.elapsed;
      trip.estimate =
        seconds == null
          ? 'Set average speed for an estimate'
          : 'About ' + duration(Math.ceil(seconds / 60) * 60);
      const stats = sectionStats(
        ride.points,
        state.distance ?? 0,
        point.distance
      );
      if (stats.hasElevation) trip.gain = integer(stats.ascent) + ' m gain';
    }
    trip.hiddenPin = planned || done;
  }

  /** The footer: distance ridden or left, and the arrival at the finish or the time left. */
  function updateTrip(
    result: Forecast | null,
    state: PositionState,
    rough: string
  ) {
    const total = ride.totalDistance;
    const ridden = state.distance;
    trip.hasDistance = ridden != null;
    trip.distance =
      ridden == null
        ? km(total) + ' km'
        : distanceLeft
          ? km(total - ridden) + ' km left'
          : km(ridden);
    trip.total =
      ridden != null && !distanceLeft ? ' of ' + km(total) + ' km' : '';
    const finish = result?.finish;
    trip.hasTime = finish?.arrival != null;
    trip.time = !finish
      ? 'ETA —'
      : timeLeft || finish.arrival == null
        ? rough +
          duration(finish.elapsed) +
          (finish.arrival == null && ridden == null ? ' total' : ' left')
        : 'ETA ' + rough + time(finish.arrival);
  }

  /**
   * How gold the rider and the pin of the next waypoint are, from 0 for blue
   * to 1 for gold. It begins `glowLeadSeconds` before the forecast arrival
   * and is full at the arrival radius, or the break radius of a stop, so that
   * it means the same at any speed and on a leg of any length. The time from
   * the radius to the pin is taken at the pace of the forecast. Without a
   * forecast it turns gold only within the radius.
   */
  function glow(
    index: number,
    state: PositionState,
    resting: boolean,
    atStart: boolean
  ) {
    if (state.status !== 'on-track' || resting || atStart) return 0;
    if (state.at) return 1;
    const { point, timing } = rows[index];
    const remaining =
      (point.distance ?? 0) - (state.matched ?? state.distance ?? 0);
    const radius = point.stop
      ? settings.limits.breakRadiusMeters
      : settings.limits.arrivalRadiusMeters;
    if (remaining <= radius) return 1;
    const seconds = timing?.moving;
    if (seconds == null || seconds >= glowLeadSeconds) return 0;
    const inside = (seconds * radius) / remaining;
    return Math.min(
      1,
      Math.max(0, (glowLeadSeconds - seconds) / (glowLeadSeconds - inside))
    );
  }

  /**
   * Places the rider between the pins of the current leg and each leg's
   * label between its pins, works out the daylight, and scrolls.
   */
  function layout(
    index: number,
    state: PositionState,
    resting: boolean,
    atStart: boolean,
    follow: boolean,
    anchor: { node: MeasuredRow; offset: number } | undefined
  ) {
    const origin = track.getBoundingClientRect().top - track.scrollTop;
    const top = (node: Element) => node.getBoundingClientRect().top - origin;
    const geometry = rows.map(({ pin, pause }, i) => {
      const y = top(pin) + pin.offsetHeight / 2;
      const exit = pause?.isConnected
        ? top(pause)
        : i === index && resting
          ? top(here)
          : y;
      return { y, exit };
    });
    const target = rows[index];
    const upper = geometry[index].y,
      lower = geometry[index - 1].exit;
    const progress = target.metres
      ? Math.min(
          1,
          Math.max(
            0,
            ((state.distance ?? 0) - rows[index - 1].point.distance) /
              target.metres
          )
        )
      : 1;
    const y = lower - (lower - upper) * progress;
    // The rider follows the matched distance up to the pin, and waits there
    // while at the waypoint, until the next leg begins.
    const passing = target.metres
      ? Math.max(
          0,
          ((state.matched ?? state.distance ?? 0) -
            rows[index - 1].point.distance) /
            target.metres
        )
      : 1;
    const safeY = atStart
      ? lower
      : resting
        ? top(here) + here.offsetHeight / 2
        : lower - (lower - upper) * Math.min(1, passing);
    trip.glow = glow(index, state, resting, atStart);
    riderShift = safeY - top(here) - 22 + 'px';
    rider.style.setProperty('--shift', riderShift);
    for (let i = 1; i < rows.length; i++) {
      const end = geometry[i - 1];
      const gap = end.exit < end.y ? 10 : 0;
      const leg = rows[i].leg;
      if (leg) leg.style.top = (geometry[i].y + end.exit + gap) / 2 + 'px';
    }

    const samples: Sample[] = [];
    // Keep the completed ride on the timeline, fixed at the arrival time.
    const finished = state.status === 'finished';
    const currentTime = finished ? (state.timestamp ?? now()) : now();
    // Only use recorded times behind a live fix. The GPX start may be
    // days away from the actual ride.
    if (state.distance != null) {
      for (const point of session.trail)
        if (point.distance <= state.distance && point.time < currentTime)
          samples.push({ ...point, y: 0 });
      samples.push({ time: currentTime, distance: state.distance, y });
    } else if (start && ride.settings?.dayNight) {
      samples.push({
        time: Date.parse(start) / 1000,
        distance: 0,
        y: geometry[0].y
      });
    }
    if (!finished) {
      for (let i = index; i < rows.length && samples.length; i++) {
        const { timing, point } = rows[i];
        if (i === index && state.at) {
          const departure = currentPosition?.expectedDeparture;
          if (resting && departure != null && departure > currentTime) {
            samples.push({
              time: departure,
              distance: point.distance,
              y: geometry[i].exit
            });
          }
          continue;
        }
        if (timing?.arrival == null || timing.arrival < samples.at(-1)!.time)
          continue;
        samples.push({
          time: timing.arrival,
          distance: point.distance,
          y: geometry[i].y
        });
        if (point.stop && geometry[i].exit < geometry[i].y) {
          samples.push({
            time: timing.departure!,
            distance: point.distance,
            y: geometry[i].exit
          });
        }
      }
    }
    const height = top(rows[0].row) + rows[0].row.offsetHeight;
    // At a set speed the pace is even; otherwise the estimate times the road.
    const estimate = session.speedChanges.length ? null : session.estimate;
    const timed = along(
      samples,
      estimate ? (distance) => estimate.movingAt(distance) : undefined
    );
    // A gap between fixes can span several legs of different heights. Map
    // the distances *after* adding intermediate samples, in one pass from
    // start to rider. Forecast samples already have their pin or break height.
    if (state.distance != null) {
      let leg = 1;
      for (const sample of timed) {
        if (sample.time >= currentTime) break;
        while (leg < index && sample.distance > rows[leg].point.distance) leg++;
        const from = rows[leg - 1].point.distance;
        const span = rows[leg].metres;
        const fraction = span ? (sample.distance - from) / span : 1;
        const bottom = geometry[leg - 1].exit;
        sample.y = bottom + fraction * (geometry[leg].y - bottom);
      }
    }
    trip.daylight = daylight(
      ride.points,
      timed,
      height,
      (t) => time(t).slice(0, 5),
      state.distance == null ? undefined : currentTime
    );

    // Stay on the same pair of waypoints until the departure threshold is
    // crossed. Reserve spare height for upcoming points above the active leg.
    const bottom = top(active) + active.offsetHeight;
    const ideal = Math.min(top(active) - 4, bottom - track.clientHeight + 10);
    home = Math.max(
      0,
      Math.min(track.scrollHeight - track.clientHeight, Math.round(ideal))
    );
    if (follow) track.scrollTop = home;
    else if (anchor) track.scrollTop = top(anchor.node.row) - anchor.offset;
    scrollStatus();
  }

  /** Whether the view follows the rider, and the label of the button that brings it back. */
  function scrollStatus() {
    const delta = home - track.scrollTop;
    following = Math.abs(delta) < 40;
    trip.jump = following
      ? ''
      : (delta > 0 ? '↓ ' : '↑ ') +
        (currentPosition!.state.distance == null ? 'Back to start' : 'Find me');
  }

  /**
   * Where the rows, the breaks, the leg lengths, the estimate, the rider and
   * the highlight of the active leg are on screen, as drawn at this moment,
   * gliding included. Waypoint rows are taken in the order of `rows`, as
   * measureRows() does, since a row that moves is drawn anew in another place.
   */
  function capture() {
    const top = (node: Element) => node.getBoundingClientRect().top;
    const nodes = [...track.querySelectorAll('.waypoint')].reverse();
    const breaks = new Map<number, number>();
    for (const pause of track.querySelectorAll('.break-row')) {
      const index = nodes.indexOf(pause.nextElementSibling!);
      if (index >= 0) breaks.set(index, top(pause));
    }
    const box = active.getBoundingClientRect();
    const reach = getComputedStyle(active);
    return {
      nodes,
      // By its pin, which the eye follows: a row that moves may be laid out
      // differently in its new place.
      rows: nodes.map((node) => top(node.querySelector('.waypoint-pin')!)),
      breaks,
      legs: new Map(
        [...track.querySelectorAll<HTMLElement>('.leg')].map((leg) => [
          leg.dataset.index!,
          top(leg)
        ])
      ),
      here: top(here),
      rider: rider.hidden ? null : top(rider),
      box: {
        top: box.top - parseFloat(reach.getPropertyValue('--focus-top') || '0'),
        bottom:
          box.bottom +
          parseFloat(reach.getPropertyValue('--focus-bottom') || '0')
      }
    };
  }

  /**
   * Lets whatever a render moved glide from where it was drawn before to its
   * new place, so that a new leg, a break or a longer label never makes the
   * timeline jump. Every row, break, leg length and the estimate move by a
   * translate from their old place, the highlight of the active leg reaches
   * back to its old edges, and the rider starts where it was and moves at the
   * same pace, so that it stays with the pin it waited on. A render during a
   * glide starts a new one from where things are at that moment.
   */
  function glide(before: ReturnType<typeof capture>) {
    const after = capture();
    const timing = { duration: 420, easing: 'ease-out' };
    const moves: [Element, number][] = [];
    after.nodes.forEach((node, i) =>
      moves.push([node, before.rows[i] - after.rows[i]])
    );
    for (const [i, y] of after.breaks) {
      const node = after.nodes[i].previousElementSibling!;
      moves.push([node, (before.breaks.get(i) ?? before.rows[i]) - y]);
    }
    for (const leg of track.querySelectorAll<HTMLElement>('.leg')) {
      const was = before.legs.get(leg.dataset.index!);
      if (was != null)
        moves.push([leg, was - after.legs.get(leg.dataset.index!)!]);
    }
    const shift = before.here - after.here;
    moves.push([here, shift]);
    const reach = {
      top: after.box.top - before.box.top,
      bottom: before.box.bottom - after.box.bottom
    };
    if (
      moves.every(([, y]) => Math.abs(y) < 0.5) &&
      Math.abs(reach.top) < 0.5 &&
      Math.abs(reach.bottom) < 0.5
    )
      return;
    if (before.rider != null && !rider.hidden) {
      // The rider starts where it was drawn. Its own transition has the same
      // length and easing, so it keeps pace with the rows on its way.
      rider.style.transition = 'none';
      const end = rider.getBoundingClientRect().top;
      rider.style.setProperty(
        '--shift',
        parseFloat(riderShift) + before.rider - end - shift + 'px'
      );
      void rider.offsetWidth;
      rider.style.transition = '';
      rider.style.setProperty('--shift', riderShift);
    }
    for (const [node, y] of moves) {
      if (Math.abs(y) < 0.5) continue;
      glides.push(
        node.animate([{ translate: `0 ${y}px` }, { translate: '0 0' }], timing)
      );
    }
    glides.push(
      active.animate(
        [
          {
            '--focus-top': reach.top + 'px',
            '--focus-bottom': reach.bottom + 'px'
          },
          { '--focus-top': '0px', '--focus-bottom': '0px' }
        ],
        timing
      )
    );
  }

  /**
   * Brings the whole timeline up to date with the position and the clock.
   * When the target or a break changes while the rider has scrolled away,
   * the row at the top of the view stays where it was.
   */
  function render() {
    if (!view.open || document.hidden) return;
    // Where everything is on screen now, to glide from if the rows move. Not
    // after a resize, nor with reduced motion.
    const before =
      size === track.clientWidth + 'x' + track.clientHeight &&
      !matchMedia('(prefers-reduced-motion: reduce)').matches
        ? capture()
        : null;
    for (const animation of glides.splice(0)) animation.cancel();
    const state = currentPosition!.state;
    day = Math.floor(
      minutes(
        start && state.distance == null ? Date.parse(start) / 1000 : now()
      ) / 1440
    );
    const result = projection(session);
    const off = state.status === 'off-track',
      done = state.status === 'finished';
    const resting = !!state.at?.stop && !off;
    const index = Math.max(
      1,
      rows.findIndex((row) => row.id === state.target?.id)
    );
    const key = index + '/' + resting;
    const follow = following;
    let anchor;
    if (!follow && previousKey !== key) {
      const edge = track.getBoundingClientRect().top;
      const node = rows.findLast(
        (item) => item.row.getBoundingClientRect().bottom > edge
      );
      if (node)
        anchor = { node, offset: node.row.getBoundingClientRect().top - edge };
    }

    // Match the footer precision without rounding the GPS position used for ETAs.
    const atStart =
      index === 1 &&
      state.distance != null &&
      !state.at &&
      !off &&
      !done &&
      km(state.distance) === km(0);
    Object.assign(trip, { index, done, resting, atStart, off });
    const rough = result?.approximate ? '≈ ' : '';
    updateRows(
      index,
      result,
      state,
      rough,
      done || (!!state.at && !off),
      atStart
    );
    updateHere(index, result, state, off, done, resting);
    updateTrip(result, state, rough);
    // Geometry must reflect this fix, including text wrapping, before scrolling.
    flushSync();
    if (previousKey !== key) measureRows();
    // A new leg or break re-orders the rows. Its pins are new elements there:
    // they take the colour of the moment without a fade, then the rider and
    // the waypoint left behind fade on.
    const relaid = previousKey !== key;
    const glowBefore = trip.glow;
    if (relaid) active.style.setProperty('--pin-fade', '0s');
    layout(index, state, resting, atStart, follow, anchor);
    if (relaid) {
      const next = trip.glow;
      trip.glow = glowBefore;
      trip.passedGlow =
        previousIndex != null && index === previousIndex + 1 ? glowBefore : 0;
      flushSync();
      void rider.offsetWidth;
      active.style.removeProperty('--pin-fade');
      trip.glow = next;
      trip.passedGlow = 0;
    }
    if (before) glide(before);
    size = track.clientWidth + 'x' + track.clientHeight;
    previousIndex = index;
    previousKey = key;
  }

  function schedule() {
    cancelAnimationFrame(frame);
    frame = requestAnimationFrame(render);
  }
  view.showModal();
  render();
  const resize = new ResizeObserver(schedule);
  resize.observe(track);
  const stopTick = clock.onTick(() => {
    if (
      currentPosition!.state.distance != null &&
      currentPosition!.state.status !== 'finished'
    )
      schedule();
  });
  document.addEventListener('visibilitychange', schedule);
  positionEvents.addEventListener('change', schedule);
  return {
    alarm: () => alarm(currentPosition!.state.at),
    speed() {
      const current =
        session.speedChanges.at(-1)?.speed ?? projection(session)?.speed;
      speedPicker.open(current ?? 25, {
        project: (value) => projection(session, value),
        time,
        apply(value) {
          const distance = currentPosition!.state.distance ?? 0;
          if (distance < ride.totalDistance)
            session.applySpeed(value, { distance, now: now() });
          render();
        }
      });
    },
    toggleDistance() {
      distanceLeft = !distanceLeft;
      render();
    },
    toggleTime() {
      timeLeft = !timeLeft;
      render();
    },
    jump() {
      track.scrollTop = home;
      scrollStatus();
    },
    scrollStatus,
    close() {
      stopTick();
      resize.disconnect();
      clip.disconnect();
      cancelAnimationFrame(frame);
      document.removeEventListener('visibilitychange', schedule);
      positionEvents.removeEventListener('change', schedule);
      trip.daylight = null;
      trip.rows = [];
    }
  };
}
