use std::fmt;

/// Maps the built-in display's brightness (0 to 1) to the Dell's (0 to 100)
/// by interpolating between calibration points.
#[derive(Clone, Debug, PartialEq)]
pub struct BrightnessCurve {
    points: Vec<Point>,
}

#[derive(Clone, Copy, Debug, PartialEq)]
struct Point {
    builtin: f64,
    dell: u8,
}

impl BrightnessCurve {
    /// The Dell follows the built-in display percentage for percentage.
    pub fn linear() -> Self {
        Self { points: vec![Point { builtin: 0.0, dell: 0 }, Point { builtin: 1.0, dell: 100 }] }
    }

    /// Parses comma-separated `builtin:dell` pairs, such as "0:0, 0.5:20, 1:100". Needs at least two
    /// points, in increasing `builtin` order, with `builtin` in 0 to 1 and `dell` in 0 to 100.
    pub fn parse(text: &str) -> Option<Self> {
        let mut points = Vec::new();
        // Empty pieces are skipped, as Swift's split does, so both builds accept the same curves.
        for pair in text.split(',').filter(|piece| !piece.is_empty()) {
            let fields: Vec<&str> = pair.split(':').filter(|piece| !piece.is_empty()).map(str::trim).collect();
            let [builtin, dell] = fields[..] else { return None };
            points.push(Point { builtin: builtin.parse().ok()?, dell: dell.parse().ok()? });
        }
        let valid = points.len() >= 2
            && points.windows(2).all(|pair| pair[0].builtin < pair[1].builtin)
            && points.iter().all(|point| (0.0..=1.0).contains(&point.builtin) && point.dell <= 100);
        valid.then_some(Self { points })
    }

    /// Brightness outside the curve's range takes the nearest end point.
    pub fn dell_brightness(&self, builtin: f64) -> u8 {
        let Some(upper) = self.points.iter().position(|point| point.builtin >= builtin) else {
            return self.points[self.points.len() - 1].dell;
        };
        if upper == 0 {
            return self.points[0].dell;
        }
        let (below, above) = (self.points[upper - 1], self.points[upper]);
        let fraction = (builtin - below.builtin) / (above.builtin - below.builtin);
        (f64::from(below.dell) + fraction * (f64::from(above.dell) - f64::from(below.dell))).round() as u8
    }
}

/// The curve in `--curve` syntax.
impl fmt::Display for BrightnessCurve {
    fn fmt(&self, formatter: &mut fmt::Formatter) -> fmt::Result {
        let pairs: Vec<String> = self.points.iter().map(|point| format!("{}:{}", point.builtin, point.dell)).collect();
        formatter.write_str(&pairs.join(","))
    }
}
