use dellbrightnessd::BrightnessCurve;

fn curve(text: &str) -> BrightnessCurve {
    BrightnessCurve::parse(text).expect("a valid curve")
}

#[test]
fn linear_curve_keeps_the_percentage() {
    let linear = BrightnessCurve::linear();
    assert_eq!(linear.dell_brightness(0.0), 0);
    assert_eq!(linear.dell_brightness(0.5), 50);
    assert_eq!(linear.dell_brightness(1.0), 100);
}

#[test]
fn rounds_to_the_nearest_percent() {
    assert_eq!(BrightnessCurve::linear().dell_brightness(0.4756), 48);
}

#[test]
fn interpolates_between_points() {
    let curve = curve("0:0,0.5:10,1:100");
    assert_eq!(curve.dell_brightness(0.25), 5);
    assert_eq!(curve.dell_brightness(0.75), 55);
}

#[test]
fn holds_the_end_values_outside_the_curve() {
    let curve = curve("0.2:10,0.8:60");
    assert_eq!(curve.dell_brightness(0.0), 10);
    assert_eq!(curve.dell_brightness(1.0), 60);
}

#[test]
fn parses_pairs_with_spaces() {
    assert_eq!(BrightnessCurve::parse("0:0, 1:100"), Some(BrightnessCurve::linear()));
}

#[test]
fn rejects_invalid_curves() {
    for text in ["", "0:0", "1:0,0:100", "0:0,0:50", "0:0,1:101", "0:0,1.5:100", "a:b,1:100", "0:0;1:100"] {
        assert_eq!(BrightnessCurve::parse(text), None, "{text:?}");
    }
}

#[test]
fn describes_itself_in_curve_syntax() {
    assert_eq!(BrightnessCurve::linear().to_string(), "0:0,1:100");
    assert_eq!(curve("0:0,0.5:15,1:80").to_string(), "0:0,0.5:15,1:80");
}
