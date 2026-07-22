const statusEl = document.getElementById('status');
const canvas = document.getElementById('screen');
const ctx = canvas.getContext('2d');

const STATUS_LABELS = {
  'no-device': 'Waiting for iPhone (connect the Lightning cable)...',
  'device-connected-waiting-broadcast': 'iPhone connected. Start broadcasting from the IphoneDump app.',
  'streaming': '',
};

window.electronAPI.onStatus((status) => {
  statusEl.textContent = STATUS_LABELS[status] ?? '';
  statusEl.style.display = STATUS_LABELS[status] ? 'block' : 'none';
});

// Hold only the most recent frame and paint it on the display refresh tick.
// Frames arriving faster than we can paint are coalesced (older ones dropped),
// which keeps the picture live instead of falling behind during fullscreen.
let latestFrame = null;
window.electronAPI.onFrame((frame) => {
  latestFrame = frame;
});

function paint() {
  if (latestFrame) {
    const { width, height, buffer } = latestFrame;
    latestFrame = null;
    if (canvas.width !== width || canvas.height !== height) {
      canvas.width = width;
      canvas.height = height;
    }
    ctx.putImageData(new ImageData(new Uint8ClampedArray(buffer), width, height), 0, 0);
  }
  requestAnimationFrame(paint);
}
requestAnimationFrame(paint);

// Double-click anywhere toggles fullscreen so the phone screen can be viewed
// full-size on the PC; F does the same, Esc leaves fullscreen.
document.addEventListener('dblclick', () => window.electronAPI.toggleFullscreen());
document.addEventListener('keydown', (e) => {
  if (e.key === 'f' || e.key === 'F') window.electronAPI.toggleFullscreen();
  else if (e.key === 'Escape') window.electronAPI.exitFullscreen();
});
