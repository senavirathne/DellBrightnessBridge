//! The Windows side of dellbrightnessd. One thread watches the built-in display's brightness
//! events, one keeps the Dell in step, and the main thread waits for display changes and wake.

mod builtin_display;
mod ddc_channel;
mod log;

use std::process::ExitCode;
use std::sync::OnceLock;
use std::sync::mpsc::{self, Receiver, RecvTimeoutError, Sender};
use std::thread;
use std::time::{Duration, Instant};

use dellbrightnessd::{BrightnessCurve, BrightnessSync, Displays, Options};
use windows::Win32::Foundation::{ERROR_ALREADY_EXISTS, GetLastError, HINSTANCE, HWND, LPARAM, LRESULT, WPARAM};
use windows::Win32::System::Com::{
    COINIT_MULTITHREADED, CoInitializeEx, CoInitializeSecurity, EOAC_NONE, RPC_C_AUTHN_LEVEL_DEFAULT,
    RPC_C_IMP_LEVEL_IMPERSONATE,
};
use windows::Win32::System::LibraryLoader::GetModuleHandleW;
use windows::Win32::System::Threading::CreateMutexW;
use windows::Win32::UI::WindowsAndMessaging::{
    CreateWindowExW, DefWindowProcW, DispatchMessageW, GetMessageW, MSG, PBT_APMRESUMEAUTOMATIC, PBT_APMRESUMESUSPEND,
    RegisterClassW, WINDOW_EX_STYLE, WINDOW_STYLE, WM_DISPLAYCHANGE, WM_POWERBROADCAST, WNDCLASSW,
};
use windows::core::{Error, PCWSTR, Result, w};

use builtin_display::BuiltInDisplay;
use ddc_channel::DdcChannel;

enum Event {
    BuiltInChanged,
    DisplaysChanged,
}

/// Where the window procedure sends display changes: to the sync, and to the watcher so it can
/// try again if watching failed.
struct Signals {
    sync: Sender<Event>,
    watcher: Sender<()>,
}

static SIGNALS: OnceLock<Signals> = OnceLock::new();

pub fn run(options: Options) -> ExitCode {
    match start(options.curve) {
        Ok(()) => ExitCode::SUCCESS,
        Err(error) => {
            log::note(&format!("stopped: {error}"));
            ExitCode::FAILURE
        }
    }
}

fn start(curve: BrightnessCurve) -> Result<()> {
    // One copy per user. The handle stays open until the process ends.
    let _instance = unsafe { CreateMutexW(None, false, w!("Local\\DellBrightnessBridge"))? };
    if unsafe { GetLastError() } == ERROR_ALREADY_EXISTS {
        log::note("already running");
        return Ok(());
    }
    log::start();
    unsafe {
        CoInitializeEx(None, COINIT_MULTITHREADED).ok()?;
        CoInitializeSecurity(
            None,
            -1,
            None,
            None,
            RPC_C_AUTHN_LEVEL_DEFAULT,
            RPC_C_IMP_LEVEL_IMPERSONATE,
            None,
            EOAC_NONE,
            None,
        )?;
    }
    let (sync_sender, sync_events) = mpsc::channel();
    let (watcher_sender, watcher_retries) = mpsc::channel();
    let _ = SIGNALS.set(Signals { sync: sync_sender.clone(), watcher: watcher_sender });
    thread::spawn(move || follow(curve, sync_events));
    thread::spawn(move || watch(sync_sender, watcher_retries));
    wait_for_display_changes()
}

/// Keeps the Dell in step with the built-in display until the events stop.
fn follow(curve: BrightnessCurve, events: Receiver<Event>) {
    let builtin = unsafe { CoInitializeEx(None, COINIT_MULTITHREADED).ok() }.and_then(|()| BuiltInDisplay::connect());
    let mut displays = match builtin {
        Ok(builtin) => WindowsDisplays { builtin, dell: None },
        Err(error) => {
            log::note(&format!("can't read the built-in display's brightness ({error})"));
            return;
        }
    };
    log::note(&format!("following the built-in display with curve {curve}"));
    if displays.builtin_brightness().is_none() {
        log::note("waiting for the built-in display");
    }
    let clock = Instant::now();
    let now = || clock.elapsed().as_secs_f64();
    let mut sync = BrightnessSync::new(displays, curve, log::note);
    sync.refresh(now());
    loop {
        let received = match sync.retry_at() {
            Some(at) => events.recv_timeout(Duration::from_secs_f64((at - now()).max(0.0))),
            None => events.recv().map_err(|_| RecvTimeoutError::Disconnected),
        };
        let first = match received {
            Ok(event) => event,
            Err(RecvTimeoutError::Timeout) => {
                sync.retry(now());
                continue;
            }
            Err(RecvTimeoutError::Disconnected) => return,
        };
        // One refresh covers a burst of events, since it reads the brightness afresh.
        let mut displays_changed = matches!(first, Event::DisplaysChanged);
        for event in events.try_iter() {
            displays_changed |= matches!(event, Event::DisplaysChanged);
        }
        if displays_changed {
            sync.displays_changed(now());
        } else {
            sync.refresh(now());
        }
    }
}

/// Passes each brightness event to the sync. If watching fails, for example while there's no
/// built-in display, it tries again after the next display change or wake.
fn watch(sync: Sender<Event>, retries: Receiver<()>) {
    let builtin = unsafe { CoInitializeEx(None, COINIT_MULTITHREADED).ok() }.and_then(|()| BuiltInDisplay::connect());
    let builtin = match builtin {
        Ok(builtin) => builtin,
        Err(error) => {
            log::note(&format!("can't watch the built-in display's brightness ({error})"));
            return;
        }
    };
    loop {
        if let Err(error) = builtin.watch(|| sync.send(Event::BuiltInChanged).is_ok()) {
            log::note(&format!(
                "can't watch the built-in display's brightness ({error}); trying again when displays change"
            ));
        }
        if retries.recv().is_err() {
            return;
        }
    }
}

/// Runs a hidden window's message loop. The window never shows, but as a top-level window it
/// receives the display-change and power broadcasts.
fn wait_for_display_changes() -> Result<()> {
    unsafe {
        let instance: HINSTANCE = GetModuleHandleW(PCWSTR::null())?.into();
        let class = WNDCLASSW {
            lpfnWndProc: Some(window_procedure),
            hInstance: instance,
            lpszClassName: w!("DellBrightnessBridge"),
            ..Default::default()
        };
        if RegisterClassW(&class) == 0 {
            return Err(Error::from_thread());
        }
        CreateWindowExW(
            WINDOW_EX_STYLE::default(),
            w!("DellBrightnessBridge"),
            w!("DellBrightnessBridge"),
            WINDOW_STYLE::default(),
            0,
            0,
            0,
            0,
            None,
            None,
            Some(instance),
            None,
        )?;
        let mut message = MSG::default();
        while GetMessageW(&mut message, None, 0, 0).0 > 0 {
            DispatchMessageW(&message);
        }
    }
    Ok(())
}

unsafe extern "system" fn window_procedure(window: HWND, message: u32, wparam: WPARAM, lparam: LPARAM) -> LRESULT {
    let resumed = message == WM_POWERBROADCAST
        && matches!(u32::try_from(wparam.0), Ok(PBT_APMRESUMEAUTOMATIC | PBT_APMRESUMESUSPEND));
    if (message == WM_DISPLAYCHANGE || resumed)
        && let Some(signals) = SIGNALS.get()
    {
        let _ = signals.sync.send(Event::DisplaysChanged);
        let _ = signals.watcher.send(());
    }
    unsafe { DefWindowProcW(window, message, wparam, lparam) }
}

/// The laptop's display and the Dell, as `BrightnessSync` sees them.
struct WindowsDisplays {
    builtin: BuiltInDisplay,
    dell: Option<DdcChannel>,
}

impl Displays for WindowsDisplays {
    fn builtin_brightness(&mut self) -> Option<f64> {
        self.builtin.brightness().map(|percent| f64::from(percent) / 100.0)
    }

    fn set_dell_brightness(&mut self, value: u8) -> bool {
        if self.dell.is_none() {
            self.dell = DdcChannel::first_answering();
        }
        self.dell.as_ref().is_some_and(|dell| dell.write_brightness(value))
    }

    fn forget_dell(&mut self) {
        self.dell = None;
    }
}
