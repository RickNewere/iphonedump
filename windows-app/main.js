const { app, BrowserWindow, ipcMain, screen } = require('electron');
const path = require('path');
const net = require('net');
const { spawn, execFile } = require('child_process');

// Must match FrameServer.port in ios/MirrorBroadcast/FrameServer.swift.
const REMOTE_PORT = 12777;
const LOCAL_PORT = 12780;
const MAX_DIMENSION = 960;
const HEADER_SIZE = 12; // 4-byte length + 4-byte width + 4-byte height, all big-endian

const BIN_DIR = path.join(__dirname, 'bin');
const IPROXY_PATH = path.join(BIN_DIR, 'iproxy.exe');
const IDEVICE_ID_PATH = path.join(BIN_DIR, 'idevice_id.exe');
const FFMPEG_PATH = path.join(BIN_DIR, 'ffmpeg.exe');

let win;
let iproxyProcess = null;
let socket = null;
let ffmpegProcess = null;
let socketRecvBuffer = Buffer.alloc(0);
let ffmpegRecvBuffer = Buffer.alloc(0);
let currentSourceSize = null; // { width, height } as reported by the phone
let currentScaledSize = null; // { w, h } actually produced by ffmpeg
let deviceConnected = false;
let reconnectTimer = null;
let isFullScreen = false;

function log(msg) {
  const t = new Date().toISOString().substr(11, 8);
  console.log(`[${t}] ${msg}`);
}

function evenify(x) {
  return x % 2 === 0 ? x : x - 1;
}

function computeScaledSize(width, height) {
  if (width <= MAX_DIMENSION && height <= MAX_DIMENSION) {
    return { w: evenify(width), h: evenify(height) };
  }
  const scale = MAX_DIMENSION / Math.max(width, height);
  return {
    w: evenify(Math.round(width * scale)),
    h: evenify(Math.round(height * scale)),
  };
}

function sendStatus(status) {
  if (win && !win.isDestroyed()) {
    win.webContents.send('status', status);
  }
}

function createWindow() {
  win = new BrowserWindow({
    width: 480,
    height: 900,
    backgroundColor: '#000000',
    webPreferences: {
      preload: path.join(__dirname, 'preload.js'),
      contextIsolation: true,
    },
  });
  win.loadFile('index.html');
}

// Resize the windowed frame to match the phone's aspect ratio, fitting inside
// the visible screen area. Called only when a new frame size arrives (rotation
// or first frame), and skipped while fullscreen so it does not fight the OS.
function resizeWindowToAspect(width, height) {
  if (!win || win.isDestroyed() || win.isFullScreen()) return;
  const area = screen.getPrimaryDisplay().workAreaSize;
  const maxW = Math.floor(area.width * 0.9);
  const maxH = Math.floor(area.height * 0.9);
  const scale = Math.min(maxW / width, maxH / height, 1);
  win.setContentSize(Math.round(width * scale), Math.round(height * scale));
  win.center();
}

function updateFullScreen(width, height) {
  const landscape = width > height;
  if (landscape !== isFullScreen) {
    isFullScreen = landscape;
    win.setFullScreen(landscape);
  }
}

// Manual fullscreen toggle from the renderer (double-click or F key), so the
// user can go fullscreen even in portrait or override the automatic behavior.
ipcMain.on('toggle-fullscreen', () => {
  if (!win || win.isDestroyed()) return;
  isFullScreen = !win.isFullScreen();
  win.setFullScreen(isFullScreen);
});

ipcMain.on('exit-fullscreen', () => {
  if (!win || win.isDestroyed() || !win.isFullScreen()) return;
  isFullScreen = false;
  win.setFullScreen(false);
});

function stopFfmpeg() {
  if (ffmpegProcess) {
    ffmpegProcess.stdin.removeAllListeners();
    ffmpegProcess.stdout.removeAllListeners();
    ffmpegProcess.kill();
    ffmpegProcess = null;
  }
  ffmpegRecvBuffer = Buffer.alloc(0);
}

function startFfmpeg(width, height) {
  stopFfmpeg();
  currentScaledSize = computeScaledSize(width, height);
  resizeWindowToAspect(currentScaledSize.w, currentScaledSize.h);

  ffmpegProcess = spawn(FFMPEG_PATH, [
    '-f', 'h264',
    '-i', 'pipe:0',
    '-vf', `scale=${currentScaledSize.w}:${currentScaledSize.h}`,
    '-f', 'rawvideo',
    '-pix_fmt', 'rgba',
    'pipe:1',
  ]);

  ffmpegProcess.on('error', (err) => {
    console.error('ffmpeg failed to start:', err.message);
  });
  if (ffmpegProcess.stderr) {
    ffmpegProcess.stderr.on('data', (d) => {
      const line = d.toString().trim();
      // ffmpeg is very chatty; only surface error-ish lines.
      if (/error|invalid|failed|no such|unable/i.test(line)) log(`[ffmpeg] ${line}`);
    });
  }
  ffmpegProcess.on('exit', (code) => log(`ffmpeg exited with code ${code}`));

  const frameByteSize = currentScaledSize.w * currentScaledSize.h * 4;
  ffmpegProcess.stdout.on('data', (chunk) => {
    ffmpegRecvBuffer = Buffer.concat([ffmpegRecvBuffer, chunk]);
    while (ffmpegRecvBuffer.length >= frameByteSize) {
      const frame = ffmpegRecvBuffer.subarray(0, frameByteSize);
      ffmpegRecvBuffer = ffmpegRecvBuffer.subarray(frameByteSize);
      if (win && !win.isDestroyed()) {
        win.webContents.send('frame', {
          width: currentScaledSize.w,
          height: currentScaledSize.h,
          buffer: frame,
        });
      }
      updateFullScreen(currentScaledSize.w, currentScaledSize.h);
    }
  });
}

function handleSocketFrame(width, height, payload) {
  if (!currentSourceSize || currentSourceSize.width !== width || currentSourceSize.height !== height) {
    log(`FRAME received from phone: source ${width}x${height}, payload ${payload.length} bytes. Starting ffmpeg decode.`);
    currentSourceSize = { width, height };
    startFfmpeg(width, height);
    sendStatus('streaming');
  }
  if (ffmpegProcess && ffmpegProcess.stdin.writable) {
    ffmpegProcess.stdin.write(payload);
  }
}

function processSocketBuffer() {
  while (true) {
    if (socketRecvBuffer.length < HEADER_SIZE) return;
    const length = socketRecvBuffer.readUInt32BE(0);
    const width = socketRecvBuffer.readUInt32BE(4);
    const height = socketRecvBuffer.readUInt32BE(8);
    const total = HEADER_SIZE + length;
    if (socketRecvBuffer.length < total) return;

    const payload = socketRecvBuffer.subarray(HEADER_SIZE, total);
    socketRecvBuffer = socketRecvBuffer.subarray(total);
    handleSocketFrame(width, height, payload);
  }
}

let totalBytesReceived = 0;

function connectSocket() {
  if (socket) return;
  log(`connecting to 127.0.0.1:${LOCAL_PORT} (tunnel to device port ${REMOTE_PORT})...`);
  socket = net.createConnection({ port: LOCAL_PORT, host: '127.0.0.1' });

  socket.on('connect', () => {
    log('socket CONNECTED to tunnel. Waiting for frames from the phone extension...');
    totalBytesReceived = 0;
    sendStatus('device-connected-waiting-broadcast');
  });

  socket.on('data', (chunk) => {
    if (totalBytesReceived === 0) {
      log(`first bytes received from phone: ${chunk.length} bytes. Header parse follows.`);
    }
    totalBytesReceived += chunk.length;
    socketRecvBuffer = Buffer.concat([socketRecvBuffer, chunk]);
    processSocketBuffer();
  });

  const retry = (reason) => {
    log(`socket closed/error (${reason}). Bytes received this session: ${totalBytesReceived}. Retrying in 1.5s.`);
    socket = null;
    socketRecvBuffer = Buffer.alloc(0);
    currentSourceSize = null;
    stopFfmpeg();
    if (deviceConnected && !reconnectTimer) {
      reconnectTimer = setTimeout(() => {
        reconnectTimer = null;
        connectSocket();
      }, 1500);
    }
  };
  socket.on('error', (err) => retry(`error: ${err.message}`));
  socket.on('close', () => retry('close'));
}

function startIproxy() {
  if (iproxyProcess) return;
  log(`spawning iproxy ${LOCAL_PORT} ${REMOTE_PORT}`);
  iproxyProcess = spawn(IPROXY_PATH, [String(LOCAL_PORT), String(REMOTE_PORT)]);
  if (iproxyProcess.stdout) iproxyProcess.stdout.on('data', (d) => log(`[iproxy] ${d.toString().trim()}`));
  if (iproxyProcess.stderr) iproxyProcess.stderr.on('data', (d) => log(`[iproxy stderr] ${d.toString().trim()}`));
  iproxyProcess.on('error', (err) => {
    console.error('iproxy failed to start:', err.message);
  });
  iproxyProcess.on('exit', () => {
    iproxyProcess = null;
  });
  connectSocket();
}

function stopIproxy() {
  if (iproxyProcess) {
    iproxyProcess.kill();
    iproxyProcess = null;
  }
  if (socket) {
    socket.destroy();
    socket = null;
  }
  if (reconnectTimer) {
    clearTimeout(reconnectTimer);
    reconnectTimer = null;
  }
  stopFfmpeg();
  currentSourceSize = null;
  if (isFullScreen) {
    isFullScreen = false;
    win.setFullScreen(false);
  }
}

function pollDevice() {
  execFile(IDEVICE_ID_PATH, ['-l'], (err, stdout) => {
    const udids = (stdout || '').split('\n').map((s) => s.trim()).filter(Boolean);
    const nowConnected = udids.length > 0;

    if (nowConnected && !deviceConnected) {
      deviceConnected = true;
      log(`device detected over USB: ${udids[0]}`);
      sendStatus('device-connected-waiting-broadcast');
      startIproxy();
    } else if (!nowConnected && deviceConnected) {
      deviceConnected = false;
      log('device disconnected');
      sendStatus('no-device');
      stopIproxy();
    }

    setTimeout(pollDevice, 2000);
  });
}

app.whenReady().then(() => {
  createWindow();
  sendStatus('no-device');
  pollDevice();
});

app.on('window-all-closed', () => {
  stopIproxy();
  app.quit();
});
