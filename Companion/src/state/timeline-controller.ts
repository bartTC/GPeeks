/**
 * Drives the open timeline: the texts of the rows, the rider between two
 * waypoints, the daylight, and the scroll position.
 *
 * The timeline runs upwards, from the start at the bottom to the finish at
 * the top. Svelte renders the rows from `timeline`. This controller combines
 * pending fixes and clock ticks into one redraw, then measures the rows to
 * place the rider by distance along the leg. The view follows the rider
 * unless they have scrolled away.
 */
import { routeRows, timingById } from '../lib/route-rows.ts';
import {
  remainingMinutes,
  type RideSession,
  type Forecast,
  type Timing
} from '../lib/forecast.ts';
import type { PositionState } from '../lib/position.ts';
import type SpeedPicker from '../components/SpeedPicker.svelte';
import type AlarmPicker from '../components/AlarmPicker.svelte';
import { clock, demoRide } from '#ride-runtime';
import { currentPosition, positionEvents } from './location.svelte.ts';
import {
  timelineClock,
  duration,
  shortDuration,
  signedMargin
} from '../lib/time.ts';
import { showDetails } from './map.svelte.ts';
import { flushSync } from 'svelte';
import { timeline as trip } from './timeline.svelte.ts';
import { settings } from './settings.svelte.ts';
import { sectionStats } from '../lib/track.ts';
import { along, daylight, type Sample } from '../lib/daylight.ts';

const margin = (s: number) =>
  duration(Math.abs(s)) + (s < 0 ? ' late' : ' margin');
const now = clock.now;

/** The rendered elements of a row, found again after each change of layout, and the timing it shows. */
class LayoutRow {
  row!: HTMLElement;
  pin!: HTMLElement;
  leg?: HTMLElement;
  timing?: Timing;
}
/** A route row with its current DOM elements and forecast timing. */
type MeasuredRow = LayoutRow & ReturnType<typeof routeRows>[number];

/**
 * How long before the forecast arrival at the next waypoint the rider and its
 * pin begin to turn gold, in seconds. DESIGN.md describes the same lead time.
 */
const glowLeadSeconds = 5 * 60;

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
  const header = find('.timeline-header');
  const active = find('#leg-focus');
  const here = find('#here');
  const rider = find('#rider');
  const { ride } = session;
  const rows = routeRows(ride).map((item) =>
    Object.assign(new LayoutRow(), item)
  );
  const start = ride.settings?.start;
  let formatTime: ReturnType<typeof timelineClock>;
  const time = (seconds: number) => formatTime(seconds);
  let original = session.plan;
  let plan = timingById(original);
  let home = 0,
    following = true;
  const nearHome = (scroll: number) => Math.abs(home - scroll) < 40;
  const playing = () => __DEMO__ && demoRide!.playing;
  let mapOpen = false;
  // Scroll positions that keep the whole active leg inside the safe area.
  let visibleFrom = 0,
    visibleUntil = 0;
  let previousIndex: number | undefined;
  /** Where layout() places the rider, kept to glide there after a relayout. */
  let riderShift = '0px';
  /** The visible size of the track at the last render, and the glides under way. */
  const viewportHeight = () => window.innerHeight - header.offsetHeight;
  const viewportSize = () => track.clientWidth + 'x' + viewportHeight();
  let size = '';
  const glides: Animation[] = [];
  const clip = new IntersectionObserver(
    (entries) => {
      for (const entry of entries)
        (entry.target as HTMLElement).style.opacity =
          entry.intersectionRatio >= 0.98 ? '1' : '0';
    },
    { threshold: 0.98 }
  );
  let frame = 0;
  trip.rows = rows.map((item, index) => {
    const { point, metres, id } = item;
    return {
      index,
      metres,
      reached: false,
      label: '',
      ago: '',
      arrivalLabel: '',
      arrival: '',
      deadline: '',
      invalidCutoff: !point.cutoff && !!point.unreadableCutoff,
      buffer: '',
      urgency: '',
      departure: '',
      name: point.name,
      kind: point.kind,
      note: point.note ?? '',
      endpoint: id === 'start' || id === 'finish' ? id : '',
      stop: '',
      inspect: () => showDetails(session, point, item.timing)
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
    });
    if (previousIndex == null) {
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
    if (original !== session.plan) {
      original = session.plan;
      plan = timingById(original);
    }
    const future = timingById(forecast);
    for (const [i, item] of rows.entries()) {
      const { point, id, destination } = item;
      const row = trip.rows[i];
      const passed = i < index && !atStart;
      const target = i === index;
      const key = destination && !ride.settings?.cutoff ? destination.id : id;
      const predicted = future.get(key);
      const timing = (item.timing = predicted ?? plan.get(key));
      const label = target
        ? state.status === 'finished'
          ? 'Arrived'
          : stationary
            ? 'You are here'
            : 'Up next'
        : '';
      row.stop = point.stop && id !== 'finish' ? shortDuration(point.stop) : '';
      row.label = label;
      row.reached =
        (passed && state.distance != null) || (target && stationary);
      const approx = predicted ? rough : '';
      row.ago =
        passed && state.distance != null
          ? settings.units.distanceText(state.distance - point.distance) +
            ' ago'
          : '';
      let arrival = '';
      let arrivalLabel = '';
      if (i === 0) arrival = start ? time(Date.parse(start) / 1000) : '';
      else if (timing?.arrival != null) {
        const planned = passed || !predicted || state.distance == null;
        arrivalLabel = planned ? 'Plan' : 'Arrival';
        arrival = (planned ? '' : approx) + time(timing.arrival);
      } else if (timing) {
        arrivalLabel = 'From start';
        arrival = duration(timing.elapsed);
      }
      row.arrivalLabel = arrivalLabel;
      row.arrival = target && stationary ? '' : arrival;
      row.deadline = point.cutoff ? time(Date.parse(point.cutoff) / 1000) : '';
      const buffer =
        target && stationary && point.cutoff
          ? Date.parse(point.cutoff) / 1000 - state.timestamp!
          : timing?.margin;
      row.buffer =
        !passed && buffer != null ? approx + signedMargin(buffer) : '';
      row.urgency =
        buffer == null
          ? ''
          : buffer < 0
            ? 'late'
            : buffer < 1200
              ? 'tight'
              : 'ok';
      // Once reached, the live forecast no longer includes this point.
      // Keep the departure from the approach while there is still a wait.
      const departure =
        target && state.at
          ? forecast?.wait
            ? currentPosition?.expectedDeparture
            : null
          : timing?.departure;
      row.departure =
        target && departure != null ? 'Leave ' + approx + time(departure) : '';
    }
  }

  /**
   * The current leg, arrival at a waypoint or the finish, or an off-track fix.
   */
  function updateHere(
    index: number,
    forecast: Forecast | null,
    state: PositionState,
    off: boolean,
    done: boolean
  ) {
    const { point, metres, timing } = rows[index];
    const planned = state.distance == null;
    const remaining = state.remaining ?? metres;
    trip.speed = session.speed
      ? settings.units.speedText(session.speed, session.ride.settings?.sport)
      : '';
    let message = '';
    if (
      !off &&
      state.at?.stop &&
      forecast?.critical &&
      forecast.critical.margin < 1200
    ) {
      const critical = rows.find(
        (item) =>
          item.id === forecast.critical!.id ||
          item.destination?.id === forecast.critical!.id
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
        : state.at
          ? 'Waypoint'
          : planned
            ? 'Route plan'
            : '';
    trip.remaining = done
      ? 'Finished!'
      : !off && state.at
        ? 'Reached'
        : settings.units.distanceText(remaining) +
          (off || planned ? '' : ' left');
    let gain = '';
    let estimate = '';
    trip.visit = '';
    if (off) {
      trip.visit = settings.units.distanceText(state.offset!) + ' from track';
    } else if (done)
      trip.visit =
        settings.units.distance(ride.totalDistance) +
        ' ' +
        settings.units.distanceUnit;
    else if (state.at)
      trip.visit = 'Next · ' + (rows[index + 1]?.point.name ?? 'Finish');
    else {
      const seconds = timing?.elapsed;
      if (seconds != null) estimate = duration(Math.ceil(seconds / 60) * 60);
      const stats = sectionStats(
        ride.points,
        state.distance ?? 0,
        point.distance
      );
      if (stats.hasElevation) gain = settings.units.short(stats.ascent);
    }
    trip.estimate = estimate;
    trip.gain = gain;
    trip.hiddenPin = planned;
  }

  /**
   * How gold the rider and the pin of the next waypoint are, from 0 for blue
   * to 1 for gold. It begins `glowLeadSeconds` before the forecast arrival
   * and is full at the arrival radius, so that
   * it means the same at any speed and on a leg of any length. The time from
   * the radius to the pin is taken at the pace of the forecast. Without a
   * forecast it turns gold only within the radius.
   */
  function glow(index: number, state: PositionState, atStart: boolean) {
    if (state.status !== 'on-track' || atStart) return 0;
    if (state.at) return 1;
    const { point, timing } = rows[index];
    const remaining =
      (point.distance ?? 0) - (state.matched ?? state.distance ?? 0);
    const radius = settings.limits.arrivalRadiusMeters;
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
    atStart: boolean,
    wait: number,
    follow: boolean,
    anchor: { node: MeasuredRow; offset: number } | undefined
  ) {
    const origin = track.getBoundingClientRect().top;
    const top = (node: Element) => node.getBoundingClientRect().top - origin;
    const pins = rows.map(({ pin }) => top(pin) + pin.offsetHeight / 2);
    // Use the same interpolation for the trail and the live position so a
    // stationary interval always lands on one pixel, including between pins.
    function onLeg(i: number, distance: number) {
      const from = rows[i - 1].point.distance;
      const span = rows[i].metres;
      if (!span || distance >= rows[i].point.distance) return pins[i];
      const fraction = Math.max(0, (distance - from) / span);
      return pins[i - 1] + fraction * (pins[i] - pins[i - 1]);
    }
    const y = onLeg(index, state.distance ?? 0);
    // The rider follows the matched distance up to the pin, and waits there
    // while at the waypoint, until the next leg begins.
    const safeY = atStart
      ? pins[index - 1]
      : onLeg(index, state.matched ?? state.distance ?? 0);
    trip.glow = glow(index, state, atStart);
    riderShift = safeY - top(here) - 22 + 'px';
    rider.style.setProperty('--shift', riderShift);
    for (let i = 1; i < rows.length; i++) {
      const leg = rows[i].leg;
      if (leg) leg.style.top = (pins[i] + pins[i - 1]) / 2 + 'px';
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
        y: pins[0]
      });
    }
    if (!finished) {
      for (let i = index; i < rows.length && samples.length; i++) {
        const { timing, point } = rows[i];
        if (i === index && state.at) {
          if (wait > 0) {
            samples.push({
              time: currentTime + wait,
              distance: point.distance,
              y: pins[i]
            });
          }
          continue;
        }
        if (timing?.arrival == null || timing.arrival < samples.at(-1)!.time)
          continue;
        samples.push({
          time: timing.arrival,
          distance: point.distance,
          y: pins[i]
        });
        if (point.stop && timing.departure != null) {
          samples.push({
            time: timing.departure,
            distance: point.distance,
            y: pins[i]
          });
        }
      }
    }
    const height = top(rows[0].row) + rows[0].row.offsetHeight;
    // Scaling every moving time equally preserves the profile's time shares.
    const timed = along(samples, session.estimate?.movingAt);
    // A gap between fixes can span several legs of different heights. Map
    // the distances *after* adding intermediate samples, in one pass from
    // start to rider. Forecast samples already have their pin height.
    if (state.distance != null) {
      let leg = 1;
      for (const sample of timed) {
        if (sample.time >= currentTime) break;
        while (leg < index && sample.distance > rows[leg].point.distance) leg++;
        sample.y = onLeg(leg, sample.distance);
      }
    }
    trip.daylight = daylight(
      ride.points,
      timed,
      height,
      (t) => time(t).slice(0, 5),
      state.distance == null ? undefined : currentTime,
      (y) => {
        // Keep the stripes clear of the name and above the active highlight.
        const i = pins.indexOf(y);
        return i > 0 ? top(rows[i].row) : y;
      }
    );

    // Stay on the same pair of waypoints until the departure threshold is
    // crossed. Reserve spare height for upcoming points above the active leg.
    const activeTop = top(active);
    const bottom = activeTop + active.offsetHeight;
    // Keep the active waypoint clear of the floating actions on short screens.
    const inset = getComputedStyle(track);
    const available = viewportHeight();
    visibleFrom =
      bottom -
      available +
      parseFloat(inset.getPropertyValue('--timeline-bottom'));
    visibleUntil =
      activeTop - parseFloat(inset.getPropertyValue('--timeline-top'));
    const topLimit = activeTop - parseFloat(inset.scrollPaddingTop);
    const bottomLimit =
      bottom - available + parseFloat(inset.scrollPaddingBottom);
    const ideal = Math.min(topLimit, bottomLimit);
    home = Math.max(
      0,
      Math.min(track.clientHeight - available, Math.round(ideal))
    );
    if (follow) {
      // Safari can adjust the scroll position as the track changes height.
      // Avoid a second glide if the leg still clears both toolbars.
      const scroll = window.scrollY;
      const stay =
        playing() &&
        nearHome(scroll) &&
        scroll >= bottomLimit &&
        scroll <= topLimit;
      if (!stay) window.scrollTo(0, home);
    } else if (anchor) window.scrollTo(0, top(anchor.node.row) - anchor.offset);
    scrollStatus();
  }

  /** Whether the view follows the rider, and the label of the button that brings it back. */
  function scrollStatus() {
    if (mapOpen) return;
    const scroll = window.scrollY;
    const delta = home - scroll;
    following = nearHome(scroll);
    const inView = scroll >= visibleFrom && scroll <= visibleUntil;
    trip.jump =
      following || inView
        ? ''
        : (delta > 0 ? '↓ ' : '↑ ') +
          (currentPosition!.state.distance == null
            ? 'Back to start'
            : 'Find me');
  }

  /**
   * Where the rows, the leg lengths, the estimate, the rider and
   * the highlight of the active leg are on screen, as drawn at this moment,
   * gliding included. Waypoint rows are taken in the order of `rows`, as
   * measureRows() does, since a row that moves is drawn anew in another place.
   */
  function capture() {
    const top = (node: Element) => node.getBoundingClientRect().top;
    const nodes = [...track.querySelectorAll('.waypoint')].reverse();
    const box = active.getBoundingClientRect();
    const reach = getComputedStyle(active);
    return {
      nodes,
      // By its pin, which the eye follows: a row that moves may be laid out
      // differently in its new place.
      rows: nodes.map((node) => top(node.querySelector('.waypoint-pin')!)),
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
   * new place, so that a new leg or a longer label never makes the
   * timeline jump. Every row, leg length and the estimate move by a
   * translate from their old place, the highlight of the active leg reaches
   * back to its old edges, and the rider starts where it was and moves at the
   * same pace, so that it stays with the pin it waited on. A render during a
   * glide starts a new one from the current positions. During demo playback
   * schedulePosition() holds routine redraws until the glide finishes.
   */
  function glide(before: ReturnType<typeof capture>) {
    const after = capture();
    const timing = { duration: 420, easing: 'ease-out' };
    const moves: [Element, number][] = [];
    after.nodes.forEach((node, i) =>
      moves.push([node, before.rows[i] - after.rows[i]])
    );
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
    // Keep the highlight last in the list. Playback uses its finish event
    // to draw the latest position, even when only a row moved.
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
   * When the target changes while the rider has scrolled away,
   * the row at the top of the view stays where it was.
   */
  function render() {
    if (!view.open || document.hidden || mapOpen) return;
    // Where everything is on screen now, to glide from if the rows move. Not
    // after a resize, nor with reduced motion.
    const before =
      size === viewportSize() &&
      !matchMedia('(prefers-reduced-motion: reduce)').matches
        ? capture()
        : null;
    for (const animation of glides.splice(0)) animation.cancel();
    const state = currentPosition!.state;
    formatTime = timelineClock(
      start,
      start && state.distance == null ? Date.parse(start) / 1000 : now()
    );
    const result = currentPosition!.forecastOrPlan();
    const off = state.status === 'off-track',
      done = state.status === 'finished';
    const index = Math.max(
      1,
      rows.findIndex((row) => row.id === state.target?.id)
    );
    const relaid = previousIndex !== index;
    const follow = following;
    let anchor;
    if (!follow && relaid) {
      const edge = header.getBoundingClientRect().bottom;
      const node = rows.findLast(
        (item) => item.row.getBoundingClientRect().bottom > edge
      );
      if (node)
        anchor = { node, offset: node.row.getBoundingClientRect().top - edge };
    }

    // Keep the rider on the start pin for the first 50 metres in either unit system.
    const atStart =
      index === 1 &&
      state.distance != null &&
      !state.at &&
      (!off || state.distance === 0) &&
      !done &&
      state.distance < 50;
    Object.assign(trip, { index, done, atStart, off });
    const rough = result?.approximate ? '≈ ' : '';
    trip.covered = state.distance ?? 0;
    const arrival = done ? state.timestamp : result?.finish.arrival;
    trip.eta = arrival != null ? rough + time(arrival) : '';
    trip.minutes =
      !done && result
        ? remainingMinutes(result.finish, session.estimate?.pauseFactor)
        : null;
    updateRows(
      index,
      result,
      state,
      rough,
      done || (!!state.at && !off),
      atStart
    );
    updateHere(index, result, state, off, done);
    // Geometry must reflect this fix, including text wrapping, before scrolling.
    flushSync();
    if (relaid) measureRows();
    // A new leg re-orders the rows. Its pins are new elements there:
    // they take the colour of the moment without a fade, then the rider and
    // the waypoint left behind fade on.
    const glowBefore = trip.glow;
    if (relaid) active.style.setProperty('--pin-fade', '0s');
    layout(index, state, atStart, result?.wait ?? 0, follow, anchor);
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
    size = viewportSize();
    previousIndex = index;
  }

  function schedule() {
    cancelAnimationFrame(frame);
    frame = requestAnimationFrame(render);
  }
  // Playback sends a fix every 120 ms. Let the 420 ms glide finish once,
  // then draw the latest position. Scrubbing and live GPS stay immediate.
  function schedulePosition() {
    if (playing()) {
      const highlight = glides.at(-1);
      if (highlight?.playState === 'running') {
        highlight.onfinish = schedule;
        return;
      }
    }
    schedule();
  }
  view.showModal();
  view.focus({ preventScroll: true });
  render();
  const resize = new ResizeObserver(schedule);
  resize.observe(header);
  window.addEventListener('resize', schedule);
  window.addEventListener('scroll', scrollStatus);
  const stopTick = clock.onTick(() => {
    if (
      currentPosition!.state.distance != null &&
      currentPosition!.state.status !== 'finished'
    )
      schedulePosition();
  });
  document.addEventListener('visibilitychange', schedule);
  positionEvents.addEventListener('change', schedulePosition);
  return {
    // The full-screen map uses the same document scroll position to reach
    // behind Safari's bars. Resume following or browsing where we left off.
    map(open: () => HTMLDialogElement) {
      const offset = window.scrollY;
      mapOpen = true;
      open().addEventListener(
        'close',
        () => {
          window.scrollTo(0, offset);
          mapOpen = false;
          render();
        },
        { once: true }
      );
    },
    // Check the circles along the shared axis at tap time, even during a glide.
    // The start pin keeps its bounds while the arrow hides it.
    coveredWaypoint() {
      const arrow = rider.firstElementChild!.getBoundingClientRect();
      for (const index of [trip.index, trip.index - 1]) {
        const pin = rows[index].pin.firstElementChild!.getBoundingClientRect();
        if (arrow.top < pin.bottom && arrow.bottom > pin.top)
          return trip.rows[index];
      }
    },
    alarm: () => openAlarm(session),
    speed(mode: 'prompt' | 'edit' = 'edit') {
      const last = rows.at(-1)!;
      speedPicker.open(session.speed, {
        prompt: mode === 'prompt',
        sport: session.ride.settings?.sport,
        project(value) {
          const forecast = currentPosition!.forecastOrPlan(value);
          if (!forecast) return null;
          // A GPX waypoint at the end supplies the finish cut-off when
          // the route has none. It never gets a second row in the preview.
          const destination = last.destination?.id;
          const finish =
            destination != null && !ride.settings?.cutoff
              ? forecast.waypoints.find((row) => row.id === destination)
              : null;
          const { next } = forecast;
          return {
            finish: finish ?? forecast.finish,
            breaks: forecast.finish.stops + forecast.wait,
            next:
              next.id === 'finish' || next.id === destination
                ? null
                : {
                    name: rows.find((row) => row.id === next.id)!.point.name,
                    timing: next
                  }
          };
        },
        time,
        apply(value) {
          const distance = currentPosition!.state.distance ?? 0;
          if (distance < ride.totalDistance)
            session.applySpeed(value, { distance, now: now() });
          render();
        }
      });
    },
    jump() {
      window.scrollTo(0, home);
      scrollStatus();
    },
    close() {
      stopTick();
      if (__DEMO__) {
        for (const animation of glides) animation.cancel();
      }
      resize.disconnect();
      window.removeEventListener('resize', schedule);
      window.removeEventListener('scroll', scrollStatus);
      clip.disconnect();
      cancelAnimationFrame(frame);
      document.removeEventListener('visibilitychange', schedule);
      positionEvents.removeEventListener('change', schedulePosition);
      trip.daylight = null;
      trip.rows = [];
    }
  };
}
