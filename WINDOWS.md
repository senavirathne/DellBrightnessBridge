<p align="center">
  <img src="docs/images/hero-windows.svg" alt="DellBrightnessBridge for Windows, beta: the lightweight way to make your Dell monitor follow your Windows laptop's automatic brightness" width="100%">
</p>

<h3 align="center">Your Dell follows your laptop's auto-brightness. That's all it does.</h3>

<p align="center">
  About 180 KB to download. No window, no tray icon, nothing to configure.<br>
  It sleeps in the background and wakes only when your laptop's brightness changes.
</p>

<p align="center">
  <a href="https://github.com/senavirathne/DellBrightnessBridge/releases/download/v1.1.0-beta.1/DellBrightnessBridge-Windows.zip"><img src="docs/images/download-button-windows.svg" alt="Download the DellBrightnessBridge beta for Windows" width="366"></a>
</p>

<p align="center">
  <sub>Free · Beta 1.1.0-beta.1 · Windows 10 or 11, 64-bit · <a href="https://github.com/senavirathne/DellBrightnessBridge/releases">All releases</a> · <a href="README.md">On a Mac?</a></sub>
</p>

> [!WARNING]
> **This is a beta, not yet tested on a real device.** The Windows version builds and passes its tests on Windows, but nobody has run it on a laptop with a light sensor and a Dell monitor yet. If you try it, please [tell us how it went](https://github.com/senavirathne/DellBrightnessBridge/issues).

<p align="center">
  <a href="#install-in-5-steps">Install</a> · <a href="#questions">Questions</a> · <a href="#need-help">Need help?</a>
</p>

## Sound familiar?

Your laptop dims and brightens its screen as the light in the room changes. Your Dell monitor doesn't. In the evening it glares next to your dimmed laptop, and on a sunny afternoon it looks washed out. So you reach for the monitor's buttons, again and again.

**DellBrightnessBridge fixes that.** When Windows adjusts your laptop's brightness, your Dell follows, all day long.

<p align="center">
  <img src="docs/images/day-night.svg" alt="Left: a sunny afternoon with both screens bright. Right: a late evening with both screens dimmed." width="100%">
</p>

## How it works

<p align="center">
  <img src="docs/images/how-it-works-windows.svg" alt="Four steps: the room changes, Windows adjusts the laptop, the bridge works out the Dell's level, and the Dell follows through the display cable" width="100%">
</p>

It doesn't invent its own brightness rules. It copies what Windows already decides for your laptop's screen, so both screens change together.

## Your brightness keys change both screens

On Windows, the Dell follows every brightness change on your laptop: automatic ones, the brightness keys and the slider. Keeping the keys for the laptop alone, as the Mac version can, needs measurements on a real laptop first.

## Lightweight and simple

It does one job, so it stays small.

- 🍃 **Light.** About 180 KB to download and under 400 KB on your PC. It sleeps until the brightness changes, so it uses next to no processing power.
- 👻 **Invisible.** No window, no tray icon, no taskbar button. It starts by itself when you sign in.
- ☀️ **Nothing to configure.** It follows Windows' own automatic brightness, so there's no second set of rules to tune. One optional setting adjusts the Dell if it looks brighter or dimmer than your laptop.
- 🧹 **Easy to add and remove.** It installs one program in your user folder and one sign-in entry, and needs no admin password. One paste in PowerShell removes both.
- 🖥️ **No Dell software needed.** It talks to the monitor through the display cable, using the monitor's built-in control channel (DDC/CI).
- 🛡️ **Gentle on your monitor.** It skips repeated values and limits how often it changes the monitor's settings.
- 💻 **One download for 64-bit Windows 10 and 11.**
- 💚 **Free and open source.** About 620 lines of Rust, and its only library is Microsoft's own Windows crate, so anyone can read every line.

## What you need

- A **Windows laptop with a light sensor**, with its lid open. Its sensor and screen lead the way.
- **Windows 10 or 11**, 64-bit.
- A **Dell monitor** connected **straight to the laptop** with a USB-C, DisplayPort or HDMI cable. Docks and adapters that use DisplayLink may not pass the monitor's control channel through.

> [!NOTE]
> This beta hasn't been tested on a real device yet. Other monitors with DDC/CI may work too. Tried it? [Tell us how it went](https://github.com/senavirathne/DellBrightnessBridge/issues).

## Install in 5 steps

It takes about three minutes. One step uses PowerShell, but you only copy and paste.

### 1. Download

**[Download the DellBrightnessBridge beta for Windows (1.1.0-beta.1)](https://github.com/senavirathne/DellBrightnessBridge/releases/download/v1.1.0-beta.1/DellBrightnessBridge-Windows.zip)**. It's free. Your PC saves **DellBrightnessBridge-Windows.zip** in your **Downloads** folder.

### 2. Check your Dell's settings

<p align="center">
  <img src="docs/images/monitor-menu.svg" alt="The monitor's on-screen menu with Others selected and DDC/CI set to On" width="100%">
</p>

- In the monitor's menu, open **Others** and make sure **DDC/CI** is **On**. This lets your PC change the monitor's brightness.
- Using Dell's own app, **Dell Display Manager** or **Dell Display and Peripheral Manager**? Quit it, or turn off its automatic brightness and brightness schedules. Otherwise the two keep overriding each other.

### 3. Turn on automatic brightness on your laptop

Open **Settings → System → Display** and, under **Brightness**, turn on **Change brightness automatically when lighting changes**. If you don't see that option, Windows doesn't use a light sensor on your laptop, and only your own brightness changes will reach the Dell.

### 4. Install with PowerShell

1. Open **PowerShell**: press the **Windows key**, type **PowerShell**, and press **Enter**.
2. Copy the five lines below (use the copy button at the top right of the box), paste them into PowerShell, and press **Enter**.

   ```powershell
   cd $HOME\Downloads
   Expand-Archive DellBrightnessBridge-Windows.zip -Force
   cd DellBrightnessBridge-Windows
   Get-ChildItem | Unblock-File
   powershell -ExecutionPolicy Bypass -File .\install.ps1
   ```

3. When you see **Installed.**, you're done. 🎉

<p align="center">
  <img src="docs/images/terminal-windows.svg" alt="A PowerShell window after pasting the five lines. The last line says: Installed. dellbrightnessd is running now and will start at every sign-in." width="100%">
</p>

> [!IMPORTANT]
> The `Get-ChildItem | Unblock-File` line tells Windows the downloaded files are OK to run. Only do this with a download you trust, straight from this page.

<details>
<summary><b>What do these five lines do?</b></summary>

1. `cd $HOME\Downloads` opens your Downloads folder.
2. `Expand-Archive DellBrightnessBridge-Windows.zip -Force` unpacks the download into a **DellBrightnessBridge-Windows** folder.
3. `cd DellBrightnessBridge-Windows` opens the unpacked folder.
4. `Get-ChildItem | Unblock-File` removes the "downloaded from the internet" mark, so Windows lets the files run.
5. `powershell -ExecutionPolicy Bypass -File .\install.ps1` runs the installer. `-ExecutionPolicy Bypass` lets PowerShell run this one script without changing your settings.

The installer copies one program into your user folder, in `AppData\Local\Programs\DellBrightnessBridge`, and adds it to the programs that start when you sign in. It doesn't need your password.

</details>

> [!TIP]
> Keep the **DellBrightnessBridge-Windows** folder in Downloads. You'll use it to change settings or uninstall. Deleted it? Just download it again.

### 5. Watch it work

Cover the top edge of your laptop's screen, around the camera, with your hand for 10 to 20 seconds. Your laptop dims, and your Dell dims with it. Take your hand away and both brighten again.

## Make the Dell brighter or dimmer

<p align="center">
  <img src="docs/images/brightness-presets-windows.svg" alt="Chart of three settings: same as your laptop, dimmer Dell (never above 80 percent), and never fully dark" width="100%">
</p>

By default, both screens show the same brightness percentage. Screens differ, so your Dell may look brighter or dimmer than your laptop. Pick a setting, paste its two lines into PowerShell and press **Enter**.

**Dimmer Dell** (never above 80%)

```powershell
cd $HOME\Downloads\DellBrightnessBridge-Windows
powershell -ExecutionPolicy Bypass -File .\install.ps1 --curve '0:0,0.5:15,1:80'
```

**Never fully dark**

```powershell
cd $HOME\Downloads\DellBrightnessBridge-Windows
powershell -ExecutionPolicy Bypass -File .\install.ps1 --curve '0:5,0.3:10,0.6:40,1:100'
```

**Same as your laptop** (the default)

```powershell
cd $HOME\Downloads\DellBrightnessBridge-Windows
powershell -ExecutionPolicy Bypass -File .\install.ps1
```

Each run replaces the previous setting, so try them until both screens look alike.

<details>
<summary><b>Make your own setting</b></summary>

A setting is a list of `laptop:Dell` pairs, separated by commas, with no spaces, inside quotes. The laptop number goes from 0 (darkest) to 1 (brightest), and the Dell number is the Dell's brightness from 0 to 100. For example, `'0:0,0.5:15,1:80'` gives the Dell 0% when the laptop is darkest, 15% at half brightness and 80% at full.

To find yours, set your laptop to dim, medium and bright. Each time, adjust the Dell with its own buttons until both screens look alike, and note the pair.

</details>

## Questions

<details>
<summary><b>Is it safe?</b></summary>

It runs as your own user: no admin password, no driver and no change to Windows security settings. It only reads the laptop's brightness and sets the monitor's, through Windows' own monitor configuration functions. It hasn't been tested on a real device yet; the [advanced guide](ADVANCED.md#windows) lists what has and hasn't been checked.

</details>

<details>
<summary><b>Will it slow down my PC?</b></summary>

No. It sleeps until Windows reports a brightness change, updates the Dell, and goes back to sleep. It has no window or tray icon to draw, and nothing runs on a timer while it waits.

</details>

<details>
<summary><b>Do I need Dell Display Manager?</b></summary>

No. If you keep it, or Dell Display and Peripheral Manager, for other features, turn off its automatic brightness and brightness schedules, or the two will keep overriding each other.

</details>

<details>
<summary><b>What happens when I close the lid?</b></summary>

The Dell keeps its last brightness. Open the lid and it follows again.

</details>

<details>
<summary><b>Does it work with my laptop and monitor?</b></summary>

It's a beta: it hasn't been tested on a real Windows device yet. It's built for 64-bit Windows 10 and 11 laptops with a light sensor, and monitors with DDC/CI. If you try it, please [share how it went](https://github.com/senavirathne/DellBrightnessBridge/issues).

</details>

<details>
<summary><b>How is it different from apps like Twinkle Tray?</b></summary>

Twinkle Tray is a tray app with brightness sliders for each monitor, and its newer versions can use the light sensor too. DellBrightnessBridge does one job and stays out of sight: your Dell follows Windows' own automatic brightness.

</details>

<details>
<summary><b>How do I check that it's running?</b></summary>

Paste this into PowerShell and press **Enter**:

```powershell
Get-Process dellbrightnessd
```

If it lists a process, it's running. To see what it has done, paste this:

```powershell
Get-Content $env:LOCALAPPDATA\Programs\DellBrightnessBridge\dellbrightnessd.log
```

</details>

<details>
<summary><b>How do I update to a new version?</b></summary>

Download the new version and paste the five lines from [step 4](#4-install-with-powershell) again. The new version replaces the old one.

</details>

<details>
<summary><b>Is it really free?</b></summary>

Yes. It's free and open source under the MIT License, with no account and no ads.

</details>

## Need help?

| Problem | Try this |
| --- | --- |
| The Dell doesn't follow | Check that DDC/CI is **On** ([step 2](#2-check-your-dells-settings)), that Dell's app is closed or its brightness features are off, that the cable goes straight to the laptop, and that automatic brightness is on ([step 3](#3-turn-on-automatic-brightness-on-your-laptop)). The [log](#questions) says whether the Dell answered. Then paste the install lines from [step 4](#4-install-with-powershell) again. |
| PowerShell says running scripts is disabled | Use the install line exactly as written: `-ExecutionPolicy Bypass` lets this one script run. |
| Windows says it protected your PC | Paste the install lines from [step 4](#4-install-with-powershell) again. The `Unblock-File` line clears the download mark. |
| It stopped working after a restart | Open **Settings → Apps → Startup** and turn on **dellbrightnessd**. |
| The Dell changes brightness by itself | Another app is changing it too, most likely Dell Display Manager. |
| Something else | See the [advanced guide](ADVANCED.md#windows), or [ask in Issues](https://github.com/senavirathne/DellBrightnessBridge/issues). |

## Uninstall

Paste these two lines into PowerShell and press **Enter**:

```powershell
cd $HOME\Downloads\DellBrightnessBridge-Windows
powershell -ExecutionPolicy Bypass -File .\uninstall.ps1
```

When you see **Uninstalled.**, it's gone. Your Dell keeps its current brightness.

<details>
<summary><b>Deleted the DellBrightnessBridge-Windows folder?</b></summary>

Paste these three lines instead:

```powershell
Stop-Process -Name dellbrightnessd
Remove-ItemProperty HKCU:\Software\Microsoft\Windows\CurrentVersion\Run -Name DellBrightnessBridge
Remove-Item $env:LOCALAPPDATA\Programs\DellBrightnessBridge -Recurse
```

</details>

<br>

<h2 align="center">Stop reaching for the monitor buttons</h2>

<p align="center">
  <a href="https://github.com/senavirathne/DellBrightnessBridge/releases/download/v1.1.0-beta.1/DellBrightnessBridge-Windows.zip"><img src="docs/images/download-button-windows.svg" alt="Download the DellBrightnessBridge beta for Windows" width="366"></a>
</p>

<p align="center">
  Free, about 180 KB, and gone with one paste if it's not for you.<br>
  A beta, not yet tested on a real device: if you try it, <a href="https://github.com/senavirathne/DellBrightnessBridge/issues">tell us how it went</a>.
</p>

---

<p align="center">
  <sub>Curious how it's built, or want to change it? See the <a href="ADVANCED.md#windows">advanced guide</a>.<br>
  Open source under the <a href="LICENSE">MIT License</a> (<a href="THIRD_PARTY_NOTICES.md">third-party notices</a>). DellBrightnessBridge is not affiliated with Dell, Apple or Microsoft.<br>
  Dell, UltraSharp, Windows and PowerShell are trademarks of their owners.</sub>
</p>

<p align="center"><b>Your Dell, in step with your laptop.</b></p>
