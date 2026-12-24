// Position a modal menu next to its trigger in the visible viewport.

/** Fit the menu above or below the button and keep it above the phone keyboard. */
export function openMenu(
  menu: HTMLDialogElement,
  button: HTMLElement,
  prefer: 'above' | 'below' = 'above',
  { pointer = false }: { pointer?: boolean } = {}
) {
  const viewport = window.visualViewport;
  function place() {
    const r = button.getBoundingClientRect();
    const top = (viewport?.offsetTop ?? 0) + 10;
    const bottom = top + (viewport?.height ?? innerHeight) - 20;
    menu.style.maxHeight = bottom - top + 'px';
    const h = menu.offsetHeight;
    // A pointed menu leaves room for the label beside the pin.
    const gap = pointer ? 24 : 5;
    const above = r.top - h - gap;
    const below = r.bottom + gap;
    const y =
      above >= top && (prefer === 'above' || below + h > bottom)
        ? above
        : below;
    menu.style.top = Math.max(top, Math.min(y, bottom - h)) + 'px';
    const left = Math.max(
      10,
      Math.min(innerWidth - 10, r.right) - menu.offsetWidth
    );
    menu.style.left = left + 'px';
    if (pointer) {
      const x = r.left + r.width / 2;
      menu.classList.toggle('above', y === above);
      menu.style.setProperty('--pointer-x', x - left + 'px');
      menu.style.setProperty('--trigger-x', x + 'px');
      menu.style.setProperty('--trigger-y', r.top + r.height / 2 + 'px');
    }
  }
  menu.showModal();
  menu.scrollTop = 0;
  place();
  viewport?.addEventListener('resize', place);
  viewport?.addEventListener('scroll', place);
  menu.addEventListener(
    'close',
    () => {
      viewport?.removeEventListener('resize', place);
      viewport?.removeEventListener('scroll', place);
    },
    { once: true }
  );
}
