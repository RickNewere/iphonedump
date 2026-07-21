# IphoneDump

Mirrors an iPhone's screen onto a Windows PC over the Lightning cable. When the phone is rotated to landscape, the Windows window automatically goes fullscreen.

## How it works

1. An iOS Broadcast Upload Extension (`ios/`) captures the whole device screen with ReplayKit, encodes it to H.264, and serves it over a local TCP socket.
2. A Windows Electron app (`windows-app/`) tunnels that socket over the USB cable (via `iproxy`, the same mechanism Xcode uses for wired debugging), decodes the video with `ffmpeg`, and renders it to a canvas that goes fullscreen on landscape.

There is no Mac involved: the iOS app is built by GitHub Actions and signed for free with a free Apple ID from the PC.

## One-time setup

### On the PC
1. Install **Apple Devices** (free, Microsoft Store) so Windows has the Apple USB driver.
2. `iproxy.exe`, `idevice_id.exe`, and `ffmpeg.exe` (plus their DLLs) go in `windows-app/bin/` — see [windows-app/bin/README.md](windows-app/bin/README.md) for exact sources.
3. `cd windows-app && npm install`

### Building and installing the iPhone app
1. Push to this repo (or run the workflow manually) to trigger `.github/workflows/build-ipa.yml`. It builds an unsigned `.ipa` on a macOS GitHub Actions runner and uploads it as an artifact.
2. Install **iloader** ([github.com/nab138/iloader](https://github.com/nab138/iloader)) on the **PC** — it stays on the PC, it is not installed on the phone.
3. Plug in the iPhone (unlocked, trust the computer if prompted), open iloader, sign in with your free Apple ID, and install the `.ipa`. Only our app gets installed on the phone.
4. On the phone: Settings → General → VPN & Device Management → trust the developer profile.

Note: on iOS 26 the broadcast extension must be signed by iloader (which uses the SideStore/AltStore signer). Sideloadly's signature is rejected by iOS 26 and the extension is killed at launch (CODESIGNING / Invalid Page), so iloader is required here.

Free Apple ID signatures expire after 7 days: to refresh, replug the cable and reinstall with iloader. This is Apple's limit; the only way to avoid it is a paid Apple Developer account.

## Running it

1. Start the app: double-click **`Avvia IphoneDump.vbs`** in `windows-app/` (or run `cd windows-app && npm start`).
2. Plug in the Lightning cable.
3. On the iPhone, open the IphoneDump app and tap the blue "Avvia streaming" button, choosing "IphoneDump Mirror".
4. The PC window shows the phone screen and reshapes to the phone's aspect ratio; landscape switches to fullscreen automatically.

### Fullscreen controls (PC window)
- Double-click, or press **F**, to toggle fullscreen at any time.
- Press **Esc** to leave fullscreen.
- Landscape orientation goes fullscreen automatically.

## Known limitations (MVP)

- Video is downscaled to a max dimension of 960px on the PC side for performance; see `MAX_DIMENSION` in `windows-app/main.js` if you want to tune quality vs. latency.
- Free Apple ID signing means the app must be reinstalled every 7 days with iloader on the PC. A paid Apple Developer account removes the 7-day limit entirely if you ever want that.
- Only one PC viewer at a time is supported.
