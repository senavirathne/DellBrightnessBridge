use std::cell::RefCell;
use std::rc::Rc;

use dellbrightnessd::{BrightnessCurve, BrightnessSync, Displays};

/// The laptop's display and the Dell, as each test sets them up.
#[derive(Default)]
struct Hardware {
    builtin: Option<f64>,
    dell_answers: bool,
    writes: Vec<u8>,
    forgets: usize,
}

#[derive(Clone)]
struct FakeDisplays(Rc<RefCell<Hardware>>);

impl Displays for FakeDisplays {
    fn builtin_brightness(&mut self) -> Option<f64> {
        self.0.borrow().builtin
    }

    fn set_dell_brightness(&mut self, value: u8) -> bool {
        let mut hardware = self.0.borrow_mut();
        if hardware.dell_answers {
            hardware.writes.push(value);
        }
        hardware.dell_answers
    }

    fn forget_dell(&mut self) {
        self.0.borrow_mut().forgets += 1;
    }
}

fn displays(builtin: Option<f64>, dell_answers: bool) -> FakeDisplays {
    FakeDisplays(Rc::new(RefCell::new(Hardware { builtin, dell_answers, ..Hardware::default() })))
}

type Log = Rc<RefCell<Vec<String>>>;

fn sync(displays: &FakeDisplays, curve: BrightnessCurve) -> (BrightnessSync<FakeDisplays, impl FnMut(&str)>, Log) {
    let log = Log::default();
    let lines = log.clone();
    let sync = BrightnessSync::new(displays.clone(), curve, move |line: &str| lines.borrow_mut().push(line.to_owned()));
    (sync, log)
}

#[test]
fn writes_the_curves_value_for_the_built_in_brightness() {
    let displays = displays(Some(1.0), true);
    let (mut sync, log) = sync(&displays, BrightnessCurve::parse("0:0,0.5:15,1:80").unwrap());
    sync.refresh(0.0);
    assert_eq!(displays.0.borrow().writes, [80]);
    assert_eq!(*log.borrow(), ["Dell 80%"]);
}

#[test]
fn waits_while_there_is_no_built_in_display() {
    let displays = displays(None, true);
    let (mut sync, _) = sync(&displays, BrightnessCurve::linear());
    sync.refresh(0.0);
    assert!(displays.0.borrow().writes.is_empty());
}

#[test]
fn skips_a_brightness_the_dell_already_shows() {
    let displays = displays(Some(0.5), true);
    let (mut sync, _) = sync(&displays, BrightnessCurve::linear());
    sync.refresh(0.0);
    sync.refresh(1.0);
    assert_eq!(displays.0.borrow().writes, [50]);
}

#[test]
fn writes_the_latest_brightness_once_the_interval_passes() {
    let displays = displays(Some(0.5), true);
    let (mut sync, _) = sync(&displays, BrightnessCurve::linear());
    sync.refresh(0.0);
    displays.0.borrow_mut().builtin = Some(0.6);
    sync.refresh(0.0625);
    displays.0.borrow_mut().builtin = Some(0.7);
    sync.refresh(0.125);
    assert_eq!(sync.retry_at(), Some(0.25));
    sync.retry(0.25);
    assert_eq!(displays.0.borrow().writes, [50, 70]);
    assert_eq!(sync.retry_at(), None);
}

#[test]
fn looks_for_the_dell_again_after_it_stops_answering() {
    let displays = displays(Some(0.5), false);
    let (mut sync, _) = sync(&displays, BrightnessCurve::linear());
    sync.refresh(0.0);
    assert_eq!(displays.0.borrow().forgets, 1);
    displays.0.borrow_mut().dell_answers = true;
    sync.refresh(1.0);
    assert_eq!(displays.0.borrow().writes, [50]);
}

#[test]
fn notes_once_when_the_dell_stops_answering_and_when_it_answers_again() {
    let displays = displays(Some(0.5), false);
    let (mut sync, log) = sync(&displays, BrightnessCurve::linear());
    sync.refresh(0.0);
    sync.refresh(1.0);
    displays.0.borrow_mut().dell_answers = true;
    sync.refresh(2.0);
    assert_eq!(
        *log.borrow(),
        [
            "the Dell is not answering over DDC/CI; retrying on the next change",
            "the Dell is answering again",
            "Dell 50%",
        ]
    );
}

#[test]
fn finds_the_dell_again_and_rewrites_when_displays_change() {
    let displays = displays(Some(0.5), true);
    let (mut sync, _) = sync(&displays, BrightnessCurve::linear());
    sync.refresh(0.0);
    sync.displays_changed(1.0);
    assert_eq!(displays.0.borrow().forgets, 1);
    assert_eq!(displays.0.borrow().writes, [50, 50]);
}
