# CLAUDE.md

Guidance for Claude Code when working on this repo.

## What this is

IphoneDump mirrors an iPhone screen to a Windows PC over the Lightning cable, with auto-fullscreen on landscape rotation. It is a from-scratch build (not a third-party mirroring tool), kept fully free: no paid Apple Developer account, no paid Windows-side software.

## Architecture

```
iPhone (ReplayKit broadcast extension) --H.264 over TCP-over-USB (usbmuxd tunnel)--> Windows (Electron)
```

### `ios/` — Xcode project, generated with XcodeGen (`project.yml`), not committed as a raw `.xcodeproj`
- `MirrorApp/` — container app. Its only job is showing `RPSystemBroadcastPickerView` (`BroadcastPickerView.swift`) scoped to `com.rickneware.iphonedump.broadcast`, so the user can start/stop mirroring without going through Control Center.
- `MirrorBroadcast/` — the actual Broadcast Upload Extension (`SampleHandler.swift`, `RPBroadcastSampleHandler` subclass).
  - `H264Encoder.swift` — wraps `VTCompressionSession`. Rebuilds the session whenever frame width/height changes (this is what happens on device rotation — VideoToolbox sessions are fixed-size). Converts VideoToolbox's AVCC (4-byte length prefixed) NAL output to Annex-B (start-code prefixed) because that's what a plain `ffmpeg -f h264` demuxer on the Windows side expects.
  - `FrameServer.swift` — a `NWListener` TCP server on a fixed port (`FrameServer.port = 12777`, must stay in sync with `REMOTE_PORT` in `windows-app/main.js`). One connection at a time. Frame wire format: `[4-byte length][4-byte width][4-byte height][H.264 Annex-B payload]`, all big-endian. Width/height ride along with every frame specifically so the Windows side can detect rotation and resize its decode pipeline without guessing.
- CI (`.github/workflows/build-ipa.yml`) runs `xcodegen generate` then `xcodebuild ... CODE_SIGNING_ALLOWED=NO` on `macos-latest`, and zips the unsigned `.app` into an `.ipa` artifact. No Apple account is ever touched in CI.
- Signing/install happens via **Sideloadly** on the **PC** (free Apple ID). Hard user constraint: nothing may be installed *on the phone* except our own app — so on-device installers (SideStore, AltStore, TrollStore) are all rejected, but PC-side sideloaders are fine because only our app lands on the phone. AltServer was rejected too (PC daemon the user dislikes). Sideloadly is a one-shot PC installer with no on-device companion; the tradeoff is a manual re-run every 7 days when the free signature expires (no auto-refresh, since that would require an agent on the phone). TrollStore was also impossible: device is iOS 17.0.1+ (CoreTrust patched). Do not reimplement Apple's ad-hoc signing/ADI protocol here — that is what a full SideStore/AltServer rewrite would mean, and it is out of scope.
- The device is on iOS 17.0.1+, so the fluid-video-without-any-phone-app routes were all dead ends and are intentionally not used: the QuickTime-over-USB hack (danielpaulus/quicktime_video_hack) abandoned Windows support, and pymobiledevice3's DVT screenshot service caps at ~5-15 fps. The ReplayKit broadcast-extension path in this repo is the only way to get real 30-60 fps H.264 on Windows.

### `windows-app/` — Electron app, structured like the sibling `Whispers` project (`main.js`/`preload.js`/`app.js`, `contextIsolation: true`)
- `main.js` polls `idevice_id.exe -l` every 2s to detect the phone over USB. On connect, spawns `iproxy.exe LOCAL_PORT REMOTE_PORT` (`LOCAL_PORT=12780` → `REMOTE_PORT=12777`) to tunnel a TCP port over the cable, then connects a `net` socket to `127.0.0.1:LOCAL_PORT`.
- Incoming bytes are parsed per the wire format above (`processSocketBuffer`). Each payload is written to a spawned `ffmpeg.exe` (`-f h264 -i pipe:0 -vf scale=W:H -f rawvideo -pix_fmt rgba pipe:1`).
- **`W:H` in the scale filter are computed explicitly in JS (`computeScaledSize`, capped at `MAX_DIMENSION=960`) and passed as literal numbers, never `-2` auto-sizing** — this is deliberate: the same numbers are reused to compute the expected raw-frame byte size (`w*h*4`) when parsing ffmpeg's stdout. If ffmpeg were left to auto-compute the output size, the two sides could disagree and frame parsing would silently desync.
- On resolution change (i.e. every phone rotation), the ffmpeg process is killed and respawned with the new scale — accepted as a brief hiccup for MVP simplicity rather than trying to reconfigue a live ffmpeg filter graph.
- Decoded RGBA frames go to the renderer via `webContents.send('frame', ...)` and are painted with `canvas.putImageData` (`app.js`). No `<video>`/MSE pipeline — deliberately avoided because fragmented-mp4 resolution changes mid-stream are unreliable in Chromium's progressive playback.
- Fullscreen: `updateFullScreen()` in `main.js` calls `win.setFullScreen(landscape)` whenever `width > height` flips, driven by the same per-frame dimensions used for decoding.
- `windows-app/bin/` holds three binaries that are **not** committed (gitignore them): `iproxy.exe`, `idevice_id.exe`, `ffmpeg.exe`. See `windows-app/bin/README.md` for sources.

## Known rough edges / next steps
- No MSE/native `<video>` path yet — canvas + raw RGBA is simple but not the most efficient; revisit if CPU/latency becomes a problem.
- `MAX_DIMENSION` (960) is an arbitrary quality/perf tradeoff, tune freely.
- Only single-viewer supported (`FrameServer` drops any previous connection when a new one arrives).
- Not yet tested end-to-end on real hardware — this was built without access to a Mac, so the iOS side has only been validated by reading the ReplayKit/VideoToolbox APIs carefully, not by running it. Treat the first real device test as the point where bugs will surface (likely candidates: `AD_HOC_CODE_SIGNING_ALLOWED` build flag correctness, App Group / entitlement gaps for the broadcast extension, and `NWListener` reachability once tunneled through `iproxy`).
