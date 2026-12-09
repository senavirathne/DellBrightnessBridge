use crate::BrightnessCurve;
use crate::write_planner::{Action, WritePlanner};

/// What the sync needs from the system.
pub trait Displays {
    /// The built-in display's brightness from 0 to 1, or None when there's none to follow.
    fn builtin_brightness(&mut self) -> Option<f64>;
    /// Sets the Dell's brightness from 0 to 100, finding the Dell first if needed.
    /// Returns false if no Dell answered.
    fn set_dell_brightness(&mut self, value: u8) -> bool;
    /// Forgets the Dell, so the next write looks for it again.
    fn forget_dell(&mut self);
}

/// Copies the built-in display's brightness to the Dell through the curve, at most four
/// writes a second. Times are in seconds on a steady clock; `log` receives status lines.
pub struct BrightnessSync<D, L> {
    displays: D,
    curve: BrightnessCurve,
    planner: WritePlanner,
    retry_at: Option<f64>,
    failing: bool,
    log: L,
}

impl<D: Displays, L: FnMut(&str)> BrightnessSync<D, L> {
    pub fn new(displays: D, curve: BrightnessCurve, log: L) -> Self {
        Self { displays, curve, planner: WritePlanner::new(0.25), retry_at: None, failing: false, log }
    }

    /// The built-in display's brightness changed, or may have: follow it.
    pub fn refresh(&mut self, now: f64) {
        let Some(brightness) = self.displays.builtin_brightness() else { return };
        let action = self.planner.target(self.curve.dell_brightness(brightness), now);
        self.perform(action, now);
    }

    /// A display was added or removed, or the PC woke: find the Dell again and rewrite its brightness.
    pub fn displays_changed(&mut self, now: f64) {
        self.displays.forget_dell();
        self.planner.invalidate();
        self.refresh(now);
    }

    /// When the waiting write is due, if one is waiting.
    pub fn retry_at(&self) -> Option<f64> {
        self.retry_at
    }

    /// Performs the waiting write.
    pub fn retry(&mut self, now: f64) {
        self.retry_at = None;
        let action = self.planner.next(now);
        self.perform(action, now);
    }

    fn perform(&mut self, action: Action, now: f64) {
        match action {
            Action::Skip => {}
            Action::Write(value) => self.write(value),
            Action::Retry { after } => {
                self.retry_at.get_or_insert(now + after);
            }
        }
    }

    fn write(&mut self, value: u8) {
        if self.displays.set_dell_brightness(value) {
            if self.failing {
                (self.log)("the Dell is answering again");
            }
            self.failing = false;
            (self.log)(&format!("Dell {value}%"));
        } else {
            self.planner.invalidate();
            self.displays.forget_dell();
            if !self.failing {
                (self.log)("the Dell is not answering over DDC/CI; retrying on the next change");
            }
            self.failing = true;
        }
    }
}
