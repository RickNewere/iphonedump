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
- CI (`.github/workflows/build-ipa.yml`) runs `xcodegen generate` then `xcodebuild ... CODE_SIGNING_ALLOWED=NO` on `macos-latest`. Before zipping, a step runs `codesign --remove-signature` on the `.appex`, its frameworks, and the `.app` so the installer re-signs from a fully unsigned state, then zips the `.app` into an `.ipa` artifact. No Apple account is ever touched in CI.
- **Signing/install: use iloader on the PC (free Apple ID), NOT Sideloadly.** This is a hard-won result on iOS 26.5.2: Sideloadly installs and runs the container app fine, but its re-signature of the *broadcast extension* is rejected by iOS 26 and the extension is killed at launch before any code runs (`termination CODESIGNING / Invalid Page`, `EXC_BAD_ACCESS / KERN_PROTECTION_FAILURE`, page-hash mismatch on the extension's own code pages). Stripping signatures in CI did not fix it. **iloader** (github.com/nab138/iloader, uses the SideStore/AltStore signer) signs the multi-component bundle correctly and the extension launches — confirmed streaming end-to-end. iloader is a PC-side sideloader (only our app lands on the phone). SideStore/AltStore proper (on-device app + VPN) also work but were unnecessary once iloader alone signed and installed the IPA. Free signature still expires after 7 days (reinstall with iloader); a paid Apple Developer account is the only way to remove that. TrollStore is impossible (device iOS 17.0.1+, CoreTrust patched). Do not reimplement Apple's signing/ADI protocol.
- The device is on iOS 17.0.1+, so the fluid-video-without-any-phone-app routes were all dead ends and are intentionally not used: the QuickTime-over-USB hack (danielpaulus/quicktime_video_hack) abandoned Windows support, and pymobiledevice3's DVT screenshot service caps at ~5-15 fps. The ReplayKit broadcast-extension path in this repo is the only way to get real 30-60 fps H.264 on Windows.

### `windows-app/` — Electron app, structured like the sibling `Whispers` project (`main.js`/`preload.js`/`app.js`, `contextIsolation: true`)
- `main.js` polls `idevice_id.exe -l` every 2s to detect the phone over USB. On connect, spawns `iproxy.exe LOCAL_PORT REMOTE_PORT` (`LOCAL_PORT=12780` → `REMOTE_PORT=12777`) to tunnel a TCP port over the cable, then connects a `net` socket to `127.0.0.1:LOCAL_PORT`.
- Incoming bytes are parsed per the wire format above (`processSocketBuffer`). Each payload is written to a spawned `ffmpeg.exe` (`-f h264 -i pipe:0 -vf scale=W:H -f rawvideo -pix_fmt rgba pipe:1`).
- **`W:H` in the scale filter are computed explicitly in JS (`computeScaledSize`, capped at `MAX_DIMENSION=960`) and passed as literal numbers, never `-2` auto-sizing** — this is deliberate: the same numbers are reused to compute the expected raw-frame byte size (`w*h*4`) when parsing ffmpeg's stdout. If ffmpeg were left to auto-compute the output size, the two sides could disagree and frame parsing would silently desync.
- On resolution change (i.e. every phone rotation), the ffmpeg process is killed and respawned with the new scale — accepted as a brief hiccup for MVP simplicity rather than trying to reconfigue a live ffmpeg filter graph.
- Decoded RGBA frames go to the renderer via `webContents.send('frame', ...)` and are painted with `canvas.putImageData` (`app.js`). No `<video>`/MSE pipeline — deliberately avoided because fragmented-mp4 resolution changes mid-stream are unreliable in Chromium's progressive playback.
- Fullscreen/rotation (`main.js`): `updateFullScreen()` auto-fullscreens whenever `width > height` flips; `resizeWindowToAspect()` reshapes the windowed frame to the phone's aspect ratio on each new frame size; and `ipcMain` handlers `toggle-fullscreen`/`exit-fullscreen` back the renderer's double-click / **F** / **Esc** controls (`app.js`). Note: auto-rotation relies on the phone reporting swapped landscape dimensions; if a future test shows it stays portrait on rotation, the extension is delivering an orientation attachment (`RPVideoSampleOrientationKey`) instead and that would need handling on the iOS side.
- Launcher: `Avvia IphoneDump.vbs` starts the app with a double-click (runs `node_modules/electron/dist/electron.exe .` with no console window).
- `windows-app/bin/` holds binaries that are **not** committed (gitignored): `iproxy.exe`, `idevice_id.exe`, `ffmpeg.exe`, plus `idevicesyslog.exe`/`idevicecrashreport.exe` (used for on-device debugging) and their DLLs. See `windows-app/bin/README.md` for sources.
- **USB driver gotcha:** the phone can be perfectly enumerated in Windows yet invisible to usbmux (both iloader/Sideloadly and `idevice_id -l` see nothing) if the "Apple USB Multiplexor" interface got bound to a **libwdi WinUSB** driver (some sideload/Zadig tool does this). Fix: remove that driver (`pnputil /delete-driver <oemNN.inf> /uninstall /force` for the libwdi INF, then replug) so Apple's own driver rebinds. Symptom to recognize: `Get-PnpDevice` shows the multiplexor with service `WinUSB`/provider `libwdi`.

## Known rough edges / next steps
- No MSE/native `<video>` path yet — canvas + raw RGBA is simple but not the most efficient; revisit if CPU/latency becomes a problem.
- `MAX_DIMENSION` (960) is an arbitrary quality/perf tradeoff, tune freely.
- Only single-viewer supported (`FrameServer` drops any previous connection when a new one arrives).
- **Confirmed working end-to-end on real hardware** (iPhone 14-class device, iOS 26.5.2, Windows 11): extension launches under iloader, streams H.264 over the USB tunnel, decodes and renders on the PC. The blocker was never the code — it was Sideloadly's extension signing (see the iloader note above).
