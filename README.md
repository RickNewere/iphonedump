# IphoneDump

Mirrors an iPhone's screen onto a Windows PC over the Lightning cable. When the phone is rotated to landscape, the Windows window automatically goes fullscreen.

## How it works

1. An iOS Broadcast Upload Extension (`ios/`) captures the whole device screen with ReplayKit, encodes it to H.264, and serves it over a local TCP socket.
2. A Windows Electron app (`windows-app/`) tunnels that socket over the USB cable (via `iproxy`, the same mechanism Xcode uses for wired debugging), decodes the video with `ffmpeg`, and renders it to a canvas that goes fullscreen on landscape.

There is no Mac involved: the iOS app is built by GitHub Actions and signed for free with SideStore.

## One-time setup

### On the PC
1. Install **Apple Devices** (free, Microsoft Store) so Windows has the Apple USB driver.
2. Download `iproxy.exe`, `idevice_id.exe`, and `ffmpeg.exe` and place them in `windows-app/bin/` — see [windows-app/bin/README.md](windows-app/bin/README.md) for exact sources.
3. `cd windows-app && npm install`

### Building and installing the iPhone app
1. Push to this repo (or run the workflow manually) to trigger `.github/workflows/build-ipa.yml`. It builds an unsigned `.ipa` on a macOS GitHub Actions runner and uploads it as an artifact.
2. Install **SideStore** on the iPhone once (follow [docs.sidestore.io](https://docs.sidestore.io/docs/installation/install)); it signs apps with your free Apple ID and runs entirely on-device.
3. Open the downloaded `.ipa` in SideStore to install it (enter your free Apple ID when asked).
4. SideStore keeps the app alive by re-signing it automatically in the background over its on-device WireGuard VPN, before the 7-day free-signing window expires — no computer needed after the initial install, no AltServer.

## Running it

1. `cd windows-app && npm start`
2. Plug in the Lightning cable.
3. On the iPhone, open the IphoneDump app and tap the broadcast button, choosing "IphoneDump Mirror".
4. The PC window shows the phone screen; rotating the phone to landscape switches the PC window to fullscreen automatically.

## Known limitations (MVP)

- Video is downscaled to a max dimension of 960px on the PC side for performance; see `MAX_DIMENSION` in `windows-app/main.js` if you want to tune quality vs. latency.
- Free Apple ID signing means the app must be re-signed every 7 days; SideStore does this automatically on-device (keep its WireGuard VPN enabled). A paid Apple Developer account removes the 7-day limit entirely if you ever want that.
- Only one PC viewer at a time is supported.
