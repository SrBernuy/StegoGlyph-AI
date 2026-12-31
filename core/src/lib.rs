//! StegoGlyph 14. Small native API for the offline Flutter clients.
mod detail;
mod language;
mod models;
mod packet;
mod words;

use image::{DynamicImage, ImageDecoder, ImageEncoder, ImageFormat, ImageReader, RgbImage};
use serde_json::json;
use std::ffi::{CStr, c_char};
use std::io::Cursor;
use zeroize::Zeroize;
pub type Result<T> = std::result::Result<T, &'static str>;
const INVALID: &str = "Could not verify the message. Check the password or try the original PNG.";
const BAD_IMAGE: &str = "Choose a valid PNG, JPEG or HEIC photo.";
const TOO_BIG: &str = "Choose a photo up to 50 megapixels.";
const LARGE_FILE: &str = "Choose a file up to 128 MiB.";
const MEMORY: &str = "Not enough memory for this photo. Close other apps or choose a smaller one.";
const NO_MESSAGE: &str = "No readable V14 message found. Try the original PNG.";
const RESIZED: &str =
    "No readable message after resizing. Ask the sender for the original PNG as a file.";
const MIB: usize = 1024 * 1024;
const MAX_FILE: usize = 128 * MIB;

fn dimensions(w: u32, h: u32) -> Result<()> {
    if w < 16 || h < 16 || w.max(h) > w.min(h).saturating_mul(3) {
        return Err("Choose a photo with an aspect ratio between 1:3 and 3:1.");
    }
    if u64::from(w) * u64::from(h) > 50_000_000 {
        return Err(TOO_BIG);
    }
    Ok(())
}
#[derive(Clone, Copy)]
struct Import {
    budget: usize,
    reading: bool,
}

impl Import {
    // Include the encoded file, image buffers, resize workspace and a reserve.
    // Check dimensions before allocating the full raster.
    fn check(&self, len: usize, w: u32, h: u32, heic: bool) -> Result<()> {
        dimensions(w, h)?;
        let pixels = w as u64 * h as u64;
        let raster = pixels * if heic { 18 } else { 8 };
        let scale = if w.min(h) == 1024 {
            0
        } else {
            let long = w.max(h) as u64;
            3 * pixels + 16 * long * 1025
        };
        let need = len as u64 + raster.max(scale) + (96 * MIB) as u64;
        if need > self.budget as u64 {
            return Err(MEMORY);
        }
        Ok(())
    }
}

fn load(bytes: &[u8]) -> Result<RgbImage> {
    load_with(
        bytes,
        Import {
            budget: usize::MAX,
            reading: false,
        },
    )
}
fn load_with(bytes: &[u8], import: Import) -> Result<RgbImage> {
    if bytes.len() > MAX_FILE {
        return Err(LARGE_FILE);
    }
    if bytes.get(4..8) == Some(b"ftyp") {
        let p = heic_decoder::probe(bytes).map_err(|_| BAD_IMAGE)?;
        import.check(bytes.len(), p.width as u32, p.height as u32, true)?;
        if p.coded_width.saturating_mul(p.coded_height) > 50_000_000 {
            return Err(TOO_BIG);
        }
        if (p.coded_width as u64) * (p.coded_height as u64) * 18
            + bytes.len() as u64
            + (96 * MIB) as u64
            > import.budget as u64
        {
            return Err(MEMORY);
        }
        let decoded = heic_decoder::decode(bytes).map_err(|_| BAD_IMAGE)?;
        let rgb = decoded.to_rgb8().map_err(|_| BAD_IMAGE)?;
        return RgbImage::from_raw(rgb.width as u32, rgb.height as u32, rgb.data).ok_or(BAD_IMAGE);
    }
    let reader = ImageReader::new(Cursor::new(bytes))
        .with_guessed_format()
        .map_err(|_| BAD_IMAGE)?;
    let mut dec = reader.into_decoder().map_err(|_| BAD_IMAGE)?;
    let (w, h) = dec.dimensions();
    import.check(bytes.len(), w, h, false)?;
    if dec.total_bytes() > 210_000_000 {
        return Err(TOO_BIG);
    }
    let orient = dec
        .orientation()
        .unwrap_or(image::metadata::Orientation::NoTransforms);
    let mut img = DynamicImage::from_decoder(dec).map_err(|_| BAD_IMAGE)?;
    img.apply_orientation(orient);
    if img.color().has_alpha() {
        let rgba = img.into_rgba8();
        return Ok(RgbImage::from_fn(rgba.width(), rgba.height(), |x, y| {
            let p = rgba.get_pixel(x, y);
            let a = p[3] as u32;
            image::Rgb(std::array::from_fn(|i| {
                ((a * p[i] as u32 + (255 - a) * 255 + 127) / 255) as u8
            }))
        }));
    }
    Ok(img.into_rgb8())
}
fn fit(im: RgbImage) -> RgbImage {
    let (w, h) = im.dimensions();
    let s = w.min(h);
    if s == 1024 {
        return im;
    }
    image::imageops::resize(
        &im,
        (w * 1024 + s / 2) / s,
        (h * 1024 + s / 2) / s,
        image::imageops::FilterType::Lanczos3,
    )
}
fn append_png(out: &RgbImage, mut png: Vec<u8>) -> Result<Vec<u8>> {
    image::codecs::png::PngEncoder::new_with_quality(
        &mut png,
        image::codecs::png::CompressionType::Fast,
        image::codecs::png::FilterType::Adaptive,
    )
    .write_image(
        out.as_raw(),
        out.width(),
        out.height(),
        image::ExtendedColorType::Rgb8,
    )
    .map_err(|_| BAD_IMAGE)?;
    Ok(png)
}
// V14 uses the exact raster geometry for its layout. A messenger rounds both
// dimensions independently, so rounding their ratio back once can miss by 1-2 px.
// Always resample from the input, never from a previous attempt. Retain only
// the matching raster so the password step can read it without guessing again.
fn recover(im: RgbImage) -> Result<(RgbImage, zeroize::Zeroizing<Vec<u8>>)> {
    let (w, h) = im.dimensions();
    let short = w.min(h);
    if short == 1024 {
        let frame = detail::read(&im).map_err(|_| NO_MESSAGE)?;
        return Ok((im, zeroize::Zeroizing::new(frame)));
    }
    let long = (w.max(h) * 1024 + short / 2) / short;
    for len in [long, long + 1, long - 1, long + 2, long - 2] {
        if !(1024..=3072).contains(&len) {
            continue;
        }
        let (a, b) = if w > h { (len, 1024) } else { (1024, len) };
        let candidate = image::imageops::resize(&im, a, b, image::imageops::FilterType::Lanczos3);
        if let Ok(frame) = detail::read(&candidate) {
            return Ok((candidate, zeroize::Zeroizing::new(frame)));
        }
    }
    Err(RESIZED)
}
// Return [password required, ...lossless working PNG].
// The UI can release the original as soon as the import completes.
fn prepare(bytes: &[u8], import: Import) -> Result<Vec<u8>> {
    let im = load_with(bytes, import)?;
    if import.reading {
        let (im, frame) = recover(im)?;
        let protected = packet::needs_password(&frame).map_err(|_| NO_MESSAGE)?;
        append_png(&im, vec![protected as u8])
    } else {
        append_png(&fit(im), vec![0])
    }
}
pub fn encode(bytes: &[u8], text: &str, password: &str) -> Result<Vec<u8>> {
    let (raw, spaced) = words::normalized(text)?;
    let frame = packet::seal(text, password)?;
    let src = fit(load(bytes)?);
    let out = detail::write(&src, &frame)?;
    drop(src);
    let png = append_png(&out, Vec::new())?;
    drop(out);
    let verified = read(&png, password)?;
    if verified.raw != raw || verified.text != spaced {
        return Err(INVALID);
    }
    Ok(png)
}
fn read(bytes: &[u8], pass: &str) -> Result<packet::Reading> {
    let (_, data) = recover(load(bytes)?)?;
    packet::unseal(&data, pass)
}
pub fn decode(bytes: &[u8], password: &str) -> Result<Vec<u8>> {
    let r = read(bytes, password)?;
    let mut result = json!({"literal":r.raw,"reading":r.text,"protected":r.encrypted,"exact":r.stored_breaks,"uncertain":false,"alternative":""});
    if !r.stored_breaks {
        let guess = words::predict(&r.raw);
        result["reading"] = json!(guess.best);
        result["alternative"] = json!(guess.alt);
        result["uncertain"] = json!(guess.uncertain);
    }
    Ok(result.to_string().into_bytes())
}
pub fn preview(bytes: &[u8]) -> Result<Vec<u8>> {
    let im = DynamicImage::ImageRgb8(load(bytes)?).thumbnail(640, 640);
    let mut dst = Cursor::new(Vec::new());
    im.write_to(&mut dst, ImageFormat::Png)
        .map_err(|_| BAD_IMAGE)?;
    Ok(dst.into_inner())
}
/// Native entry. Byte 0 of the returned buffer is 0 for success or 1 for an error.
/// # Safety
/// Caller keeps the input, two UTF-8 C strings and writable length pointer live
/// until return. The buffer must be released once with sg_release.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn sg_process(
    op: u32,
    input: *const u8,
    len: usize,
    message: *const c_char,
    pass: *const c_char,
    written: *mut usize,
) -> *mut u8 {
    if written.is_null() {
        return std::ptr::null_mut();
    }
    let result = std::panic::catch_unwind(|| {
        if len > MAX_FILE {
            return Err(LARGE_FILE);
        }
        if input.is_null() || message.is_null() || pass.is_null() || len == 0 {
            return Err(BAD_IMAGE);
        }
        let source = unsafe { std::slice::from_raw_parts(input, len) };
        let msg = unsafe { CStr::from_ptr(message) }
            .to_str()
            .map_err(|_| INVALID)?;
        let password = unsafe { CStr::from_ptr(pass) }
            .to_str()
            .map_err(|_| INVALID)?;
        match op {
            1 => encode(source, msg, password),
            2 => decode(source, password),
            3 => preview(source),
            4 | 5 => prepare(
                source,
                Import {
                    budget: msg.parse::<usize>().map_err(|_| MEMORY)?,
                    reading: op == 5,
                },
            ),
            _ => Err(INVALID),
        }
    })
    .unwrap_or(Err(INVALID));
    let mut response = vec![result.is_err() as u8];
    match result {
        Ok(data) => response.extend(data),
        Err(e) => response.extend_from_slice(e.as_bytes()),
    }
    unsafe { *written = response.len() };
    Box::into_raw(response.into_boxed_slice()) as *mut u8
}
/// # Safety
/// ptr and len must match a live allocation made by sg_process.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn sg_release(ptr: *mut u8, len: usize) {
    if ptr.is_null() {
        return;
    }
    let mut data = unsafe { Box::from_raw(std::ptr::slice_from_raw_parts_mut(ptr, len)) };
    data.zeroize();
}
#[cfg(test)]
mod tests;
