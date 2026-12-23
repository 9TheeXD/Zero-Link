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

#[cfg(test)]
mod tests {
    use super::to_bgra;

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
