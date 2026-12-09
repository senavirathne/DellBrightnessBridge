//! Status lines, with the local time, in dellbrightnessd.log next to the program, and on standard
//! output when there is one. The log starts empty at each launch and never passes 1 MB.

use std::fs::{self, OpenOptions};
use std::io::Write;
use std::path::PathBuf;

use windows::Win32::System::SystemInformation::GetLocalTime;

const LIMIT: u64 = 1_000_000;

/// Empties the log.
pub fn start() {
    if let Some(path) = path() {
        let _ = fs::write(path, "");
    }
}

pub fn note(message: &str) {
    let time = unsafe { GetLocalTime() };
    let line = format!(
        "{:04}-{:02}-{:02} {:02}:{:02}:{:02} {message}\n",
        time.wYear, time.wMonth, time.wDay, time.wHour, time.wMinute, time.wSecond
    );
    print!("{line}");
    let Some(path) = path() else { return };
    if fs::metadata(&path).is_ok_and(|file| file.len() > LIMIT) {
        let _ = fs::write(&path, "");
    }
    if let Ok(mut file) = OpenOptions::new().create(true).append(true).open(path) {
        let _ = file.write_all(line.as_bytes());
    }
}

fn path() -> Option<PathBuf> {
    Some(std::env::current_exe().ok()?.with_file_name("dellbrightnessd.log"))
}
