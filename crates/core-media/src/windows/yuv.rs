//! Colour conversion on the CPU, for a PC whose graphics driver cannot do it.
use anyhow::{Result, ensure};

/// BT.709 limited range NV12 of the size `coded` to the BGRA pixels of its upper left part.
pub fn to_bgra(nv12: &[u8], coded: (u32, u32), size: (u32, u32), bgra: &mut Vec<u8>) -> Result<()> {
    let (stride, lines) = (coded.0 as usize, coded.1 as usize);
    let (width, height) = (size.0 as usize, size.1 as usize);
    ensure!(
        stride % 2 == 0 && lines % 2 == 0 && width <= stride && height <= lines,
        "odd picture"
    );
    ensure!(nv12.len() >= stride * lines / 2 * 3, "short picture");
    let (luma, chroma) = nv12.split_at(stride * lines);
    bgra.resize(width * height * 4, 0);
    if bgra.is_empty() {
        return Ok(());
    }
    for (row, out) in bgra.chunks_exact_mut(width * 4).enumerate() {
        let luma = &luma[row * stride..][..width];
        let chroma = &chroma[row / 2 * stride..][..stride];
        for (x, (pixel, y)) in out.as_chunks_mut::<4>().0.iter_mut().zip(luma).enumerate() {
            let y = (i32::from(*y) - 16) * 76_309 + (1 << 15);
            let u = i32::from(chroma[x & !1]) - 128;
            let v = i32::from(chroma[x | 1]) - 128;
            let part = |value: i32| (value >> 16).clamp(0, 255) as u8;
            *pixel = [
                part(y + 138_438 * u),
                part(y - 13_975 * u - 34_925 * v),
                part(y + 117_489 * v),
                255,
            ];
        }
    }
    Ok(())
}

/// BGRA pixels to BT.709 limited range NV12 of the size `canvas`: as large as they fit, black around
/// them. `out` has exactly the room for it.
#[cfg_attr(not(windows), allow(dead_code))]
pub fn to_nv12(
    bgra: &[u8],
    stride: usize,
    (width, height): (u32, u32),
    out: &mut [u8],
    (wide, high): (u32, u32),
) {
    let (width, height) = (width as usize, height as usize);
    let (wide, high) = (wide as usize, high as usize);
    // Of the canvas, even, because two by two pixels share a colour.
    let (inner_wide, inner_high) = if width * high > wide * height {
        (wide, (wide * height / width) & !1)
    } else {
        ((high * width / height) & !1, high)
    };
    let (luma, chroma) = out.split_at_mut(wide * high);
    luma.fill(16);
    chroma.fill(128);
    let (left, top) = (
        ((wide - inner_wide) / 2) & !1,
        ((high - inner_high) / 2) & !1,
    );
    // shortcut: takes the nearest pixel, which is rough for a phone that is held upright; let the
    // GPU scale it when that matters.
    let columns: Vec<usize> = (0..inner_wide)
        .map(|x| x * width / inner_wide * 4)
        .collect();
    let pixel = |row: &[u8], x: usize| {
        let at = columns[x];
        [row[at], row[at + 1], row[at + 2]].map(i32::from)
    };
    for y in 0..inner_high {
        let row = &bgra[y * height / inner_high * stride..][..width * 4];
        let line = &mut luma[(top + y) * wide + left..][..inner_wide];
        for (x, out) in line.iter_mut().enumerate() {
            let [b, g, r] = pixel(row, x);
            *out = (16 + ((4_064 * b + 40_254 * g + 11_966 * r + (1 << 15)) >> 16)) as u8;
        }
        if y % 2 == 0 {
            let line = &mut chroma[(top + y) / 2 * wide + left..][..inner_wide];
            for (x, both) in line.as_chunks_mut::<2>().0.iter_mut().enumerate() {
                let [b, g, r] = pixel(row, 2 * x);
                let u = 28_784 * b - 22_189 * g - 6_595 * r;
                let v = 28_784 * r - 26_145 * g - 2_639 * b;
                *both = [u, v].map(|c| (128 + ((c + (1 << 15)) >> 16)) as u8);
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::{to_bgra, to_nv12};

    #[test]
    fn a_picture_fits_the_canvas_and_comes_back_the_same() {
        // Red on the left, blue on the right, with a gap after each row.
        let row = |width: usize| {
            let mut row = [[0, 0, 255, 255], [255, 0, 0, 255]].map(|p| p.repeat(width / 2));
            row[1].extend([9; 8]);
            row.concat()
        };
        for ((width, height), at) in [
            ((16, 8), [0, 7, 8, 15]),
            ((32, 16), [0, 7, 8, 15]),
            ((8, 16), [6, 7, 8, 9]),
        ] {
            let bgra = row(width).repeat(height);
            let mut nv12 = vec![0; 16 * 8 / 2 * 3];
            let size = (width as u32, height as u32);
            to_nv12(&bgra, width * 4 + 8, size, &mut nv12, (16, 8));
            let mut back = Vec::new();
            to_bgra(&nv12, (16, 8), (16, 8), &mut back).unwrap();
            for line in back.chunks(16 * 4) {
                let near = |x: usize, colour: [u8; 3]| {
                    let pixel = &line[x * 4..][..3];
                    pixel.iter().zip(colour).all(|(a, b)| a.abs_diff(b) < 6)
                };
                assert!(
                    near(at[0], [0, 0, 255]) && near(at[1], [0, 0, 255]),
                    "{line:?}"
                );
                assert!(
                    near(at[2], [255, 0, 0]) && near(at[3], [255, 0, 0]),
                    "{line:?}"
                );
                assert!(at[0] == 0 || near(at[0] - 1, [0; 3]) && near(at[3] + 1, [0; 3]));
            }
        }
    }

    #[test]
    fn colours_come_out_and_padding_does_not() {
        // Red and white columns, two each, then padding on the right and below.
        let mut nv12 = [63, 63, 235, 235, 0, 0].repeat(2);
        nv12.extend([0; 12]);
        nv12.extend([102, 240, 128, 128, 0, 0, 0, 0, 0, 0, 0, 0]);
        let mut bgra = vec![7; 3];
        to_bgra(&nv12, (6, 4), (4, 2), &mut bgra).unwrap();
        assert_eq!(bgra.len(), 4 * 2 * 4);
        for row in bgra.chunks(16) {
            let near = |a: &[u8], b: [u8; 4]| a.iter().zip(b).all(|(a, b)| a.abs_diff(b) < 4);
            assert!(near(&row[..4], [0, 0, 255, 255]), "{row:?}");
            assert_eq!(row[12..], [255; 4]);
        }
        assert!(to_bgra(&nv12[1..], (6, 4), (4, 2), &mut bgra).is_err());
        assert!(to_bgra(&nv12, (6, 4), (8, 2), &mut bgra).is_err());
    }
}
