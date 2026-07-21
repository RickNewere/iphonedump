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

window.electronAPI.onFrame(({ width, height, buffer }) => {
  if (canvas.width !== width || canvas.height !== height) {
    canvas.width = width;
    canvas.height = height;
  }
  const imageData = new ImageData(new Uint8ClampedArray(buffer), width, height);
  ctx.putImageData(imageData, 0, 0);
});

// Double-click anywhere toggles fullscreen so the phone screen can be viewed
// full-size on the PC; F does the same, Esc leaves fullscreen.
document.addEventListener('dblclick', () => window.electronAPI.toggleFullscreen());
document.addEventListener('keydown', (e) => {
  if (e.key === 'f' || e.key === 'F') window.electronAPI.toggleFullscreen();
  else if (e.key === 'Escape') window.electronAPI.exitFullscreen();
});
