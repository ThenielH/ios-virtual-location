pub mod ddi;
pub mod fsutil;
pub mod ios_location;
pub mod logger;
pub mod wg_loopback;

use std::ffi::{CStr, CString};
use std::os::raw::c_char;
use std::path::Path;

use crate::ios_location::{MAX_PAIRING_FILE_BYTES, engine, init_engine};
use crate::logger::{get_logs_json, log_info};

/// # Safety
/// `ptr` must be null or point to a NUL-terminated string that outlives `'a`.
unsafe fn cstr_to_str<'a>(ptr: *const c_char) -> Option<&'a str> {
    if ptr.is_null() {
        return None;
    }
    unsafe { CStr::from_ptr(ptr) }.to_str().ok()
}

fn into_c_string(s: String) -> *mut c_char {
    CString::new(s)
        .unwrap_or_else(|_| CString::new("").unwrap())
        .into_raw()
}

/// # Safety
/// `data_dir` must be null or a valid NUL-terminated C string.
#[no_mangle]
pub unsafe extern "C" fn pinlock_init(data_dir: *const c_char) -> i32 {
    let Some(dir) = (unsafe { cstr_to_str(data_dir) }) else {
        return -1;
    };
    match init_engine(Path::new(dir)) {
        Ok(()) => 0,
        Err(e) => {
            log_info(format!("init error: {e}"));
            -1
        }
    }
}

#[no_mangle]
pub extern "C" fn pinlock_has_pairing_file() -> i32 {
    match engine() {
        Ok(e) => i32::from(e.has_pairing_file()),
        Err(_) => 0,
    }
}

/// # Safety
/// `bytes` must be null or point to at least `len` readable bytes.
#[no_mangle]
pub unsafe extern "C" fn pinlock_save_pairing_file(bytes: *const u8, len: usize) -> i32 {
    if bytes.is_null() || len == 0 {
        return -1;
    }
    if len > MAX_PAIRING_FILE_BYTES {
        log_info(format!("save_pairing_file error: file too large ({len} bytes)"));
        return -1;
    }
    let slice = unsafe { std::slice::from_raw_parts(bytes, len) };
    match engine().and_then(|e| e.save_pairing_file(slice)) {
        Ok(()) => 0,
        Err(err) => {
            log_info(format!("save_pairing_file error: {err}"));
            -1
        }
    }
}

#[no_mangle]
pub extern "C" fn pinlock_get_wg_config() -> *mut c_char {
    match engine() {
        Ok(e) => into_c_string(e.get_wg_config()),
        Err(_) => into_c_string(String::new()),
    }
}

#[no_mangle]
pub extern "C" fn pinlock_get_clash_mi_config() -> *mut c_char {
    match engine() {
        Ok(e) => into_c_string(e.get_clash_mi_config()),
        Err(_) => into_c_string(String::new()),
    }
}

/// # Safety
/// `device_ip` must be null or a valid NUL-terminated C string.
#[no_mangle]
pub unsafe extern "C" fn pinlock_set_config(device_ip: *const c_char, use_internal_wg: i32) -> i32 {
    let Some(ip) = (unsafe { cstr_to_str(device_ip) }) else {
        return -1;
    };
    match engine().and_then(|e| e.set_config(ip, use_internal_wg != 0)) {
        Ok(()) => 0,
        Err(err) => {
            log_info(format!("set_config error: {err}"));
            -1
        }
    }
}

#[no_mangle]
pub extern "C" fn pinlock_set_rp_port(port: u16) -> i32 {
    match engine().and_then(|e| e.set_rp_port(port)) {
        Ok(()) => 0,
        Err(err) => {
            log_info(format!("set_rp_port error: {err}"));
            -1
        }
    }
}

#[no_mangle]
pub extern "C" fn pinlock_pair_on_device() -> i32 {
    match engine().and_then(|e| e.pair_on_device()) {
        Ok(()) => 0,
        Err(err) => {
            log_info(format!("pair_on_device error: {err}"));
            -1
        }
    }
}

#[no_mangle]
pub extern "C" fn pinlock_start_wg() -> i32 {
    match engine().and_then(|e| e.start_wg()) {
        Ok(()) => 0,
        Err(err) => {
            log_info(format!("start_wg error: {err}"));
            -1
        }
    }
}

#[no_mangle]
pub extern "C" fn pinlock_stop_wg() -> i32 {
    match engine().and_then(|e| e.stop_wg()) {
        Ok(()) => 0,
        Err(err) => {
            log_info(format!("stop_wg error: {err}"));
            -1
        }
    }
}

#[no_mangle]
pub extern "C" fn pinlock_lock_location(lat: f64, lng: f64) -> i32 {
    match engine().and_then(|e| e.lock_location(lat, lng)) {
        Ok(()) => 0,
        Err(err) => {
            log_info(format!("lock_location error: {err}"));
            -1
        }
    }
}

#[no_mangle]
pub extern "C" fn pinlock_reset_location() -> i32 {
    match engine().and_then(|e| e.reset_location()) {
        Ok(()) => 0,
        Err(err) => {
            log_info(format!("reset_location error: {err}"));
            -1
        }
    }
}

#[no_mangle]
pub extern "C" fn pinlock_reset_location_with_anchor(
    _lat: f64,
    _lng: f64,
    _has_anchor: i32,
) -> i32 {
    pinlock_reset_location()
}

#[no_mangle]
pub extern "C" fn pinlock_nudge_reconnect() -> i32 {
    match engine().and_then(|e| e.nudge_reconnect()) {
        Ok(()) => 0,
        Err(err) => {
            log_info(format!("nudge_reconnect error: {err}"));
            -1
        }
    }
}

#[no_mangle]
pub extern "C" fn pinlock_download_ddi() -> i32 {
    match engine().and_then(|e| e.download_ddi()) {
        Ok(()) => 0,
        Err(err) => {
            log_info(format!("download_ddi error: {err}"));
            -1
        }
    }
}

#[no_mangle]
pub extern "C" fn pinlock_has_cached_ddi() -> i32 {
    match engine() {
        Ok(e) => i32::from(e.has_cached_ddi()),
        Err(_) => 0,
    }
}

#[no_mangle]
pub extern "C" fn pinlock_get_status_json() -> *mut c_char {
    match engine() {
        Ok(e) => into_c_string(e.status_json()),
        Err(_) => into_c_string("{\"state\":\"uninitialized\"}".to_string()),
    }
}

#[no_mangle]
pub extern "C" fn pinlock_get_logs_json() -> *mut c_char {
    into_c_string(get_logs_json())
}

/// # Safety
/// `ptr` must be null or a pointer previously returned by a `pinlock_*` string function,
/// and must not be used again after this call.
#[no_mangle]
pub unsafe extern "C" fn pinlock_free_string(ptr: *mut c_char) {
    if !ptr.is_null() {
        unsafe {
            let _ = CString::from_raw(ptr);
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn save_pairing_file_rejects_null_empty_and_oversized_input() {
        unsafe {
            assert_eq!(pinlock_save_pairing_file(std::ptr::null(), 10), -1);
            let small = [0u8; 4];
            assert_eq!(pinlock_save_pairing_file(small.as_ptr(), 0), -1);
            // Oversized input is rejected before the buffer is ever read.
            assert_eq!(pinlock_save_pairing_file(small.as_ptr(), MAX_PAIRING_FILE_BYTES + 1), -1);
        }
    }
}
