# Required binaries (not committed)

Place these three executables in this folder before running `npm start`:

- `iproxy.exe` and `idevice_id.exe` — from the [libimobiledevice-windows](https://github.com/libimobiledevice-win32/imobiledevice-net) builds (or any libimobiledevice Windows port that ships these two tools). They talk to the usbmuxd-equivalent driver installed by the "Apple Devices" app.
- `ffmpeg.exe` — a static Windows build from [gyan.dev](https://www.gyan.dev/ffmpeg/builds/) (the "essentials" build is enough).

None of these are downloaded automatically; grab them yourself and drop the `.exe` files directly in this folder (`windows-app/bin/`).
