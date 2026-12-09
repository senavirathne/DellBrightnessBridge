//! The laptop's own display, read through WMI: its brightness level and its brightness-change events.

use windows::Win32::System::Com::{CLSCTX_INPROC_SERVER, CoCreateInstance};
use windows::Win32::System::Variant::{VARIANT, VT_I4, VT_UI1, VariantClear};
use windows::Win32::System::Wmi::{
    IEnumWbemClassObject, IWbemClassObject, IWbemLocator, IWbemServices, WBEM_FLAG_FORWARD_ONLY,
    WBEM_FLAG_RETURN_IMMEDIATELY, WBEM_INFINITE, WbemLocator,
};
use windows::core::{BSTR, PCWSTR, Result, w};

/// A WMI connection to the namespace with the built-in display's brightness.
pub struct BuiltInDisplay {
    services: IWbemServices,
}

impl BuiltInDisplay {
    /// Needs COM initialized on the calling thread.
    pub fn connect() -> Result<Self> {
        unsafe {
            let locator: IWbemLocator = CoCreateInstance(&WbemLocator, None, CLSCTX_INPROC_SERVER)?;
            let services = locator.ConnectServer(
                &BSTR::from("ROOT\\WMI"),
                &BSTR::new(),
                &BSTR::new(),
                &BSTR::new(),
                0,
                &BSTR::new(),
                None,
            )?;
            Ok(Self { services })
        }
    }

    /// The brightness from 0 to 100, or None when there's no active built-in display.
    pub fn brightness(&self) -> Option<u8> {
        let rows = self.query("SELECT CurrentBrightness FROM WmiMonitorBrightness WHERE Active = TRUE").ok()?;
        let row = next(&rows).ok()??;
        read_u8(&row, w!("CurrentBrightness"))
    }

    /// Calls `changed` after each brightness change, until it returns false. Blocks the thread.
    pub fn watch(&self, mut changed: impl FnMut() -> bool) -> Result<()> {
        let events = unsafe {
            self.services.ExecNotificationQuery(
                &BSTR::from("WQL"),
                &BSTR::from("SELECT * FROM WmiMonitorBrightnessEvent"),
                WBEM_FLAG_FORWARD_ONLY | WBEM_FLAG_RETURN_IMMEDIATELY,
                None,
            )?
        };
        while next(&events)?.is_some() {
            if !changed() {
                break;
            }
        }
        Ok(())
    }

    fn query(&self, wql: &str) -> Result<IEnumWbemClassObject> {
        unsafe {
            self.services.ExecQuery(
                &BSTR::from("WQL"),
                &BSTR::from(wql),
                WBEM_FLAG_FORWARD_ONLY | WBEM_FLAG_RETURN_IMMEDIATELY,
                None,
            )
        }
    }
}

/// The next object, waiting as long as it takes, or None at the end.
fn next(objects: &IEnumWbemClassObject) -> Result<Option<IWbemClassObject>> {
    let mut row: [Option<IWbemClassObject>; 1] = Default::default();
    let mut returned = 0;
    unsafe { objects.Next(WBEM_INFINITE, &mut row, &mut returned).ok()? };
    let [object] = row;
    Ok(object.filter(|_| returned == 1))
}

fn read_u8(object: &IWbemClassObject, name: PCWSTR) -> Option<u8> {
    let mut value = VARIANT::default();
    unsafe {
        object.Get(name, 0, &mut value, None, None).ok()?;
        let number = {
            let value = &value.Anonymous.Anonymous;
            match value.vt {
                VT_UI1 => Some(value.Anonymous.bVal),
                VT_I4 => u8::try_from(value.Anonymous.lVal).ok(),
                _ => None,
            }
        };
        let _ = VariantClear(&mut value);
        number
    }
}
