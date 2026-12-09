# DellBrightnessBridge: advanced guide

How the tool works, what the hardware tests showed, the risks, the settings you can change, and how to build your own version.

## Contents

1. [Design principle](#design-principle)
2. [Architecture](#architecture)
3. [Event-driven, like corebrightnessd](#event-driven-like-corebrightnessd)
4. [What the hardware tests showed](#what-the-hardware-tests-showed)
5. [Telling manual changes apart](#telling-manual-changes-apart)
6. [DDC/CI details](#ddcci-details)
7. [Safety](#safety)
8. [Install, check, stop and uninstall](#install-check-stop-and-uninstall)
9. [Settings](#settings)
10. [Build, test, fork and release](#build-test-fork-and-release)
11. [Share and promote](#share-and-promote)
12. [The hardware probe](#the-hardware-probe)
13. [Troubleshooting](#troubleshooting)
14. [Dell Display and Peripheral Manager](#dell-display-and-peripheral-manager)
15. [Alternatives considered](#alternatives-considered)
16. [Limitations and ideas](#limitations-and-ideas)
17. [Windows](#windows)
18. [Credits](#credits)

## Design principle

Follow macOS; don't recreate it. macOS already decides how bright the MacBook's screen should be: `corebrightnessd` reads the ambient light sensor next to the camera, filters the readings, maps the light level to a target brightness and fades the screen toward it. Its log shows the lux reading, raw and filtered ambient light, nits and a "perceptual ramp". dellbrightnessd reads the result, the built-in display's brightness from 0 to 1, and copies it to the Dell over DDC/CI.

Because it follows that one number, the Dell inherits macOS's timing, filtering and fades, and any adjustment macOS makes after you change the brightness by hand (users report that it learns from those changes). Reading the sensor and running a second algorithm would lose all of that.

## Architecture

```mermaid
flowchart LR
    ALS["Ambient light sensor"] --> CB["corebrightnessd<br/>macOS auto-brightness"]
    CB --> DS["DisplayServices<br/>built-in brightness 0–1"]
    DS -->|change notification| D["dellbrightnessd"]
    D --> F["ManualChangeFilter<br/>with --ignore-manual:<br/>drops changes made by hand"]
    F --> C["BrightnessCurve<br/>MacBook 0–1 to Dell 0–100"]
    C --> W["WritePlanner<br/>skip repeats, at most 4 writes/s"]
    W --> DDC["DDC/CI<br/>IOAVService on Apple silicon<br/>IOFramebuffer I2C on Intel"]
    DDC --> Dell["Dell monitor"]
```

| File | Responsibility |
|---|---|
| `Sources/BrightnessCore/BrightnessCurve.swift` | Maps the MacBook's 0–1 brightness to the Dell's 0–100 through `mac:dell` points, and parses `--curve`. Pure and unit-tested. |
| `Sources/BrightnessCore/WritePlanner.swift` | Decides when to write: never a value the Dell already shows, at most once per interval, and always the final value. Pure and unit-tested. |
| `Sources/BrightnessCore/ManualChangeFilter.swift` | With `--ignore-manual`, tells changes made by hand from automatic ones and takes them out of the brightness the Dell follows. Pure and unit-tested. |
| `Sources/dellbrightnessd/BuiltInDisplay.swift` | Reads the built-in display's brightness and registers for change notifications through the private DisplayServices framework, loaded with `dlopen` and `dlsym`. |
| `Sources/dellbrightnessd/DDCChannel.swift` | Reads and writes the Dell's brightness over DDC/CI, with one implementation per processor type. |
| `Sources/dellbrightnessd/Sync.swift` | Re-reads the MacBook's brightness on each notification, runs it through the curve and the planner, and writes on a serial background queue. |
| `Sources/dellbrightnessd/Service.swift` | Follows the built-in display as it comes and goes with the lid, and finds the Dell again when displays are added or removed. |
| `Sources/dellbrightnessd/main.swift` | Options (`--curve`, `--check`), startup and the run loop. |
| `Sources/dellbrightnessd/Support.swift` | Logging, symbol loading, the display list and the DDC checksum. |
| `Resources/com.local.dellbrightnessd.plist` | LaunchAgent template. |
| `Scripts/install.sh`, `Scripts/uninstall.sh` | Install and remove the LaunchAgent. |
| `DellBrightnessProbe.swift` | Stand-alone hardware probe used to validate the design. |
| `Tests/BrightnessCoreTests/` | Swift Testing tests for the curve, the planner and the filter. |

### One brightness change, step by step

1. DisplayServices reports a change, with the new value. With `--ignore-manual`, `ManualChangeFilter` records that value to spot manual changes, and the next steps wait 0.1 seconds.
2. `Sync` reads the current brightness from DisplayServices on its serial queue, rather than trusting the notification's value: after a wake, notifications arrived late and out of order.
3. With `--ignore-manual`, `ManualChangeFilter` takes the manual changes out of that brightness.
4. `BrightnessCurve` turns it into a Dell percentage.
5. `WritePlanner` answers `skip` (the Dell already shows that value), `write`, or `retry(after:)` (a write happened less than 0.25 seconds ago; a one-shot timer writes the latest value when the interval ends).
6. `DDCChannel` sets VCP code 0x10, brightness. If the write fails, the planner forgets the last value written and the Dell is looked up again on the next change.

## Event-driven, like corebrightnessd

macOS's own `corebrightnessd` is a launchd job that stays loaded and sleeps until something happens; its plist sets `KeepAlive` and `ProcessType` Interactive. dellbrightnessd works the same way:

- **No polling.** After registering for brightness and display-change callbacks, it sleeps in `RunLoop.main.run()`. The only timers are one-shot and run only while the brightness changes: the write retry during a fade and, with `--ignore-manual`, the 0.1-second wait before each update.
- **A port keeps the run loop waiting** while nothing else is registered, for example at login with the lid closed. Without it, `RunLoop.run()` would return and the process would exit.
- **It waits instead of exiting.** With the lid closed there's no built-in display to follow, so it logs "waiting for the built-in display" and resumes when the display comes back. Exiting would make launchd restart it every 10 seconds.
- **It's a per-user LaunchAgent**, not a system daemon, because DisplayServices and CoreGraphics need the logged-in user's graphical session.

The LaunchAgent's plist:

| Key | Value | Why |
|---|---|---|
| `RunAtLoad` | true | Start at login. |
| `KeepAlive` | true | Restart it if it stops, as for corebrightnessd. launchd waits at least 10 seconds between restarts. |
| `ProcessType` | Interactive | Brightness changes are visible to you, so they shouldn't be throttled like background work. Same as corebrightnessd. |
| `LimitLoadToSessionType` | Aqua | Load only in a logged-in graphical session. |
| `ProgramArguments` | binary path and options | Written by `install.sh`. |

dellbrightnessd logs to the unified log under the subsystem `com.local.dellbrightnessd`. Status messages ("following the built-in display with curve …", followed by ", ignoring manual changes" with `--ignore-manual`; "waiting for the built-in display"; "the Dell is not answering over DDC/CI; retrying on the next change", and a warning if DDPM is running) use the default level. Each write ("Dell 48%") uses the info level. In Terminal it prints them too.

## What the hardware tests showed

Before the service was written, `DellBrightnessProbe.swift` tested three assumptions on an Intel MacBook Pro (`uname -m` printed `x86_64`) with a Dell UltraSharp U2723QE connected over USB-C and macOS auto-brightness on. The probe ran as `dellbrightness-probe watch`, which registers for notifications once and never again.

| Question | Result |
|---|---|
| Does DDC/CI work over the existing cable? | Yes. A brightness read took about 35 ms and a write about 28 ms, and reading back returned the value written. |
| Do DisplayServices notifications fire for auto-brightness? | Yes. A 250 ms poll saw 117 brightness changes, and callbacks covered all of them. |
| Do notifications survive sleep and wake? | Yes, after a 12-second and a 64-second sleep, without registering again. The DDC connection opened at startup still answered 3 and 10 seconds after each wake. |

| Phase | Callbacks | Changes seen by the poll | Changes without a callback |
|---|---|---|---|
| Start | 938 | 75 | 0 |
| After the 12-second sleep | 288 | 13 | 0 |
| After the 64-second sleep | 436 | 29 | 0 |

Other findings that shaped the design:

- **A fade produces 60–100 notifications a second**, each with a slightly different value. The service writes at most four times a second and always writes the final value.
- **Notifications often repeat a value**, about three times for a single jump. Repeats are skipped.
- **After a wake, notifications arrived late, in bursts and out of order.** The service re-reads the current value rather than trusting the one in the notification.
- **macOS brightens quickly and dims slowly**: about 1.5–2 seconds to brighten when a phone torch was shone at the sensor, and 6–11 seconds to dim back.
- **After a wake, macOS restores the brightness from before the sleep, then fades to the room's level** over about 9 seconds.
- **After the 64-second sleep, brightness changes began about a second before macOS's wake notification arrived**, so the service doesn't wait for that notification.
- **The Dell's brightness changed while nothing in this project was writing to it** (6 to 100, and 100 to 75 to 100 around a wake). DDPM is the likely cause; see [Dell Display and Peripheral Manager](#dell-display-and-peripheral-manager).
- **dellbrightnessd itself was then run in Terminal** on the same Mac, and the Dell followed, with at most four writes a second.

## Telling manual changes apart

macOS doesn't say whether you or auto-brightness changed the brightness; every change arrives as the same notification. Two more probe runs on the same MacBook Pro measured how the two kinds differ:

| Run | Notifications | Biggest jump between consecutive notifications | How the change unfolds |
|---|---|---|---|
| Automatic: a 3-second brightening and a 6-second dimming | 689 | 1.44%, inside bursts that arrived out of order; 99% of jumps were at most 0.82% | Hundreds of small steps over seconds |
| Automatic: the earlier sleep and wake test | 1,662 | 0.71% | The same |
| Manual: three drags of the brightness slider | 49 | 31.6% | Each drag made a jump of 7% or more within its first three notifications, then settled in steps as small as 0.2% for up to 0.21 seconds |

So the size of the jump between consecutive notifications, read over a short window, tells the two apart almost at once. `ManualChangeFilter` applies three rules:

- **A jump of 3% or more is manual.** That's twice the largest automatic jump measured, and below the first big jump of every drag.
- **The small steps in the 0.1 seconds before it are manual too.** A drag can start slowly: the third one began with jumps of 0.3% and 2.4%, then jumped 12%, 54 ms after it started. Dell updates wait out the same 0.1 seconds, so those steps never reach the Dell.
- **A manual change lasts until 0.5 seconds after its last big jump.** That covers the slider's small settling steps at the end.

During a manual change the Dell holds its level. Afterwards it follows the MacBook's brightness minus the manual changes, so automatic changes move it up and down from where it is. That level stays within 0–100%: if automatic changes push past either end, the Dell stops there and responds as soon as they turn around. The filter starts again from the MacBook's level whenever dellbrightnessd starts, for example at login.

Replayed through the filter, both automatic runs left the Dell matching the MacBook at every update, and the three slider drags left it where it was. The unit tests use parts of the same measurements. Installed with `--ignore-manual` on the same Mac, the running service then kept manual changes off the Dell.

## DDC/CI details

DDC/CI is the VESA standard for adjusting a monitor from a computer over the display cable. Brightness is VCP (Virtual Control Panel) code `0x10`.

| | Apple silicon | Intel |
|---|---|---|
| API | `IOAVServiceCreateWithService`, `IOAVServiceWriteI2C`, `IOAVServiceReadI2C` (private, in IOKit) | `IOFBCopyI2CInterfaceForBus`, `IOI2CInterfaceOpen`, `IOI2CSendRequest` (public, in IOKit) |
| Finding the Dell | `DCPAVServiceProxy` entries whose `Location` is `External`; the first that answers a read | `IOFramebuffer` services whose display matches an external display's vendor, product and serial number; the first that answers a read |
| Addresses | chip 0x37 (0x6E on the wire), data address 0x51 | send to 0x6E, reply from 0x6F |
| Write | `84 03 10 hi lo checksum`, sent twice, 10 ms apart | `51 84 03 10 hi lo checksum`, sent twice, 10 ms apart |
| Read | `82 01 10 checksum`, then 11 bytes read 50 ms later; up to 5 attempts | `51 82 01 10 checksum`, reply read after at least 30 ms; up to 5 attempts |
| Reply transaction | — | DDC/CI reply if the driver lists it in `IOI2CTransactionTypes`, else simple |
| Tested on hardware | Not yet | Yes |

Checksums are XORs. Requests start from 0x6E and include the 0x51 source byte, except Apple silicon read requests, which leave it out as MonitorControl's do. Replies are 11 bytes: the checksum covers the first 10 starting from 0x50, byte 4 repeats the VCP code, bytes 6–7 hold the maximum value and bytes 8–9 the current one.

Rules the code follows:

- **Only the DDC/CI address.** The monitor's identity data (EDID) lives in a separate memory chip at address 0x50, which the code never addresses.
- **Only brightness.** It never sends power-mode (VCP 0xD6), input-switching or factory commands.
- **A 30 ms reply delay on Intel.** Lunar's source warns that a wrong reply delay can cause kernel panics, and gives AMD GPUs 30 ms.
- **DDC/CI has to be on in the monitor's menu.**

## Safety

**Your Mac.** dellbrightnessd runs as your user. It needs no administrator password, permission prompt, kernel or system extension, or change to System Integrity Protection, and it changes no system settings. It never sets the MacBook's own brightness. If Apple changes the private DisplayServices or IOAVService functions, the tool stops working and macOS carries on. On Intel Macs, DDC requests go through the graphics driver, so a driver that mishandles them could, in rare cases, panic and restart the Mac; the 30 ms reply delay is there to prevent that, and the tests caused no crash. Nothing would be permanently harmed.

**Your monitor.** The realistic worst case is the Dell's DDC/CI no longer answering until you turn the monitor off and on. Monitors keep their settings in memory that wears with writes, which is why KDE Plasma reads the current value before writing. dellbrightnessd skips values the Dell already shows and writes at most four times a second.

**Firmware updates.** Stop dellbrightnessd before updating the monitor's firmware, so nothing else talks to the monitor during the update. The commands are in the next section.

**Where the build comes from.** Release builds are made by GitHub Actions in this repository. You can read the source and build it yourself instead; see [Build, test, fork and release](#build-test-fork-and-release). `xattr -cr` in the install steps removes the download quarantine flag from the files you extracted, which is why macOS doesn't block the unsigned binary.

## Install, check, stop and uninstall

Install from the extracted `DellBrightnessBridge` folder:

```bash
xattr -cr .
./install.sh                               # or: ./install.sh --curve 0:0,0.5:15,1:80 --ignore-manual
```

`install.sh` validates the options with `dellbrightnessd --check`, which prints the settings, stops a running copy, copies the binary to `~/.local/bin/dellbrightnessd`, writes `~/Library/LaunchAgents/com.local.dellbrightnessd.plist` with the options in `ProgramArguments`, and loads it with `launchctl bootstrap gui/<uid>`. Running it again replaces the previous install, options included, so give every option you want each time.

Check that it's running and idle:

```bash
launchctl print gui/$(id -u)/com.local.dellbrightnessd | grep -E 'state|pid'
ps -o pid,%cpu,rss,command -p "$(pgrep -x dellbrightnessd)"
```

Watch each write:

```bash
log stream --predicate 'subsystem == "com.local.dellbrightnessd"' --level info
```

Stop it, and start it again, without uninstalling:

```bash
launchctl bootout gui/$(id -u)/com.local.dellbrightnessd
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.local.dellbrightnessd.plist
```

Uninstall with `./uninstall.sh`, or by hand:

```bash
launchctl bootout gui/$(id -u)/com.local.dellbrightnessd
rm ~/Library/LaunchAgents/com.local.dellbrightnessd.plist ~/.local/bin/dellbrightnessd
```

To run it in the foreground while testing, stop the LaunchAgent first so the two don't both write, then run `~/.local/bin/dellbrightnessd`. Press Ctrl-C to stop it.

## Settings

### Without changing code

`--curve` sets the mapping as comma-separated `mac:dell` pairs: MacBook brightness from 0 to 1, Dell brightness from 0 to 100. Values between points are interpolated in a straight line, and values outside the first and last points take the end values. Points must be in increasing MacBook order. Write them without spaces when you pass them to `install.sh`.

| Curve | Effect |
|---|---|
| `0:0,1:100` | The default: the same percentage on both screens. |
| `0:0,0.5:15,1:80` | A dimmer Dell, never above 80%. |
| `0:5,0.3:10,0.6:40,1:100` | Never fully dark, with finer control at the low end. |

The same percentage rarely looks the same on two panels: brightness percentages aren't linear in light output, and panels differ in maximum brightness. To tune the curve, set the MacBook to three levels (dim, middle and bright), adjust the Dell by hand until both screens look alike, and note each pair.

`--ignore-manual` keeps the changes you make by hand on the MacBook: the Dell follows only automatic changes, as described in [Telling manual changes apart](#telling-manual-changes-apart). Without it, the Dell follows every change.

### In code

| Setting | Where | Default |
|---|---|---|
| Default curve | `Options.curve` in `Sources/dellbrightnessd/main.swift` | `BrightnessCurve.linear`, `0:0,1:100` |
| Write interval | `WritePlanner(interval:)` in `Sources/dellbrightnessd/Sync.swift` | 0.25 s |
| Intel reply delay | `replyDelay` in `Sources/dellbrightnessd/DDCChannel.swift` | 30 ms |
| Write repeats | `send` (Apple silicon) and `writeBrightness` (Intel) in `DDCChannel.swift` | 2 sends, 10 ms apart |
| Read attempts | `readBrightness` in `DDCChannel.swift` | 5 |
| Manual change rules | `ManualChangeFilter.init` defaults in `Sources/BrightnessCore/ManualChangeFilter.swift`; the filter is created in `Service.swift` | A jump of 3%, a 0.5 s hold, a 0.1 s look-back |
| Which monitor | `DDCChannel.firstAnswering()` | The first external display that answers |
| launchd behaviour | `Resources/com.local.dellbrightnessd.plist` | See the plist table above |
| Label and install paths | `Scripts/install.sh`, `Scripts/uninstall.sh`, and the plist's `Label` and file name | `com.local.dellbrightnessd`, `~/.local/bin` |
| Log subsystem | `Logger` in `Sources/dellbrightnessd/Support.swift` | `com.local.dellbrightnessd` |

A shorter write interval makes fades smoother but writes to the monitor more often. A lower manual threshold catches gentler manual changes but risks treating fast automatic ones as manual; keep it above the largest automatic jump your Mac shows in the probe's `watch` log. If you change the label, change it in all four places.

## Build, test, fork and release

### Build on your Mac

You need Xcode 16 or later; the tests use Swift Testing.

```bash
swift test
swift build -c release
mkdir -p dist
cp .build/release/dellbrightnessd Resources/com.local.dellbrightnessd.plist Scripts/install.sh Scripts/uninstall.sh dist/
dist/install.sh
```

That builds for your Mac's processor. For one binary that runs on both, build with `swift build -c release --arch arm64 --arch x86_64`; it lands in `.build/apple/Products/Release/`.

### Build with GitHub Actions

Docker can't build or run this tool: Docker on a Mac runs Linux containers, which have no AppKit, CoreGraphics or IOKit, and the binary has to run directly on the Mac to reach the displays. GitHub's macOS runners have Apple's compiler.

| Workflow | Runs on | What it does |
|---|---|---|
| `build-service.yml` | Branch pushes that touch the service, and `release.yml` | `swift test`; a universal release build; option checks; a run of `install.sh` and `uninstall.sh` against a temporary home folder and a stand-in `launchctl`; and an upload of `DellBrightnessBridge.tar.gz` |
| `build-windows.yml` | Branch pushes that touch `windows/`, and `release.yml` | `cargo test`; a release build; a run of `install.ps1` and `uninstall.ps1` against a temporary `LOCALAPPDATA`; and an upload of `DellBrightnessBridge-Windows.zip` |
| `release.yml` | Tags starting with `v` | Runs `build-service.yml` and `build-windows.yml`, then publishes `DellBrightnessBridge.tar.gz` and `DellBrightnessBridge-Windows.zip` as a GitHub release, or as a pre-release for a tag with a hyphen |
| `build-probe.yml` | Pushes that touch the probe | Compiles the probe for both processor types and uploads it |

The workflows pack files into `.tar.gz` because artifact uploads drop the execute permission. The stand-in `launchctl` test is there because it caught a real bug: `plutil -replace` on an array index inserts instead of replacing, which would have left a stray argument and a restart loop. The template plist now ships an empty `ProgramArguments`, and `install.sh` inserts the binary path and options.

### Run your own version

1. Fork the repository on GitHub.
2. Open your fork's **Actions** tab and enable workflows.
3. Make your changes and push them. `build-service.yml` tests and builds them.
4. Download `DellBrightnessBridge.tar.gz` from the **Artifacts** section of the run, and install it as usual.
5. Change `senavirathne` in the README's links to your GitHub name, so its download links point to your releases.

The README pictures in `docs/images/` are SVG text files, so you can change their wording in any text editor. `social-preview.png` is a 1280 × 640 export of `hero.svg`; export it again after you change the hero.

### Publish a release

```bash
git tag v1.0.1
git push origin v1.0.1
```

`release.yml` publishes both builds. A tag with a hyphen, such as `v1.1.0-beta.1`, becomes a pre-release, which GitHub's latest-release link skips: use one for a build not yet tested on real devices. `README.md` and `WINDOWS.md` link to specific versions, so afterwards replace the old version number for each program that changed: the download buttons at the top and bottom, step 1 of the install and the lines under the top buttons. Searching for the old number finds them all. Then check the size and line-count claims against the new release: search for `KB`, `lines of Swift` and `lines of Rust` in both pages, this guide and the hero pictures in `docs/images/`.

## Share and promote

The README works as the product page: the problem and fix first, pictures of each step, a download button at the top and bottom, honest limits and answers to common questions. To help people find it:

- **Positioning:** lead with light and simple. One job, about 100 KB to download, no window, nothing to configure. Back each claim with a number anyone can check, as the README does.
- **Social preview:** upload `docs/images/social-preview.png` under **Settings → General → Social preview**. Chat apps and social sites show it when someone shares the repository link.
- **About box:** keep the description short and benefit-led, for example "Make your Dell monitor follow your MacBook's auto-brightness. Lightweight and simple: about 100 KB to download, no window or menu bar icon, nothing to configure." Add topics such as `macos`, `dell`, `monitor`, `brightness`, `auto-brightness`, `ddc-ci`, `macbook` and `lightweight` so people find it in GitHub search.
- **Release notes:** lead with what users get, keep "what's new" to a few bullets, add a picture and link the download.
- **Show it working:** a short video of both screens dimming together when you cover the light sensor explains the tool faster than any text.
- **Where to share:** Mac and monitor communities such as r/macapps and r/Dell, Mac forums, Product Hunt and AlternativeTo. Follow each community's rules on self-promotion.
- **Grow the tested list:** ask people with Apple silicon Macs or other monitors to report results in Issues, and add confirmed setups to the README.
- **Stay honest:** say what has been tested, don't imply that Dell or Apple endorses it, and keep the safety notes visible.
- **Measure:** check **Insights → Traffic** and each release's download counts to see what works.

## The hardware probe

`DellBrightnessProbe.swift` is a single file that checks the hardware without installing anything. Build it with `swiftc -O DellBrightnessProbe.swift -o dellbrightness-probe`, or download it from a `build-probe.yml` run.

| Command | What it does |
|---|---|
| `./dellbrightness-probe ddc` | Lists the displays and reads the Dell's brightness over DDC/CI. |
| `./dellbrightness-probe ddc 20` | Writes 20, reads it back, then restores the original value. |
| `./dellbrightness-probe watch \| tee -i watch.log` | Logs DisplayServices callbacks next to a 250 ms poll, plus sleep, wake and display changes, and checks DDC 3 and 10 seconds after each wake. Ctrl-C prints a summary for each phase. |
| `./dellbrightness-probe watch --reregister-on-wake` | The same, but registers for notifications again after each wake. |

For each phase, the summary's verdict is `callback kept up`, `callback missed N`, `callback silent` or `no brightness changes`. To test auto-brightness, leave the brightness controls alone and cover the camera area for 30 seconds, or shine a phone torch at it. Then put the Mac to sleep, wake it and repeat.

## Troubleshooting

| Symptom | Cause and fix |
|---|---|
| `bad CPU type in executable` | A build for the other processor type. Use the universal build; `lipo -info dellbrightnessd` should list `x86_64 arm64`. |
| macOS blocks the binary, or it's killed at launch | The download quarantine flag. Run `xattr -cr .` in the extracted folder and install again. |
| The log says "the Dell is not answering over DDC/CI" | Turn on DDC/CI in the monitor's menu. Connect over USB-C or DisplayPort: MonitorControl reports that DisplayLink docks and adapters, and the HDMI port of M1-generation Macs including the 14-inch and 16-inch MacBook Pro, don't support DDC. If it answered before, turn the monitor off and on. |
| The log says "waiting for the built-in display" | The lid is closed. It resumes when you open it. |
| The Dell changes brightness by itself | Another app is writing too, most likely DDPM. |
| It doesn't start at login | On macOS 13 or later, open System Settings → General → Login Items and turn on its entry under "Allow in the Background". |
| With `--ignore-manual`, a change you made still reaches the Dell | A slow drag of the slider moves in small steps, like an automatic fade. Drag faster. |
| The probe says "no external display port in IORegistry" on an Intel Mac | An old probe build without the Intel path. Current builds pick the path for your processor. |

## Dell Display and Peripheral Manager

dellbrightnessd doesn't use DDPM. DDPM has a brightness schedule, automatic brightness and settings sync, and any of them can overwrite dellbrightnessd's changes.

- **If you don't need DDPM**, quit it and remove it from Login Items. A background item named "Yufu Fan" is reportedly installed by Dell's monitor software; `sudo sfltool dumpbtm | grep -i -B3 -A12 yufu` shows what it belongs to.
- **If you keep DDPM**, turn off its brightness schedule, automatic brightness and sync.

DDPM was the first plan for setting the monitor's brightness, with commands such as `DDPM /set -display=BrightnessLevel -value=40`. That executable is the GUI app's own binary (`DDPM.app/Contents/MacOS/DDPM`), so every brightness step would launch the app. That's too slow for fades and adds a dependency on Dell's app, so direct DDC/CI replaced it.

## Alternatives considered

| Approach | Why it wasn't used |
|---|---|
| DDPM's command line | A launch of the DDPM app for every step, which is too slow for fades, and a dependency on Dell's app. |
| A virtual brightness device with an EDID override, the approach of the paid app Candela | It aims at a native Control Center slider for the Dell, a different goal from following auto-brightness, so it stays a separate, optional integration. Building one needs Apple's `com.apple.developer.hid.virtual.device` entitlement, granted on request, or AMFI turned off. Candela runs on Apple silicon with macOS 15 or later. |
| Reading the light sensor and running our own algorithm | Loses Apple's filtering, fades and any learning. |
| Polling the brightness | Wakes the CPU for nothing, and the notifications proved reliable. |
| MonitorControl or Lunar | Menu bar apps that can do this too. MonitorControl (free, MIT) can sync from the built-in display; it has a bug report about syncing after wake ([#1398](https://github.com/MonitorControl/MonitorControl/issues/1398)). Lunar Pro's Sync Mode adds a curve, works in nits and learns from your adjustments. Both are good choices if you'd rather not run your own tool. |

## Limitations and ideas

- **The lid has to be open.** With the lid closed the sensor is covered and the built-in display is off, so there's nothing to follow. A time-of-day schedule would be the alternative.
- **One external display.** It writes to the first external display that answers.
- **Not yet tested on hardware:** closing and reopening the lid while it runs as a LaunchAgent, starting at login, and the Apple silicon DDC path. The brightness keys haven't been measured with `--ignore-manual` either: they move in sixteenths, 6.25%, which the 3% rule catches if each press arrives as one jump.
- **Manual changes are recognised by speed.** A slow slider drag looks automatic and reaches the Dell. If you change the brightness during an automatic fade, the part of that fade until 0.5 seconds after your change counts as manual too. The held level resets when dellbrightnessd restarts.
- **Matching light output instead of percentages:** this needs each panel's brightness in nits, as Lunar's Sync Mode uses. A curve tuned by eye gets close.
- **Learning from manual changes to the Dell:** KDE Plasma adds a point to its auto-brightness curve whenever you change the brightness by hand. The same could be done when you adjust the Dell.
- **Smoother fades:** the MacBook fades in 60–100 steps a second and the Dell gets four. More writes look smoother but wear the monitor's memory faster.

## Windows

The Windows version lives in `windows/`. It's a beta: it builds, its tests pass and its scripts run on GitHub's Windows runners, but it hasn't run on a real laptop with a light sensor and a Dell monitor yet. [WINDOWS.md](WINDOWS.md) is its user guide.

| | macOS | Windows |
|---|---|---|
| Built-in brightness | DisplayServices (private), 0–1 | WMI `WmiMonitorBrightness.CurrentBrightness`, 0–100 |
| Change events | DisplayServices notifications | WMI `WmiMonitorBrightnessEvent` |
| DDC/CI | IOAVService or IOFramebuffer I2C | dxva2 `SetVCPFeature`, skipping displays shown on the laptop's own panel, found with `QueryDisplayConfig` |
| Display changes and wake | `CGDisplayRegisterReconfigurationCallback` | `WM_DISPLAYCHANGE` and `WM_POWERBROADCAST` to a hidden top-level window |
| Start at login | LaunchAgent, restarted if it stops | `HKCU\Software\Microsoft\Windows\CurrentVersion\Run` value, not restarted |
| Log | Unified log | `dellbrightnessd.log` next to the program, emptied at each start, under 40 KB |
| Changes made by hand | Kept on the MacBook with `--ignore-manual` | Reach the Dell too |
| Language | Swift | Rust, with Microsoft's `windows` crate as the only library |

| File | Responsibility |
|---|---|
| `windows/src/brightness_curve.rs`, `windows/src/write_planner.rs` | Ports of `BrightnessCurve` and `WritePlanner`. The Swift tests are ported to `windows/tests/`. |
| `windows/src/brightness_sync.rs` | The sync between the two displays behind a small `Displays` trait, tested with a fake. |
| `windows/src/options.rs`, `windows/src/main.rs` | `--curve` and `--check`. The program has no console window. |
| `windows/src/service/` | WMI, DDC/CI, the hidden window, one copy per user, and the log. |
| `windows/Scripts/install.ps1`, `uninstall.ps1` | Install and remove the program and its Run value. |

Build and test it:

```bash
cd windows
cargo test
cargo build --release
```

The shared logic and its tests build on any platform; the service builds only for Windows. `.cargo/config.toml` links the C runtime into the program, so it needs nothing else installed.

What has been checked: the unit tests, on Linux and Windows, and `build-windows.yml`, which installs, reinstalls and uninstalls on a Windows runner and checks that the service starts and keeps running. The runner has no built-in display, so the service only gets as far as "waiting for the built-in display".

Not yet checked, and the first things to measure on a real laptop:

- **Whether WMI reports Windows' own automatic changes**, and in what steps. Microsoft's documentation says Windows 11 moves automatic brightness between steps and animates the brightness slider with them, which suggests WMI sees them. The steps' size decides whether a manual-change filter like `--ignore-manual` can come to Windows; the macOS thresholds came from MacBook measurements and don't carry over.
- **DDC/CI writes through dxva2** on a real monitor, over USB-C, DisplayPort and HDMI.
- **Closing and opening the lid, sleep and wake, and starting at sign-in.**
- **Mirroring the laptop's screen.** A display shown on the laptop's own panel is skipped, so a Dell that mirrors it isn't found.

## Credits

- [MonitorControl](https://github.com/MonitorControl/MonitorControl) (MIT): the DDC/CI packet layout, timings and display matching for both processor types. See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
- [Lunar](https://github.com/alin23/Lunar) (MIT): registering for DisplayServices brightness notifications, and the Intel reply delay.

## License

MIT. See [LICENSE](LICENSE).
