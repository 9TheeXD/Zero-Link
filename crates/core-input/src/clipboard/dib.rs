//! Pictures as old Windows programs know them: a `BITMAPV5HEADER` with the pixels after it.
use super::{MAX_PICTURE, MAX_PIXELS, is_picture};
use anyhow::{Context, Result, ensure};
use png::{BitDepth, ColorType, Encoder, Transformations};
use std::io::Cursor;

/// `BITMAPV5HEADER`
const HEADER: usize = 124;
const BI_RGB: u32 = 0;
const BI_BITFIELDS: u32 = 3;
/// Blue, green, red and alpha, in this order in memory.
const MASKS: [u32; 4] = [0xff_0000, 0xff00, 0xff, 0xff00_0000];

pub fn from_png(png: &[u8]) -> Result<Vec<u8>> {
    ensure!(is_picture(png), "not a picture");
    let mut decoder = png::Decoder::new(Cursor::new(png));
    decoder.set_transformations(Transformations::normalize_to_color8() | Transformations::ALPHA);
    let mut reader = decoder.read_info()?;
    let size = reader.output_buffer_size().context("too large")?;
    let mut pixels = vec![0; size];
    let info = reader.next_frame(&mut pixels)?;
    pixels.truncate(info.buffer_size());

    let mut dib = vec![0; HEADER];
    let mut put = |at: usize, value: u32| dib[at..at + 4].copy_from_slice(&value.to_le_bytes());
    put(0, HEADER as u32);
    put(4, info.width);
    // From the last line to the first, as every program understands it.
    put(8, info.height);
    put(12, 1 | 32 << 16); // planes, bits of a pixel
    put(16, BI_BITFIELDS);
    put(20, info.width * info.height * 4);
    for (i, mask) in MASKS.into_iter().enumerate() {
        put(40 + 4 * i, mask);
    }
    put(56, 0x7352_4742); // LCS_sRGB
    put(108, 4); // LCS_GM_IMAGES
    for line in pixels.chunks_exact(info.line_size).rev() {
        let gray = info.color_type == ColorType::GrayscaleAlpha;
        for pixel in line.chunks_exact(if gray { 2 } else { 4 }) {
            let [r, g, b, a] = match *pixel {
                [gray, a] => [gray, gray, gray, a],
                [r, g, b, a] => [r, g, b, a],
                _ => unreachable!(),
            };
            dib.extend([b, g, r, a]);
        }
    }
    Ok(dib)
}

/// `dib` is a `CF_DIBV5`, which any program may have made.
pub fn to_png(dib: &[u8]) -> Result<Vec<u8>> {
    let word = |at: usize| -> Result<u32> {
        let bytes = dib.get(at..at + 4).context("too short")?;
        Ok(u32::from_le_bytes(bytes.try_into()?))
    };
    let (header, width, height) = (word(0)? as usize, word(4)?, word(8)? as i32);
    let (bits, compression) = (word(12)? >> 16, word(16)?);
    let from_top = height < 0;
    let height = height.unsigned_abs();
    let fits = u64::from(width) * u64::from(height) <= MAX_PIXELS;
    ensure!(width > 0 && height > 0 && fits, "too large");
    let masks = match compression {
        // The fourth byte means nothing then.
        BI_RGB => [MASKS[0], MASKS[1], MASKS[2], 0],
        BI_BITFIELDS => [word(40)?, word(44)?, word(48)?, word(52)?],
        _ => anyhow::bail!("compressed"),
    };
    // shortcut: pictures with a palette or 16 bits stay here, ask Windows to convert them if missed.
    let known = match bits {
        24 => compression == BI_RGB,
        32 => masks[..3] == MASKS[..3],
        _ => false,
    };
    ensure!(known && header >= HEADER, "an old kind of picture");
    let step = bits as usize / 8;
    let (width_in, colors) = (width as usize * step, word(32)? as usize);
    let stride = width_in.next_multiple_of(4);
    // Some programs repeat the masks between the header and the pixels.
    let size = stride * height as usize;
    let extra = 4 * colors.min(256);
    let start = [header + extra, header + extra + 12]
        .into_iter()
        .rfind(|start| compression == BI_BITFIELDS && dib.len() == start + size)
        .unwrap_or(header + extra);
    let lines = dib.get(start..).and_then(|rest| rest.get(..size));
    let lines = lines.context("too short")?;
    // Many say that they have it and leave it at zero.
    let has_alpha = masks[3] == MASKS[3] && lines.iter().skip(3).step_by(4).any(|a| *a != 0);
    let mut pixels = Vec::with_capacity(width as usize * height as usize * 4);
    for line in 0..height as usize {
        let line = if from_top {
            line
        } else {
            height as usize - 1 - line
        };
        for pixel in lines[line * stride..][..width_in].chunks_exact(step) {
            let a = if has_alpha { pixel[3] } else { 255 };
            pixels.extend([pixel[2], pixel[1], pixel[0], a]);
        }
    }
    let mut png = Vec::new();
    let mut encoder = Encoder::new(&mut png, width, height);
    encoder.set_color(ColorType::Rgba);
    encoder.set_depth(BitDepth::Eight);
    encoder.set_compression(png::Compression::Fast);
    let mut writer = encoder.write_header()?;
    writer.write_image_data(&pixels)?;
    writer.finish()?;
    ensure!(png.len() <= MAX_PICTURE, "too large");
    Ok(png)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn png(color: ColorType, depth: BitDepth, width: u32, pixels: &[u8]) -> Vec<u8> {
        let mut png = Vec::new();
        let mut encoder = Encoder::new(&mut png, width, 2);
        encoder.set_color(color);
        encoder.set_depth(depth);
        let mut writer = encoder.write_header().unwrap();
        writer.write_image_data(pixels).unwrap();
        writer.finish().unwrap();
        png
    }

    fn pixels(png: &[u8]) -> Vec<u8> {
        let mut reader = png::Decoder::new(Cursor::new(png)).read_info().unwrap();
        let mut pixels = vec![0; reader.output_buffer_size().unwrap()];
        reader.next_frame(&mut pixels).unwrap();
        pixels
    }

    #[test]
    fn a_picture_survives_the_way_there_and_back() {
        let rgba = [1, 2, 3, 255, 4, 5, 6, 128, 7, 8, 9, 0, 10, 11, 12, 255];
        let there = from_png(&png(ColorType::Rgba, BitDepth::Eight, 2, &rgba)).unwrap();
        assert_eq!(there.len(), HEADER + 16);
        // The last line is first, blue is first.
        assert_eq!(there[HEADER..HEADER + 4], [9, 8, 7, 0]);
        assert_eq!(pixels(&to_png(&there).unwrap()), rgba);

        let gray = png(ColorType::Grayscale, BitDepth::Sixteen, 1, &[9, 0, 7, 0]);
        let back = to_png(&from_png(&gray).unwrap()).unwrap();
        assert_eq!(pixels(&back), [9, 9, 9, 255, 7, 7, 7, 255]);
    }

    #[test]
    fn what_other_programs_write_is_read() {
        let rgba = [1, 2, 3, 255, 4, 5, 6, 255];
        let mut dib = from_png(&png(ColorType::Rgba, BitDepth::Eight, 1, &rgba)).unwrap();
        // No alpha, though it says so.
        dib[HEADER + 3] = 0;
        dib[HEADER + 7] = 0;
        assert_eq!(pixels(&to_png(&dib).unwrap()), rgba);
        // The masks once more, before the pixels.
        let mut masks = dib.clone();
        masks.splice(HEADER..HEADER, [0; 12]);
        assert_eq!(pixels(&to_png(&masks).unwrap()), rgba);
        // Three bytes for a pixel, lines of whole words, the first line first.
        dib.truncate(HEADER);
        dib[8..12].copy_from_slice(&(-2i32).to_le_bytes());
        dib[14] = 24;
        dib[16] = 0;
        dib.extend([3, 2, 1, 0, 6, 5, 4, 0]);
        assert_eq!(pixels(&to_png(&dib).unwrap()), rgba);
    }

    #[test]
    fn a_wrong_picture_is_refused() {
        let good = from_png(&png(ColorType::Rgba, BitDepth::Eight, 1, &[9; 8])).unwrap();
        assert!(to_png(&good[..good.len() - 1]).is_err());
        assert!(to_png(&good[..30]).is_err());
        assert!(to_png(&[]).is_err());
        for (at, value) in [
            (4, u32::MAX),
            (8, i32::MIN as u32),
            (8, 0),
            (0, 40),
            (16, 1),
        ] {
            let mut bad = good.clone();
            bad[at..at + 4].copy_from_slice(&value.to_le_bytes());
            assert!(to_png(&bad).is_err(), "{value} at {at}");
        }
        assert!(from_png(b"\x89PNG").is_err());
    }
}
