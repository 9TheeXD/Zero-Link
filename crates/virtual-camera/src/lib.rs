//! A virtual camera of Windows 11: a media source that the camera service of Windows loads. It shows
//! what the app puts into the memory that both share, and can do nothing else.
#![cfg(windows)]
mod shared;
mod source;
#[cfg(test)]
mod tests;

use source::Activate;
use std::ffi::c_void;
use std::sync::atomic::{AtomicUsize, Ordering::Relaxed};
use windows::Win32::Foundation::{
    CLASS_E_CLASSNOTAVAILABLE, CLASS_E_NOAGGREGATION, E_POINTER, S_FALSE, S_OK,
};
use windows::Win32::System::Com::{IClassFactory, IClassFactory_Impl};
use windows::core::{BOOL, GUID, HRESULT, IUnknown, Interface, Ref, Result, implement};

/// Windows unloads this once nothing is alive, or an update could not replace it.
static ALIVE: AtomicUsize = AtomicUsize::new(0);

struct Alive;

impl Alive {
    fn new() -> Self {
        ALIVE.fetch_add(1, Relaxed);
        Self
    }
}

impl Drop for Alive {
    fn drop(&mut self) {
        ALIVE.fetch_sub(1, Relaxed);
    }
}

#[implement(IClassFactory)]
struct Factory(#[allow(dead_code)] Alive);

impl IClassFactory_Impl for Factory_Impl {
    fn CreateInstance(
        &self,
        outer: Ref<IUnknown>,
        id: *const GUID,
        object: *mut *mut c_void,
    ) -> Result<()> {
        if object.is_null() || id.is_null() {
            return Err(E_POINTER.into());
        }
        // SAFETY: COM passes a place for a pointer.
        unsafe { object.write(std::ptr::null_mut()) };
        if outer.is_some() {
            return Err(CLASS_E_NOAGGREGATION.into());
        }
        let unknown: IUnknown = Activate::new()?.into();
        unsafe { unknown.query(id, object) }.ok()
    }

    fn LockServer(&self, lock: BOOL) -> Result<()> {
        if lock.as_bool() {
            ALIVE.fetch_add(1, Relaxed);
        } else {
            ALIVE.fetch_sub(1, Relaxed);
        }
        Ok(())
    }
}

/// # Safety
/// COM calls it, with valid pointers.
#[unsafe(no_mangle)]
unsafe extern "system" fn DllGetClassObject(
    class: *const GUID,
    id: *const GUID,
    object: *mut *mut c_void,
) -> HRESULT {
    if class.is_null() || id.is_null() || object.is_null() {
        return E_POINTER;
    }
    unsafe {
        object.write(std::ptr::null_mut());
        if *class != shared::CLASS {
            return CLASS_E_CLASSNOTAVAILABLE;
        }
        let unknown: IUnknown = Factory(Alive::new()).into();
        unknown.query(id, object)
    }
}

#[unsafe(no_mangle)]
extern "system" fn DllCanUnloadNow() -> HRESULT {
    if ALIVE.load(Relaxed) == 0 {
        S_OK
    } else {
        S_FALSE
    }
}
