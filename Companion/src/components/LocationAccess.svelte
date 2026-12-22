<!--
@component
The location access dialog: the state of the permission, the button that
asks for or switches live location, and, when location is blocked, the steps
to allow it on this device.
-->
<script lang="ts">
  import { gpsUI, device, requestLocation } from '../state/location.svelte.ts';
</script>

<dialog id="access" aria-labelledby="access-title">
  <header>
    <h2 id="access-title">{gpsUI.title}</h2>
    <button
      class="round"
      aria-label="Close location"
      onclick={(event) => event.currentTarget.closest('dialog')?.close()}
      >✕</button
    >
  </header>
  <div class="sheet">
    <p id="access-info" role="status">{gpsUI.info}</p>
    <div id="location-help" data-device={device} hidden={!gpsUI.showHelp}>
      <div data-guide="ios">
        <p>
          Open this page in Safari. Tap the page menu beside the address, then
          choose
          <b>Website Settings → Location → Allow</b>.
        </p>
        <p>
          Still blocked? Open
          <b>Settings → Privacy &amp; Security → Location Services</b>. Turn on
          Location Services and allow Safari Websites while using the app.
        </p>
      </div>
      <div data-guide="home">
        <p>
          Open <b>Settings → Privacy &amp; Security → Location Services</b>.
          Turn on Location Services and allow Companion while using the app if
          listed.
        </p>
        <p
          >Return to Companion and try again. Choose <b>Allow</b> if
          prompted.</p
        >
      </div>
      <div data-guide="mac">
        <p>
          In Safari, open <b>Safari → Settings → Websites → Location</b>. Choose
          <b>Allow</b> for this site.
        </p>
        <p>
          Still blocked? Open
          <b>System Settings → Privacy &amp; Security → Location Services</b>
          and allow Safari.
        </p>
      </div>
      <div data-guide="browser">
        <p
          >Open the site controls next to the address. Choose
          <b>Permissions → Location → Allow</b>.</p
        >
        <p
          >Check that location is enabled for your browser in your device
          settings, then try again.</p
        >
      </div>
    </div>
    <button
      class="primary"
      id="request"
      hidden={gpsUI.hideRequest}
      onclick={requestLocation}
      >{gpsUI.request}</button
    >
  </div>
</dialog>

<style>
  #request {
    display: flex;
    align-items: center;
    justify-content: center;
  }
  #location-help [data-guide] {
    display: none;
  }
  #location-help[data-device='ios'] [data-guide='ios'],
  #location-help[data-device='home'] [data-guide='home'],
  #location-help[data-device='mac'] [data-guide='mac'],
  #location-help[data-device='browser'] [data-guide='browser'] {
    display: block;
  }
  #location-help b {
    color: var(--ink);
  }
</style>
