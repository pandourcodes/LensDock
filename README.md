# LensDock USB

Use an Android phone as a video source in OBS Studio on Windows. Switch between front and rear cameras, remove a green backdrop, and adjust the look directly in OBS. The phone preview stays unfiltered. Video travels over an authorized USB debugging connection. There is no hosted service, microphone stream or watermark.

## Start from a fresh checkout

Use Windows x64, PowerShell 7.4 or newer, Node.js 24, and OBS Studio 32 with LuaJIT. The build uses Node built-ins and .NET. There is no npm install or Android SDK build step.

~~~powershell
git clone https://github.com/pandourcodes/LensDock.git
cd LensDock
pwsh -NoProfile -File ./build.ps1
pwsh -NoProfile -File ./test/check.ps1
~~~

The first command after cloning builds and checks LensDockUSB.apk. The receiver test uses the OBS DLLs under C:\Program Files\obs-studio\bin\64bit and local test port 47839. Run tests in a fresh PowerShell process.

**Existing install?** Before building on a replacement PC, restore your own matching build/private.pk8 and build/signing.der from a secure backup if you want to update the installed app in place. A fresh build generates a different signing identity when both files are absent. Never commit either file. Without that backup, a differently signed build requires uninstalling the previous app first, which clears its app data. Changes to the Lua source alone need no new APK.

## Connect

1. Put Android platform-tools in the default Windows SDK location under %LOCALAPPDATA%\Android\Sdk\platform-tools. The script can also use the ADB copy bundled with an existing DroidCam OBS installation. Only authorize a computer you trust.
2. In OBS open Tools > Scripts, click + and load LensDock.lua from a permanent folder. Keep the APK next to it for USB copying.
3. Add **LensDock USB Camera** under Sources. Use **Add Existing** when reusing it in other scenes. Only one receiver can own the port. Load the script separately in each new scene collection.
4. Connect one authorized Android phone over a data cable. In source Properties click **Copy APK to phone Downloads**. Install the APK on the phone and close other camera apps.
5. Click **Connect USB**. Open LensDock USB, tap Start, grant camera access and tap again if prompted. Keep it in the foreground. Use **Check video status** in OBS to check the current received resolution. Use a separate mic for audio.
6. Tap Stop on the phone when finished. Remove USB forwarding clears the port mapping. Reconnect with Connect USB after unplugging the phone.

## Picture setup

- Start in landscape. For a vertical mount rotate the OBS scene item 90 degrees, then fit it to the canvas. Mirror and 180-degree rotation are available in Properties.
- Place a background below the camera and enable Green screen. Try Green removal 55 and Green spill reduction 85. Reduce removal if hair disappears. Avoid stacking a second Color Key or Chroma Key on the same image.
- Soft light, Black & white, Golden hour and Cool contrast run after the key. Original with smoothing at zero disables portrait processing. Smoothing uses color and edge differences, so warm objects can also soften.
- For calls, check the preview for any display capture before starting OBS Virtual Camera. For streaming, size the camera over a separate display source.

## Troubleshooting

| Symptom | Check |
| --- | --- |
| USB ready but blank preview | Click Check video status. Keep the app open and the source visible. Check for another receiver on port 47838. |
| Device offline | Reconnect the data cable, unlock the phone and confirm that the correct computer is authorized. |
| No LensDock source | Check Tools > Scripts > Script Log, OBS version, script path and the current scene collection. |
| Only the background appears | Temporarily disable Green screen to distinguish a missing frame from excessive keying. |

## Development

Read [AGENTS.md](AGENTS.md) for the file map, protocol and verification checklist. This personal build uses the legacy Android camera API and a custom DEX writer. It requests 1280 x 720 and falls back to the device preview mode. Phone compatibility and actual frame rate vary. Personal OBS collections, backgrounds and signing keys are deliberately excluded.
