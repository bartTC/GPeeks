// Clock wheels wrap, speed wheels stop at their limits.
export function numberWheel(el, step = 1, clock = false) {
  const max = Number(el.getAttribute('aria-valuemax'));
  const wrap = n => ((n % (max + 1)) + max + 1) % (max + 1);
  const clamp = n => Math.max(0, Math.min(max, n));
  const rows = Array.from({ length: 5 }, () => el.appendChild(document.createElement('span')));
  const rowHeight = 44;
  let value, drag, typed = '', lastKey = 0, scroll = 0, lastWheel = 0;

  function paint(position) {
    rows.forEach((row, i) => {
      const n = value + (i - 2) * step;
      row.textContent = clock ? String(wrap(n)).padStart(2, '0') : n < 0 || n > max ? '' : n;
      row.classList.toggle('chosen', n === value);
      const angle = (n - position) / step * .4;
      const y = Math.sin(angle) * rowHeight / .4;
      row.style.transform = 'translateY(' + y + 'px) rotateX(' + -angle + 'rad)';
    });
  }
  function select(n, notify = true) {
    const position = clock ? n : clamp(n);
    const rounded = Math.round(position / step) * step;
    const next = clock ? wrap(rounded) : rounded;
    const changed = next !== value;
    value = next;
    el.setAttribute('aria-valuenow', value);
    paint(next + (position - rounded));
    if (changed && notify) el.dispatchEvent(new Event('input', { bubbles: true }));
  }
  el.onkeydown = e => {
    const keys = { ArrowUp: value + step, ArrowDown: value - step, Home: 0, End: max };
    if (Object.hasOwn(keys, e.key)) {
      e.preventDefault();
      typed = '';
      select(keys[e.key]);
    } else if (/^[0-9]$/.test(e.key) && !e.metaKey && !e.ctrlKey && !e.altKey) {
      e.preventDefault();
      typed = e.timeStamp - lastKey < 800 && typed.length < String(max).length ? typed + e.key : e.key;
      lastKey = e.timeStamp;
      if (Number(typed) <= max && Number(typed) % step === 0) select(Number(typed));
    }
  };
  el.addEventListener('wheel', e => {
    e.preventDefault();
    if (e.timeStamp - lastWheel > 160 || Math.sign(scroll) !== Math.sign(e.deltaY)) scroll = 0;
    lastWheel = e.timeStamp;
    scroll += e.deltaMode ? Math.sign(e.deltaY) * rowHeight : e.deltaY;
    if (Math.abs(scroll) >= rowHeight) {
      select(value + Math.sign(scroll) * step);
      scroll = 0;
    }
  }, { passive: false });
  el.onpointerdown = e => {
    if (e.button !== 0 || drag) return;
    el.setPointerCapture(e.pointerId);
    drag = { id: e.pointerId, y: e.clientY, value };
  };
  el.onpointermove = e => {
    if (drag?.id !== e.pointerId) return;
    const dy = drag.y - e.clientY;
    if (Math.abs(dy) > 5) drag.moved = true;
    if (drag.moved) select(drag.value + dy / rowHeight * step);
  };
  el.onpointerup = e => {
    if (drag?.id !== e.pointerId || drag.moved) return;
    const rect = el.getBoundingClientRect();
    const row = Math.round((e.clientY - rect.top - rect.height / 2) / rowHeight);
    select(value + row * step);
  };
  el.onlostpointercapture = el.onpointercancel = () => {
    drag = null;
    paint(value);
  };
  return {
    get value() { return value; },
    set value(n) { typed = ''; scroll = 0; select(n, false); }
  };
}
