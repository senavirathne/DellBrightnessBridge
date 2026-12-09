//! DDC/CI to the external display, through the Monitor Configuration API in dxva2.dll.

use windows::Win32::Devices::Display::{
    DISPLAYCONFIG_DEVICE_INFO_GET_SOURCE_NAME, DISPLAYCONFIG_DEVICE_INFO_HEADER, DISPLAYCONFIG_MODE_INFO,
    DISPLAYCONFIG_OUTPUT_TECHNOLOGY_DISPLAYPORT_EMBEDDED, DISPLAYCONFIG_OUTPUT_TECHNOLOGY_INTERNAL,
    DISPLAYCONFIG_OUTPUT_TECHNOLOGY_UDI_EMBEDDED, DISPLAYCONFIG_PATH_INFO, DISPLAYCONFIG_SOURCE_DEVICE_NAME,
    DestroyPhysicalMonitor, DisplayConfigGetDeviceInfo, GetDisplayConfigBufferSizes,
    GetNumberOfPhysicalMonitorsFromHMONITOR, GetPhysicalMonitorsFromHMONITOR, GetVCPFeatureAndVCPFeatureReply,
    PHYSICAL_MONITOR, QDC_ONLY_ACTIVE_PATHS, QueryDisplayConfig, SetVCPFeature,
};
use windows::Win32::Foundation::{HANDLE, LPARAM, RECT};
use windows::Win32::Graphics::Gdi::{EnumDisplayMonitors, GetMonitorInfoW, HDC, HMONITOR, MONITORINFOEXW};
use windows::core::BOOL;

/// VCP code 0x10: brightness.
const BRIGHTNESS: u8 = 0x10;

/// A display's GDI name, such as \\.\DISPLAY1.
type DeviceName = [u16; 32];

/// One physical monitor. Its handle is released when the channel is dropped.
pub struct DdcChannel {
    monitor: HANDLE,
}

impl DdcChannel {
    /// The first monitor, other than the laptop's own panel, that answers a brightness read.
    pub fn first_answering() -> Option<Self> {
        let internal = internal_device_names();
        display_monitors()
            .into_iter()
            .filter(|&display| device_name(display).is_none_or(|name| !internal.contains(&name)))
            .flat_map(physical_monitors)
            .find(|channel| channel.reads_brightness())
    }

    pub fn write_brightness(&self, value: u8) -> bool {
        unsafe { SetVCPFeature(self.monitor, BRIGHTNESS, u32::from(value)) != 0 }
    }

    fn reads_brightness(&self) -> bool {
        let mut current = 0;
        unsafe { GetVCPFeatureAndVCPFeatureReply(self.monitor, BRIGHTNESS, None, &mut current, None) != 0 }
    }
}

impl Drop for DdcChannel {
    fn drop(&mut self) {
        let _ = unsafe { DestroyPhysicalMonitor(self.monitor) };
    }
}

fn display_monitors() -> Vec<HMONITOR> {
    unsafe extern "system" fn add(display: HMONITOR, _: HDC, _: *mut RECT, list: LPARAM) -> BOOL {
        unsafe { (*(list.0 as *mut Vec<HMONITOR>)).push(display) };
        true.into()
    }
    let mut displays: Vec<HMONITOR> = Vec::new();
    let list = LPARAM(&mut displays as *mut Vec<HMONITOR> as isize);
    let _ = unsafe { EnumDisplayMonitors(None, None, Some(add), list) };
    displays
}

fn physical_monitors(display: HMONITOR) -> Vec<DdcChannel> {
    let mut count = 0;
    if unsafe { GetNumberOfPhysicalMonitorsFromHMONITOR(display, &mut count) }.is_err() {
        return Vec::new();
    }
    let mut monitors = vec![PHYSICAL_MONITOR::default(); count as usize];
    if unsafe { GetPhysicalMonitorsFromHMONITOR(display, &mut monitors) }.is_err() {
        return Vec::new();
    }
    monitors.into_iter().map(|monitor| DdcChannel { monitor: monitor.hPhysicalMonitor }).collect()
}

fn device_name(display: HMONITOR) -> Option<DeviceName> {
    let mut info = MONITORINFOEXW::default();
    info.monitorInfo.cbSize = size_of::<MONITORINFOEXW>() as u32;
    unsafe { GetMonitorInfoW(display, &mut info.monitorInfo) }.as_bool().then_some(info.szDevice)
}

/// The GDI names of the displays that show on the laptop's own panel.
fn internal_device_names() -> Vec<DeviceName> {
    let (mut path_count, mut mode_count) = (0, 0);
    if unsafe { GetDisplayConfigBufferSizes(QDC_ONLY_ACTIVE_PATHS, &mut path_count, &mut mode_count) }.is_err() {
        return Vec::new();
    }
    let mut paths = vec![DISPLAYCONFIG_PATH_INFO::default(); path_count as usize];
    let mut modes = vec![DISPLAYCONFIG_MODE_INFO::default(); mode_count as usize];
    let result = unsafe {
        QueryDisplayConfig(
            QDC_ONLY_ACTIVE_PATHS,
            &mut path_count,
            paths.as_mut_ptr(),
            &mut mode_count,
            modes.as_mut_ptr(),
            None,
        )
    };
    if result.is_err() {
        return Vec::new();
    }
    paths.truncate(path_count as usize);
    paths.iter().filter(|path| shows_on_internal_panel(path)).filter_map(source_name).collect()
}

fn shows_on_internal_panel(path: &DISPLAYCONFIG_PATH_INFO) -> bool {
    matches!(
        path.targetInfo.outputTechnology,
        DISPLAYCONFIG_OUTPUT_TECHNOLOGY_INTERNAL
            | DISPLAYCONFIG_OUTPUT_TECHNOLOGY_DISPLAYPORT_EMBEDDED
            | DISPLAYCONFIG_OUTPUT_TECHNOLOGY_UDI_EMBEDDED
    )
}

fn source_name(path: &DISPLAYCONFIG_PATH_INFO) -> Option<DeviceName> {
    let mut source = DISPLAYCONFIG_SOURCE_DEVICE_NAME {
        header: DISPLAYCONFIG_DEVICE_INFO_HEADER {
            r#type: DISPLAYCONFIG_DEVICE_INFO_GET_SOURCE_NAME,
            size: size_of::<DISPLAYCONFIG_SOURCE_DEVICE_NAME>() as u32,
            adapterId: path.sourceInfo.adapterId,
            id: path.sourceInfo.id,
        },
        ..Default::default()
    };
    (unsafe { DisplayConfigGetDeviceInfo(&mut source.header) } == 0).then_some(source.viewGdiDeviceName)
}
