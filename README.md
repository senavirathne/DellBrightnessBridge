<p align="center">
  <img src="docs/images/hero.svg" alt="DellBrightnessBridge: the lightweight way to make your Dell monitor follow your MacBook's automatic brightness" width="100%">
</p>

<h3 align="center">Your Dell follows your MacBook's auto-brightness. That's all it does.</h3>

<p align="center">
  About 100 KB to download. No window, no menu bar icon, nothing to configure.<br>
  It sleeps in the background and wakes only when your MacBook's brightness changes.
</p>

<p align="center">
  <a href="https://github.com/senavirathne/DellBrightnessBridge/releases/download/v1.0.0/DellBrightnessBridge.tar.gz"><img src="docs/images/download-button.svg" alt="Download DellBrightnessBridge for Mac" width="300"></a>
  <a href="https://github.com/senavirathne/DellBrightnessBridge/releases/download/v1.1.0-beta.1/DellBrightnessBridge-Windows.zip"><img src="docs/images/download-button-windows.svg" alt="Download the DellBrightnessBridge beta for Windows" width="366"></a>
</p>

<p align="center">
  <sub>Free · Version 1.0.0 · macOS 12 or later · Intel and Apple silicon · <a href="https://github.com/senavirathne/DellBrightnessBridge/releases/latest">All releases</a></sub><br>
  <sub>Windows beta 1.1.0-beta.1 · Windows 10 or 11, 64-bit · not yet tested on a real device · <a href="WINDOWS.md">Windows install steps</a></sub>
</p>

<p align="center">
  <a href="#install-in-5-steps">Install</a> · <a href="WINDOWS.md">Windows</a> · <a href="#questions">Questions</a> · <a href="#need-help">Need help?</a>
</p>

## Sound familiar?

Your MacBook dims and brightens its screen as the light in the room changes. Your Dell monitor doesn't. In the evening it glares next to your dimmed laptop, and on a sunny afternoon it looks washed out. So you reach for the monitor's buttons, again and again.

**DellBrightnessBridge fixes that.** When macOS adjusts your MacBook's brightness, your Dell follows, all day long.

<p align="center">
  <img src="docs/images/day-night.svg" alt="Left: a sunny afternoon with both screens bright. Right: a late evening with both screens dimmed." width="100%">
</p>

## How it works

<p align="center">
  <img src="docs/images/how-it-works.svg" alt="Four steps: the room changes, macOS adjusts the MacBook, the bridge works out the Dell's level, and the Dell follows through the display cable" width="100%">
</p>

It doesn't invent its own brightness rules. It copies what macOS already decides for your MacBook, so both screens change together.

## Your brightness keys stay yours

<p align="center">
  <img src="docs/images/keys-vs-auto.svg" alt="Left: pressing a brightness key changes only the MacBook. Right: when the room gets darker, both screens dim together." width="100%">
</p>

With the recommended setup, the brightness keys and slider change only your MacBook. When the light in the room changes, both screens follow macOS's automatic brightness.

It tells the two apart by speed: your own changes jump in big steps, while automatic ones fade gently. A very slow drag of the slider can look automatic and reach the Dell.

<details>
<summary><b>Want your brightness keys to change the Dell too?</b></summary>

After installing, paste these two lines into Terminal and press **Return**:

```bash
cd ~/Downloads/DellBrightnessBridge
./install.sh
```

To go back, use `./install.sh --ignore-manual` instead. Each run replaces all previous settings, so include your brightness setting too, for example `./install.sh --curve 0:0,0.5:15,1:80`.

</details>

## Lightweight and simple

It does one job, so it stays small.

- 🍃 **Light.** About 100 KB to download and under 400 KB on your Mac. It sleeps until the brightness changes, so it uses next to no processing power.
- 👻 **Invisible.** No window, no menu bar icon, no Dock icon. It starts by itself when you log in.
- ☀️ **Nothing to configure.** It follows Apple's own auto-brightness, so there's no second set of rules to tune. One optional setting adjusts the Dell if it looks brighter or dimmer than your MacBook.
- 🧹 **Easy to add and remove.** It installs two files in your home folder and needs no admin password. One paste in Terminal removes both.
- 🖥️ **No Dell software needed.** It talks to the monitor through the display cable, using the monitor's built-in control channel (DDC/CI).
- 🛡️ **Gentle on your monitor.** It skips repeated values and limits how often it changes the monitor's settings.
- 💻 **One download for Intel and Apple silicon Macs** running macOS 12 or later.
- 💚 **Free and open source.** About 540 lines of Swift with no third-party libraries, so anyone can read every line.

## What you need

- A **MacBook** with its lid open. Its light sensor and screen lead the way.
- **macOS 12 Monterey or newer**, on an Intel or Apple silicon Mac.
- A **Dell monitor** connected **straight to the Mac** with a USB-C or DisplayPort cable. Docks and adapters that use DisplayLink don't work, and neither does the HDMI port on M1-generation MacBook Pros.

> [!NOTE]
> Tested with a Dell UltraSharp U2723QE on an Intel MacBook Pro only. Apple silicon Macs and the [Windows beta](WINDOWS.md) are supported in the code but not yet tested on real devices. iMacs and other monitors with DDC/CI may work too, but haven't been tested. Tried another setup? [Tell us how it went](https://github.com/senavirathne/DellBrightnessBridge/issues).

## Install in 5 steps

It takes about three minutes. One step uses Terminal, but you only copy and paste.

### 1. Download

**[Download DellBrightnessBridge (version 1.0.0)](https://github.com/senavirathne/DellBrightnessBridge/releases/download/v1.0.0/DellBrightnessBridge.tar.gz)**. It's free. Your Mac saves **DellBrightnessBridge.tar.gz** in your **Downloads** folder. Some browsers unpack it into a **DellBrightnessBridge** folder for you; that's fine too.

### 2. Check your Dell's settings

<p align="center">
  <img src="docs/images/monitor-menu.svg" alt="The monitor's on-screen menu with Others selected and DDC/CI set to On" width="100%">
</p>

- In the monitor's menu, open **Others** and make sure **DDC/CI** is **On**. This lets your Mac change the monitor's brightness.
- Using Dell's own app, **Dell Display and Peripheral Manager**? Quit it, or turn off its brightness schedule, automatic brightness and sync. Otherwise the two keep overriding each other.

### 3. Turn on auto-brightness on your MacBook

Open **System Settings → Displays** and turn on **Automatically adjust brightness**. On macOS 12, it's in **System Preferences → Displays**.

### 4. Install with Terminal

1. Open **Terminal**: press **Command + Space**, type **Terminal**, and press **Return**.
2. Copy the five lines below (use the copy button at the top right of the box), paste them into Terminal, and press **Return**.

   ```bash
   cd ~/Downloads
   tar -xzf DellBrightnessBridge.tar.gz
   cd DellBrightnessBridge
   xattr -cr .
   ./install.sh --ignore-manual
   ```

3. When you see **Installed.**, you're done. 🎉

<p align="center">
  <img src="docs/images/terminal.svg" alt="A Terminal window after pasting the five lines. The last line says: Installed. dellbrightnessd is running now and will start at every login." width="100%">
</p>

- See **Error opening archive**? Your browser already unpacked the download, so that line wasn't needed. The other lines still work.
- macOS may show a **Background Items Added** notification. That's DellBrightnessBridge registering to start at login.

> [!IMPORTANT]
> The `xattr -cr .` line tells macOS the downloaded files are OK to run. Only do this with a download you trust, straight from this page.

<details>
<summary><b>What do these five lines do?</b></summary>

1. `cd ~/Downloads` opens your Downloads folder.
2. `tar -xzf DellBrightnessBridge.tar.gz` unpacks the download.
3. `cd DellBrightnessBridge` opens the unpacked folder.
4. `xattr -cr .` removes the "downloaded from the internet" flag, so macOS lets the files run.
5. `./install.sh --ignore-manual` installs the background service. `--ignore-manual` keeps your own brightness changes on the MacBook, as recommended.

The installer copies one program into a hidden folder in your home folder and asks macOS to start it at every login. It doesn't need your password.

</details>

> [!TIP]
> Keep the **DellBrightnessBridge** folder in Downloads. You'll use it to change settings or uninstall. Deleted it? Just download it again.

### 5. Watch it work

Cover the top edge of your MacBook's screen, around the camera, with your hand for 10 to 20 seconds. Your MacBook dims, and your Dell dims with it. Take your hand away and both brighten again.

## Make the Dell brighter or dimmer

<p align="center">
  <img src="docs/images/brightness-presets.svg" alt="Chart of three settings: same as your MacBook, dimmer Dell (never above 80 percent), and never fully dark" width="100%">
</p>

By default, both screens show the same brightness percentage. Screens differ, so your Dell may look brighter or dimmer than your MacBook. Pick a setting, paste its two lines into Terminal and press **Return**.

**Dimmer Dell** (never above 80%)

```bash
cd ~/Downloads/DellBrightnessBridge
./install.sh --curve 0:0,0.5:15,1:80 --ignore-manual
```

**Never fully dark**

```bash
cd ~/Downloads/DellBrightnessBridge
./install.sh --curve 0:5,0.3:10,0.6:40,1:100 --ignore-manual
```

**Same as your MacBook** (the default)

```bash
cd ~/Downloads/DellBrightnessBridge
./install.sh --ignore-manual
```

Each run replaces the previous setting, so try them until both screens look alike.

<details>
<summary><b>Make your own setting</b></summary>

A setting is a list of `MacBook:Dell` pairs, separated by commas, with no spaces. The MacBook number goes from 0 (darkest) to 1 (brightest), and the Dell number is the Dell's brightness from 0 to 100. For example, `0:0,0.5:15,1:80` gives the Dell 0% when the MacBook is darkest, 15% at half brightness and 80% at full.

To find yours, set your MacBook to dim, medium and bright. Each time, adjust the Dell with its own buttons until both screens look alike, and note the pair.

</details>

## Questions

<details>
<summary><b>Is it safe?</b></summary>

It runs as your own user: no admin password, no system extension and no change to macOS security settings. It only reads and sets the monitor's brightness. As with any app that controls a monitor this way, on Intel Macs a faulty graphics driver could in rare cases restart the Mac; DellBrightnessBridge waits between requests to prevent that, and nothing would be permanently harmed. The [advanced guide](ADVANCED.md#safety) has the details.

</details>

<details>
<summary><b>Will it slow down my Mac?</b></summary>

No. It sleeps until macOS reports a brightness change, updates the Dell, and goes back to sleep. It has no window or menu bar icon to draw, and nothing runs on a timer while it waits.

</details>

<details>
<summary><b>Do I need Dell Display and Peripheral Manager?</b></summary>

No. If you keep it for other features, turn off its brightness schedule, automatic brightness and sync, or the two will keep overriding each other.

</details>

<details>
<summary><b>What happens when I close the lid?</b></summary>

The Dell keeps its last brightness. Open the lid and it follows again.

</details>

<details>
<summary><b>Does it work with my monitor, my Apple silicon Mac or Windows?</b></summary>

It has been tested with a Dell UltraSharp U2723QE on an Intel MacBook Pro only. Apple silicon support and the [Windows beta](WINDOWS.md) are built in but not yet tested on real devices. iMacs and other monitors with DDC/CI may work too. If you try one, please [share how it went](https://github.com/senavirathne/DellBrightnessBridge/issues).

</details>

<details>
<summary><b>How is it different from apps like MonitorControl or Lunar?</b></summary>

Those are menu bar apps with many display controls, and both can sync brightness too. Choose one of them if you want those controls. Choose DellBrightnessBridge if you want only this one job, with as little as possible on your Mac: no interface and nothing to configure. The [advanced guide](ADVANCED.md#alternatives-considered) compares the options.

</details>

<details>
<summary><b>How do I check that it's running?</b></summary>

Paste this into Terminal and press **Return**:

```bash
launchctl print gui/$(id -u)/com.local.dellbrightnessd | grep state
```

It should say `state = running`.

</details>

<details>
<summary><b>How do I update to a new version?</b></summary>

Download the new version and paste the five lines from [step 4](#4-install-with-terminal) again. The new version replaces the old one.

</details>

<details>
<summary><b>Is it really free?</b></summary>

Yes. It's free and open source under the MIT License, with no account and no ads.

</details>

## Need help?

| Problem | Try this |
| --- | --- |
| The Dell doesn't follow | Check that DDC/CI is **On** ([step 2](#2-check-your-dells-settings)), that Dell's app is closed or its brightness features are off, that the cable goes straight to the Mac, and that **Automatically adjust brightness** is on ([step 3](#3-turn-on-auto-brightness-on-your-macbook)). Then paste the install lines from [step 4](#4-install-with-terminal) again. |
| It stopped working after a restart | On macOS 13 or later, open **System Settings → General → Login Items** and turn on its entry under **Allow in the Background**. |
| macOS blocks it or says it can't be opened | Paste the install lines from [step 4](#4-install-with-terminal) again. The `xattr -cr .` line clears the download flag. |
| The Dell changes brightness by itself | Another app is changing it too, most likely Dell Display and Peripheral Manager. |
| A change you made reached the Dell | A slow slider drag looks automatic. Drag faster, or use the brightness keys. |
| **Error opening archive** during install | Your browser already unpacked the download. You can ignore it. |
| Something else | See the [advanced troubleshooting table](ADVANCED.md#troubleshooting), or [ask in Issues](https://github.com/senavirathne/DellBrightnessBridge/issues). |

## Uninstall

Paste these two lines into Terminal and press **Return**:

```bash
cd ~/Downloads/DellBrightnessBridge
./uninstall.sh
```

When you see **Uninstalled.**, it's gone. Your Dell keeps its current brightness.

<details>
<summary><b>Deleted the DellBrightnessBridge folder?</b></summary>

Paste these two lines instead:

```bash
launchctl bootout gui/$(id -u)/com.local.dellbrightnessd
rm ~/Library/LaunchAgents/com.local.dellbrightnessd.plist ~/.local/bin/dellbrightnessd
```

</details>

<br>

<h2 align="center">Stop reaching for the monitor buttons</h2>

<p align="center">
  <a href="https://github.com/senavirathne/DellBrightnessBridge/releases/download/v1.0.0/DellBrightnessBridge.tar.gz"><img src="docs/images/download-button.svg" alt="Download DellBrightnessBridge for Mac" width="300"></a>
  <a href="https://github.com/senavirathne/DellBrightnessBridge/releases/download/v1.1.0-beta.1/DellBrightnessBridge-Windows.zip"><img src="docs/images/download-button-windows.svg" alt="Download the DellBrightnessBridge beta for Windows" width="366"></a>
</p>

<p align="center">
  <sub>The Windows version is a beta, not yet tested on a real device: see the <a href="WINDOWS.md">Windows page</a> before installing.</sub>
</p>

<p align="center">
  Free, about 100 KB, and gone with one paste if it's not for you.<br>
  If it saves you a few trips to the monitor buttons,<br>give it a ⭐ on GitHub and share it with a colleague who has the same setup.
</p>

---

<p align="center">
  <sub>Curious how it's built, or want to change it? See the <a href="ADVANCED.md">advanced guide</a>.<br>
  Open source under the <a href="LICENSE">MIT License</a> (<a href="THIRD_PARTY_NOTICES.md">third-party notices</a>). DellBrightnessBridge is not affiliated with Dell, Apple or Microsoft.<br>
  Dell, UltraSharp, Apple, MacBook, macOS and Windows are trademarks of their owners.</sub>
</p>

<p align="center"><b>Your Dell, in step with your MacBook.</b></p>
