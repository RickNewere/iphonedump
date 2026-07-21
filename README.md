# IphoneDump

Mirrors an iPhone's screen onto a Windows PC over the Lightning cable. When the phone is rotated to landscape, the Windows window automatically goes fullscreen.

## How it works

1. An iOS Broadcast Upload Extension (`ios/`) captures the whole device screen with ReplayKit, encodes it to H.264, and serves it over a local TCP socket.
2. A Windows Electron app (`windows-app/`) tunnels that socket over the USB cable (via `iproxy`, the same mechanism Xcode uses for wired debugging), decodes the video with `ffmpeg`, and renders it to a canvas that goes fullscreen on landscape.

There is no Mac involved: the iOS app is built by GitHub Actions and signed for free with AltServer.

## One-time setup

### On the PC
1. Install **Apple Devices** (free, Microsoft Store) so Windows has the Apple USB driver.
2. Install **AltServer** ([altstore.io](https://altstore.io)) and keep it running in the system tray.
3. Download `iproxy.exe`, `idevice_id.exe`, and `ffmpeg.exe` and place them in `windows-app/bin/` — see [windows-app/bin/README.md](windows-app/bin/README.md) for exact sources.
4. `cd windows-app && npm install`

### Building and installing the iPhone app
1. Push to this repo (or run the workflow manually) to trigger `.github/workflows/build-ipa.yml`. It builds an unsigned `.ipa` on a macOS GitHub Actions runner and uploads it as an artifact.
2. Download the artifact, then install it on the iPhone with AltServer (enter your free Apple ID when asked; AltServer handles the ad-hoc signing).
3. AltServer will keep re-signing the app automatically every time the phone is connected via USB and the 7-day free-signing window is about to expire — no manual reinstall needed.

## Running it

1. `cd windows-app && npm start`
2. Plug in the Lightning cable.
3. On the iPhone, open the IphoneDump app and tap the broadcast button, choosing "IphoneDump Mirror".
4. The PC window shows the phone screen; rotating the phone to landscape switches the PC window to fullscreen automatically.

## Known limitations (MVP)

- Video is downscaled to a max dimension of 960px on the PC side for performance; see `MAX_DIMENSION` in `windows-app/main.js` if you want to tune quality vs. latency.
- Free Apple ID signing means the app must be re-signed every 7 days; AltServer does this automatically as long as it's running when the cable is plugged in.
- Only one PC viewer at a time is supported.
