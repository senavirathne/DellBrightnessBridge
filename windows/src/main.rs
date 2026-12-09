//! dellbrightnessd for Windows: makes the Dell follow the laptop's brightness, including Windows'
//! automatic brightness.
//!
//!   dellbrightnessd [--curve laptop:dell,...] [--check]
//!
//! The curve maps the laptop's brightness (0 to 1) to the Dell's (0 to 100). The default, 0:0,1:100,
//! keeps the same percentage. For a dimmer Dell at middle brightness, try --curve 0:0,0.5:20,1:100.
//! --check prints the settings and exits, so install.ps1 can validate options before saving them.
//!
//! It has no window on screen: it waits for brightness, display and wake events.

#![cfg_attr(windows, windows_subsystem = "windows")]

#[cfg(windows)]
mod service;

use std::process::ExitCode;

use dellbrightnessd::Options;

fn main() -> ExitCode {
    let options = match Options::parse(std::env::args().skip(1)) {
        Ok(options) => options,
        Err(usage) => {
            eprintln!("{usage}");
            return ExitCode::FAILURE;
        }
    };
    if options.check {
        println!("curve {}", options.curve);
        return ExitCode::SUCCESS;
    }
    run(options)
}

#[cfg(windows)]
fn run(options: Options) -> ExitCode {
    service::run(options)
}

#[cfg(not(windows))]
fn run(_: Options) -> ExitCode {
    eprintln!("this build of dellbrightnessd runs only on Windows; the macOS version is in Sources/");
    ExitCode::FAILURE
}
