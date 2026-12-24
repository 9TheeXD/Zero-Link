//! Load and temperature from the library of NVIDIA's own driver, which tells the kernel neither.
use std::ffi::{CStr, c_int, c_uint, c_void};
use std::mem::transmute;
use std::ptr::null_mut;

type Plain = unsafe extern "C" fn() -> c_int;
type Count = unsafe extern "C" fn(*mut c_uint) -> c_int;
type ByIndex = unsafe extern "C" fn(c_uint, *mut *mut c_void) -> c_int;
type Load = unsafe extern "C" fn(*mut c_void, *mut [c_uint; 2]) -> c_int;
type Heat = unsafe extern "C" fn(*mut c_void, c_uint, *mut c_uint) -> c_int;

pub struct Nvidia {
    load: Load,
    temperature: Heat,
    shutdown: Plain,
    cards: Vec<*mut c_void>,
}

// SAFETY: the library can be called from any thread, and its handles are good on all of them.
unsafe impl Send for Nvidia {}

impl Nvidia {
    pub fn open() -> Option<Self> {
        // SAFETY: the signatures are those of nvml.h. The library stays loaded.
        unsafe {
            let library = libc::dlopen(c"libnvidia-ml.so.1".as_ptr(), libc::RTLD_NOW);
            if library.is_null() {
                return None;
            }
            let find = |name: &CStr| {
                let found = libc::dlsym(library, name.as_ptr());
                (!found.is_null()).then_some(found)
            };
            let init = transmute::<*mut c_void, Plain>(find(c"nvmlInit_v2")?);
            let count = transmute::<*mut c_void, Count>(find(c"nvmlDeviceGetCount_v2")?);
            let by_index =
                transmute::<*mut c_void, ByIndex>(find(c"nvmlDeviceGetHandleByIndex_v2")?);
            let mut nvidia = Self {
                load: transmute::<*mut c_void, Load>(find(c"nvmlDeviceGetUtilizationRates")?),
                temperature: transmute::<*mut c_void, Heat>(find(c"nvmlDeviceGetTemperature")?),
                shutdown: transmute::<*mut c_void, Plain>(find(c"nvmlShutdown")?),
                cards: vec![],
            };
            if init() != 0 {
                // It would shut down what is not up.
                std::mem::forget(nvidia);
                return None;
            }
            let mut cards = 0;
            count(&mut cards);
            for index in 0..cards {
                let mut card = null_mut();
                if by_index(index, &mut card) == 0 {
                    nvidia.cards.push(card);
                }
            }
            Some(nvidia)
        }
    }

    /// Percent, and degrees Celsius, of each card that tells.
    pub fn read(&self) -> (Vec<u32>, Vec<i32>) {
        let (mut loads, mut temperatures) = (vec![], vec![]);
        for card in &self.cards {
            // SAFETY: as in `open`.
            unsafe {
                let mut load = [0; 2]; // of the card, and of its memory
                if (self.load)(*card, &mut load) == 0 {
                    loads.push(load[0]);
                }
                let mut celsius = 0;
                if (self.temperature)(*card, 0, &mut celsius) == 0 {
                    temperatures.push(celsius as i32);
                }
            }
        }
        (loads, temperatures)
    }
}

impl Drop for Nvidia {
    fn drop(&mut self) {
        // SAFETY: as in `open`. The driver counts how often it was opened.
        unsafe { (self.shutdown)() };
    }
}
