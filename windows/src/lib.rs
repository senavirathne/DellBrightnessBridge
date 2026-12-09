//! The parts of dellbrightnessd for Windows that don't call Windows: the brightness curve, the write
//! planner, the sync between the two displays and the options. They build and test on any platform.

mod brightness_curve;
mod brightness_sync;
mod options;
pub mod write_planner;

pub use brightness_curve::BrightnessCurve;
pub use brightness_sync::{BrightnessSync, Displays};
pub use options::{Options, Usage};
pub use write_planner::WritePlanner;
