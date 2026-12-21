// Reading a permission state never requires a position.
const find = selector => document.querySelector(selector);
const request = find('#request');
find('#location').onclick = () => find('#access').showModal();
const states = {
  granted: ['Location allowed', 'Location access is allowed. GPeeks does not track you in the background.'],
  prompt: ['Enable location', 'Allow a single location check to try positioning. The coordinates are discarded immediately.'],
  unknown: ['Check location access', 'This browser cannot show permission status in advance. You can try a single location check.'],
  denied: ['Location blocked', 'Allow location for this site in your browser settings, then try again.'],
  unavailable: ['Location unavailable', 'Location access is unavailable here. Try opening the page over HTTPS in a browser with location services enabled.'],
  checking: ['Checking location…', 'Waiting for a location fix…'],
  retry: ['Location not found', 'No position was available. Check location services or try again outside.']
};
function showState(state) {
  const [label, info] = states[state];
  find('#location').dataset.state = state;
  find('#location span').textContent = label;
  find('#access-info').textContent = info;
  request.hidden = ['granted', 'unavailable', 'checking'].includes(state);
  request.textContent = state === 'prompt' ? 'Allow location' : state === 'unknown' ? 'Check location' : 'Try again';
}
let permission;
let requesting = false;
async function checkPermission() {
  if (requesting) return;
  if (!navigator.geolocation) return showState('unavailable');
  try {
    permission = await navigator.permissions.query({ name: 'geolocation' });
    permission.onchange = () => { if (!requesting) showState(permission.state); };
    if (!requesting) showState(permission.state);
  } catch {
    if (!requesting) showState('unknown');
  }
}
request.onclick = () => {
  requesting = true;
  showState('checking');
  function finish(state) {
    requesting = false;
    showState(state);
  }
  try {
    navigator.geolocation.getCurrentPosition(
      () => finish('granted'),
      error => finish(error.code === 1 ? 'denied' : 'retry'),
      { timeout: 10000 }
    );
  } catch { finish('unavailable'); }
};
document.addEventListener('visibilitychange', () => { if (!document.hidden) checkPermission(); });
checkPermission();
