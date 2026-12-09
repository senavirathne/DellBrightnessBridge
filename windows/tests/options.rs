use dellbrightnessd::{BrightnessCurve, Options, Usage};

#[test]
fn defaults_to_the_same_percentage() {
    let options = Options::parse([""; 0]).unwrap();
    assert_eq!(options.curve, BrightnessCurve::linear());
    assert!(!options.check);
}

#[test]
fn reads_the_curve_and_check() {
    let options = Options::parse(["--curve", "0:0,0.5:20,1:100", "--check"]).unwrap();
    assert_eq!(options.curve.to_string(), "0:0,0.5:20,1:100");
    assert!(options.check);
}

#[test]
fn rejects_wrong_options() {
    for arguments in [&["--curve"][..], &["--curve", "bad"], &["--ignore-manual"], &["curve"]] {
        assert_eq!(Options::parse(arguments), Err(Usage), "{arguments:?}");
    }
}

#[test]
fn usage_shows_an_example() {
    assert_eq!(
        Usage.to_string(),
        "usage: dellbrightnessd [--curve laptop:dell,...] [--check], for example --curve 0:0,0.5:20,1:100"
    );
}
