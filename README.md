<p align="center">
  <img src="docs/images/hero.svg" alt="A MacBook and a Dell monitor at the same brightness, linked by an arrow labelled DDC/CI" width="100%">
</p>

<h1 align="center">DellBrightnessBridge</h1>

<p align="center">
  Your Dell monitor follows your MacBook's automatic brightness.<br>
  Bright when the sun is out. Dim in the evening. No buttons to press.
</p>

<p align="center">
  <a href="https://github.com/senavirathne/DellBrightnessBridge/releases/download/v1.0.0/DellBrightnessBridge.tar.gz"><img src="https://img.shields.io/badge/Download%20for%20macOS-v1.0.0-2563eb?style=for-the-badge&amp;logo=apple&amp;logoColor=white" alt="Download for macOS v1.0.0"></a>
</p>

<p align="center">
  <a href="https://github.com/senavirathne/DellBrightnessBridge/releases/latest">Latest release</a>
  &nbsp;·&nbsp;
  <a href="#install-in-5-steps">Install</a>
  &nbsp;·&nbsp;
  <a href="ADVANCED.md">How it works</a>
</p>

<p align="center">
  <a href="https://github.com/senavirathne/DellBrightnessBridge/actions/workflows/build-service.yml"><img src="https://github.com/senavirathne/DellBrightnessBridge/actions/workflows/build-service.yml/badge.svg" alt="Build"></a>
  <img src="https://img.shields.io/badge/macOS-12%2B-111827" alt="macOS 12 or later">
  <img src="https://img.shields.io/badge/Intel%20%2B%20Apple%20silicon-universal-111827" alt="Intel and Apple silicon">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-2563eb" alt="MIT license"></a>
</p>

---

## The problem

Your MacBook dims and brightens its screen as the light in the room changes. Your Dell monitor doesn't. In the evening it glares next to a dimmed laptop, and on a sunny afternoon it looks washed out. So you reach for the monitor's buttons, several times a day.

## The fix

DellBrightnessBridge runs in the background and copies automatic brightness changes from your MacBook to your Dell. With the recommended installation, manual brightness changes stay on your MacBook, while macOS auto-brightness adjusts both displays.

<p align="center">
  <img src="docs/images/day-night.svg" alt="Left: a sunny afternoon with both screens bright. Right: a late evening with both screens dimmed." width="100%">
</p>

## Why you'll like it

- **It uses Apple's own auto-brightness.** Your Dell changes when your MacBook does, so there's no second algorithm to tune.
- **You won't see it.** No window, no menu bar icon, no Dock icon. It starts at login by itself.
- **It's light.** It sleeps until the brightness changes, so it uses next to no CPU while idle.
- **Your call on manual changes.** The recommended setup keeps your brightness keys and slider changes on the MacBook alone. You can optionally synchronize manual changes too.
- **It's careful with your monitor.** It skips repeated values and limits how often it writes to the monitor's settings.
- **No Dell software needed.** It talks to the monitor directly over DDC/CI, the standard channel for adjusting a monitor from a computer.
- **One download for Intel and Apple silicon Macs**, running macOS 12 or later.
- **Free and open source** under the MIT license. You can read every line before you run it.

## How it works

<p align="center">
  <img src="docs/images/how-it-works.svg" alt="Four steps: the room changes, macOS adjusts the MacBook, the bridge converts the level, the Dell follows over DDC/CI" width="100%">
</p>

## Install in 5 steps

1. **Download** [DellBrightnessBridge.tar.gz (v1.0.0)](https://github.com/senavirathne/DellBrightnessBridge/releases/download/v1.0.0/DellBrightnessBridge.tar.gz), or download from the [latest release](https://github.com/senavirathne/DellBrightnessBridge/releases/latest).
2. **Prepare the monitor.** Turn on DDC/CI in the Dell's on-screen menu. If Dell Display and Peripheral Manager (DDPM) is running, quit it.
3. **Extract the download.** Open Terminal and run the following commands. Skip this step if your browser has already unpacked the archive.

   ```bash
   cd ~/Downloads
   tar -xzf DellBrightnessBridge.tar.gz
   ```

4. **Prepare the downloaded files.** Open the extracted folder in Terminal and clear the extended attributes, including the quarantine attribute macOS may attach to downloaded files. Only do this if you trust the downloaded release.

   ```bash
   cd ~/Downloads/DellBrightnessBridge
   xattr -cr .
   ```

5. **Install.** Run the installer from the same folder with `--ignore-manual` to synchronize automatic brightness changes only.

   ```bash
   ./install.sh --ignore-manual
   ```

Make sure automatic brightness is enabled on your MacBook, then change the ambient lighting and watch the Dell follow as macOS adjusts the built-in display. macOS may show a "Background Items Added" notification: that's DellBrightnessBridge registering to start at login.

## Make the Dell brighter or dimmer

By default the Dell uses the same percentage as your MacBook. Screens differ, so yours may look brighter. To change that, run the installer again from the `DellBrightnessBridge` folder, with a curve:

```bash
./install.sh --curve 0:0,0.5:15,1:80 --ignore-manual
```

Read each pair as `MacBook level:Dell %`, where the MacBook level goes from 0 to 1. This example gives the Dell 15% when the MacBook is at half brightness and 80% at full. Try a few until the two screens look alike; each run replaces the previous setting.

## Keep your own changes on the MacBook

The recommended installation uses `--ignore-manual`, so your brightness keys and slider changes stay on the MacBook, and the Dell keeps following automatic changes from its own level.

If you prefer to synchronize both automatic and manual changes, run the installer without `--ignore-manual`:

```bash
./install.sh
```

To switch back to automatic-only synchronization, run `./install.sh --ignore-manual`. Each run of the installer replaces the previous settings, so give all the options you want together, for example `./install.sh --curve 0:0,0.5:15,1:80 --ignore-manual`.

It recognises your changes by their speed: manual changes jump in big steps, while automatic changes fade in small ones. A very slow slider drag can look automatic and reach the Dell.

## What you need

- A MacBook with its lid open. Its light sensor and screen drive the brightness.
- macOS 12 or later, on an Intel or Apple silicon Mac.
- For automatic changes, **Automatically adjust brightness** turned on in System Settings → Displays (System Preferences on macOS 12). Manual brightness changes are synchronized only if you install without `--ignore-manual`, subject to the detection behavior described above.
- A Dell monitor with DDC/CI turned on. Tested with a Dell UltraSharp U2723QE on an Intel MacBook Pro. Apple silicon support is built in but hasn't been tested on hardware yet, and other monitors that support DDC/CI may work but haven't been tested either.
- A USB-C or DisplayPort cable straight to the Mac. DisplayLink docks and adapters don't pass DDC/CI, and neither does the HDMI port of M1-generation MacBook Pros.

## Questions

**Is it safe?**
It runs as your user account: no admin password, no system extension, no change to macOS security settings. It only reads and sets the monitor's brightness. As with any app that controls a monitor this way, on Intel Macs a faulty graphics driver could in rare cases restart the Mac; the tool waits between requests to prevent that. The [advanced guide](ADVANCED.md#safety) covers the details.

**Will it slow my Mac down?**
No. It waits for macOS to report a brightness change and does nothing in between.

**Do I need Dell Display and Peripheral Manager?**
No. If you keep it for other features, turn off its brightness schedule, automatic brightness and sync, or the two will keep overriding each other.

**What happens when I close the lid?**
The Dell keeps its last brightness. Open the lid and it follows again.

**Can I change the MacBook's brightness without changing the Dell?**
Yes. The recommended installation already uses `--ignore-manual`, as described in [Keep your own changes on the MacBook](#keep-your-own-changes-on-the-macbook).

**How do I check it's running?**
Run `launchctl print gui/$(id -u)/com.local.dellbrightnessd | grep state`. It should say `running`.

**The Dell doesn't follow. What should I check?**
That DDC/CI is on in the Dell's menu, that DDPM is closed, and that the cable goes straight to the Mac. Then run `./install.sh --ignore-manual` again (including any custom curve you previously configured). The [troubleshooting table](ADVANCED.md#troubleshooting) lists more causes.

## Uninstall

From the folder you installed from:

```bash
./uninstall.sh
```

This stops the background service and removes the files the installer added. The Dell keeps its current brightness. If you've deleted that folder, the [advanced guide](ADVANCED.md#install-check-stop-and-uninstall) shows how to uninstall by hand.

## Spread the word

If DellBrightnessBridge saves you a few trips to the monitor buttons, star the repository so other Mac and Dell users can find it, and share it with a colleague who has the same setup. Bug reports and ideas are welcome in [Issues](https://github.com/senavirathne/DellBrightnessBridge/issues).

## For advanced users

How it's built, what the hardware tests showed, how to change settings in code, and how to build your own copy: [ADVANCED.md](ADVANCED.md).

## License

MIT. See [LICENSE](LICENSE) and [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

DellBrightnessBridge is not affiliated with Dell or Apple. Dell, UltraSharp, Apple, MacBook and macOS are trademarks of their owners.
