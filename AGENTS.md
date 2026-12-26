# LensDock maintainer notes

Keep the Android sender and OBS receiver compatible. Preserve the source ID lensdock_usb_v1 and the Android package dev.lensdock.usb. Keep the camera foreground-only, start on a user tap and release on pause. Never store captured frames or add network listeners outside loopback.

## File map

- build/activity.js defines Android lifecycle, camera selection, NV21 preview, JPEG compression and the single-worker socket sender. This is JavaScript that generates Dalvik instructions at build time.
- build/dex.js assembles the activity. Update the instruction width and branch checks in test/verify.js when introducing new opcodes.
- build/manifest.js writes the binary Android manifest. Bump versionCode and versionName for Android releases.
- build/package.js writes ZIP entries and APK v2 signing data. build.ps1 manages local signing and runs the package verifier.
- LensDock.lua registers the OBS source, controls ADB, receives frames, decodes with Windows GDI+ and renders a GPU effect. Keep the key before color grading.
- test/check.ps1 loads OBS LuaJIT with a small OBS stub, generates a synthetic JPEG and tests TCP handling. It does not render the shader or operate a physical camera.

## Wire format

ADB reverse connects phone loopback TCP 47838 to the PC loopback listener. One orientation byte (0 or 1 for 180 degrees), then three unsigned big-endian length bytes, then exactly that many JPEG bytes. Accept 32 through 2097152 bytes. Limit decoded dimensions to 4096 per side. Prefer the newest complete frame and drop disconnected or stale clients. There is no authentication inside the local protocol. Use a trusted PC and phone.

## Before committing

1. Run the two PowerShell commands in README.md from a clean checkout. Keep credentials, keys, APKs and personal scene exports out of Git.
2. For receiver changes, reload the script in an idle OBS session and inspect the script log. Verify connection, disconnect, reconnect, real video, green edges, filters and orientation.
3. For sender changes, also install on an Android test phone. Confirm both lenses, permission denial, stop, pause and resume. Package checks alone cannot confirm Android runtime behavior.
4. Keep OBS profiles and user scene collections outside this repo. Back them up separately before personal configuration work. Never overwrite an active recording setup.
