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
