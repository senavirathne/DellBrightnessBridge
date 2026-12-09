use dellbrightnessd::WritePlanner;
use dellbrightnessd::write_planner::Action;

#[test]
fn writes_the_first_target_at_once() {
    let mut planner = WritePlanner::new(0.25);
    assert_eq!(planner.target(40, 0.0), Action::Write(40));
}

#[test]
fn skips_a_value_the_dell_already_shows() {
    let mut planner = WritePlanner::new(0.25);
    planner.target(40, 0.0);
    assert_eq!(planner.target(40, 1.0), Action::Skip);
}

#[test]
fn writes_only_the_latest_value_after_the_interval() {
    let mut planner = WritePlanner::new(0.25);
    planner.target(40, 0.0);
    assert_eq!(planner.target(41, 0.0625), Action::Retry { after: 0.1875 });
    assert_eq!(planner.target(42, 0.125), Action::Retry { after: 0.125 });
    assert_eq!(planner.next(0.25), Action::Write(42));
}

#[test]
fn drops_a_change_that_comes_back_within_the_interval() {
    let mut planner = WritePlanner::new(0.25);
    planner.target(40, 0.0);
    planner.target(41, 0.0625);
    planner.target(40, 0.125);
    assert_eq!(planner.next(0.25), Action::Skip);
}

#[test]
fn writes_again_after_invalidate() {
    let mut planner = WritePlanner::new(0.25);
    planner.target(40, 0.0);
    planner.invalidate();
    assert_eq!(planner.target(40, 1.0), Action::Write(40));
}

#[test]
fn retries_a_failed_write_after_the_interval() {
    let mut planner = WritePlanner::new(0.25);
    planner.target(40, 0.0);
    planner.invalidate();
    assert_eq!(planner.next(0.125), Action::Retry { after: 0.125 });
    assert_eq!(planner.next(0.25), Action::Write(40));
}
