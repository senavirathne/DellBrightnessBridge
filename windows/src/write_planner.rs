/// Decides when to write the Dell's brightness: never a value it already shows,
/// at most once per interval, and always the latest value once changes stop.
pub struct WritePlanner {
    interval: f64,
    latest: Option<u8>,
    written: Option<u8>,
    written_at: Option<f64>,
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Action {
    Skip,
    Write(u8),
    /// Call `next` after this many seconds.
    Retry {
        after: f64,
    },
}

impl WritePlanner {
    pub fn new(interval: f64) -> Self {
        Self { interval, latest: None, written: None, written_at: None }
    }

    /// Records a new target brightness and says what to do now. Times are in seconds.
    pub fn target(&mut self, value: u8, now: f64) -> Action {
        self.latest = Some(value);
        self.next(now)
    }

    /// Says what to do now for the latest target.
    pub fn next(&mut self, now: f64) -> Action {
        let Some(target) = self.latest else { return Action::Skip };
        if self.written == Some(target) {
            return Action::Skip;
        }
        if let Some(last) = self.written_at
            && now - last < self.interval
        {
            return Action::Retry { after: self.interval - (now - last) };
        }
        self.written = Some(target);
        self.written_at = Some(now);
        Action::Write(target)
    }

    /// Forgets what the Dell shows, so the next target is written even if unchanged.
    pub fn invalidate(&mut self) {
        self.written = None;
    }
}
