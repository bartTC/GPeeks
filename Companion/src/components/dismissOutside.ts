/** Only dismiss a tap that begins and ends outside the sheet. */
export function dismissOutside(
  dialog: HTMLDialogElement,
  dismiss = () => dialog.close()
) {
  function outside(e: MouseEvent) {
    if (e.target !== dialog) return false;
    const r = dialog.getBoundingClientRect();
    return (
      e.clientX < r.left ||
      e.clientX > r.right ||
      e.clientY < r.top ||
      e.clientY > r.bottom
    );
  }
  let startedOutside = false;
  const start = (e: PointerEvent) => {
    startedOutside = outside(e);
  };
  const end = (e: MouseEvent) => {
    if (startedOutside && outside(e)) dismiss();
  };
  dialog.addEventListener('pointerdown', start);
  dialog.addEventListener('click', end);
  return () => {
    dialog.removeEventListener('pointerdown', start);
    dialog.removeEventListener('click', end);
  };
}
