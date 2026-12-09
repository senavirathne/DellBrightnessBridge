use std::fmt;

use crate::BrightnessCurve;

/// The command line: `dellbrightnessd [--curve laptop:dell,...] [--check]`.
#[derive(Clone, Debug, PartialEq)]
pub struct Options {
    pub curve: BrightnessCurve,
    /// Print the settings and exit, so install.ps1 can validate options before saving them.
    pub check: bool,
}

/// The options were wrong. Displays the usage.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Usage;

impl Options {
    pub fn parse<I, S>(arguments: I) -> Result<Self, Usage>
    where
        I: IntoIterator<Item = S>,
        S: AsRef<str>,
    {
        let mut options = Self { curve: BrightnessCurve::linear(), check: false };
        let mut arguments = arguments.into_iter();
        while let Some(argument) = arguments.next() {
            match argument.as_ref() {
                "--check" => options.check = true,
                "--curve" => {
                    let text = arguments.next().ok_or(Usage)?;
                    options.curve = BrightnessCurve::parse(text.as_ref()).ok_or(Usage)?;
                }
                _ => return Err(Usage),
            }
        }
        Ok(options)
    }
}

impl fmt::Display for Usage {
    fn fmt(&self, formatter: &mut fmt::Formatter) -> fmt::Result {
        formatter.write_str(
            "usage: dellbrightnessd [--curve laptop:dell,...] [--check], for example --curve 0:0,0.5:20,1:100",
        )
    }
}
