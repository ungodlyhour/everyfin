//! What `DiscDolbyVision.kt` calls. Everything about Dolby Vision itself is in libdovi, the crate `dolby_vision`.

use std::ffi::c_void;
use std::mem::transmute;
use std::panic::catch_unwind;

use dolby_vision::rpu::ConversionMode;
use dolby_vision::rpu::dovi_rpu::DoviRpu;

// The answers, as in `DiscDolbyVision.kt`.
const UNREADABLE: i32 = -1;
const OTHER_PROFILE: i32 = -2;
const NO_ROOM: i32 = -3;

/// What a unit of kind 62 begins with in HEVC.
const HEADER: [u8; 2] = [0x7c, 0x01];

/// Where Java keeps two of its functions in the table that every call brings along. They never move:
/// <https://docs.oracle.com/en/java/javase/21/docs/specs/jni/functions.html>
const GET_DIRECT_BUFFER_ADDRESS: usize = 230;
const GET_DIRECT_BUFFER_CAPACITY: usize = 231;

type Java = *const *const [*const c_void; 232];
type Object = *mut c_void;

struct Place {
    first: *mut u8,
    length: usize,
}

/// What `buffer` has from `start` on. Nothing where that is outside of it, or Java can move it.
unsafe fn find(java: Java, buffer: Object, start: i32) -> Option<Place> {
    let functions = unsafe { &**java };
    let address: extern "system" fn(Java, Object) -> *mut u8 =
        unsafe { transmute(functions[GET_DIRECT_BUFFER_ADDRESS]) };
    let capacity: extern "system" fn(Java, Object) -> i64 =
        unsafe { transmute(functions[GET_DIRECT_BUFFER_CAPACITY]) };
    let first = address(java, buffer);
    if first.is_null() {
        return None;
    }

    let start = usize::try_from(start).ok()?;
    let length = usize::try_from(capacity(java, buffer))
        .ok()?
        .checked_sub(start)?;
    Some(Place {
        first: unsafe { first.add(start) },
        length,
    })
}

fn rewrite(unit: &[u8]) -> Result<Vec<u8>, i32> {
    if !unit.starts_with(&HEADER) {
        return Err(UNREADABLE);
    }

    let mut rpu = DoviRpu::parse_unspec62_nalu(unit).map_err(|_| UNREADABLE)?;
    if rpu.dovi_profile != 7 {
        return Err(OTHER_PROFILE);
    }

    rpu.convert_with_mode(ConversionMode::To81)
        .and_then(|()| rpu.write_hevc_unspec62_nalu())
        .map_err(|_| UNREADABLE)
}

/// Both may be the same buffer, because nothing is written before everything is read.
unsafe fn rewrite_between(from: Place, length: i32, to: Place) -> Result<i32, i32> {
    let length = usize::try_from(length).map_err(|_| NO_ROOM)?;
    if length > from.length {
        return Err(NO_ROOM);
    }

    let made = rewrite(unsafe { std::slice::from_raw_parts(from.first, length) })?;
    if made.len() > to.length {
        return Err(NO_ROOM);
    }

    unsafe { to.first.copy_from_nonoverlapping(made.as_ptr(), made.len()) };
    i32::try_from(made.len()).map_err(|_| NO_ROOM)
}

/// # Safety
/// Only for Java, which hands over its own table and two living objects.
#[unsafe(no_mangle)]
pub unsafe extern "system" fn Java_org_everyfin_DiscDolbyVision_rewrite(
    java: Java,
    _: Object,
    from: Object,
    start: i32,
    length: i32,
    to: Object,
    at: i32,
) -> i32 {
    // A fault in libdovi would otherwise end the whole app.
    catch_unwind(|| unsafe {
        let from = find(java, from, start).ok_or(NO_ROOM)?;
        let to = find(java, to, at).ok_or(NO_ROOM)?;
        rewrite_between(from, length, to)
    })
    .unwrap_or(Err(UNREADABLE))
    .unwrap_or_else(|answer| answer)
}
