// Position a modal menu next to its trigger in the visible viewport.

/** Fit the menu above or below the button and keep it above the phone keyboard. */
export function openMenu(
  menu: HTMLDialogElement,
  button: HTMLElement,
  prefer: 'above' | 'below' = 'above'
) {
  const viewport = window.visualViewport;
  function place() {
    const r = button.getBoundingClientRect();
    const top = (viewport?.offsetTop ?? 0) + 10;
    const bottom = top + (viewport?.height ?? innerHeight) - 20;
    menu.style.maxHeight = bottom - top + 'px';
    const h = menu.offsetHeight;
    const above = r.top - h - 5;
    const below = r.bottom + 5;
    const y =
      above >= top && (prefer === 'above' || below + h > bottom)
        ? above
        : below;
    menu.style.top = Math.max(top, Math.min(y, bottom - h)) + 'px';
    menu.style.left =
      Math.max(10, Math.min(innerWidth - 10, r.right) - menu.offsetWidth) +
      'px';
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
