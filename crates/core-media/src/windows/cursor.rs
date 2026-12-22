//! Turns the three pointer formats of desktop duplication into straight RGBA.
use crate::CursorShape;

const MONOCHROME: u32 = 1;
const COLOR: u32 = 2;
const MASKED_COLOR: u32 = 4;
const BLACK: [u8; 4] = [0, 0, 0, 255];
const WHITE: [u8; 4] = [255; 4];
const CLEAR: [u8; 4] = [0; 4];

/// The fields of DXGI_OUTDUPL_POINTER_SHAPE_INFO.
pub struct Raw<'a> {
    pub kind: u32,
    pub width: u32,
    pub height: u32,
    pub pitch: u32,
    pub hotspot: (i32, i32),
    pub data: &'a [u8],
}

pub fn convert(raw: &Raw) -> Option<CursorShape> {
    // A monochrome pointer is an AND mask with an XOR mask below it.
    let height = if raw.kind == MONOCHROME {
        raw.height / 2
    } else {
        raw.height
    };
    let (w, h, pitch) = (raw.width as usize, height as usize, raw.pitch as usize);
    // `None` inverts the screen below it.
    let pixel = |x: usize, y: usize| -> Option<Option<[u8; 4]>> {
        if raw.kind == MONOCHROME {
            let bit = |y: usize| Some(raw.data.get(y * pitch + x / 8)? >> (7 - x % 8) & 1);
            return Some(match (bit(y)?, bit(y + h)?) {
                (0, 0) => Some(BLACK),
                (0, _) => Some(WHITE),
                (_, 0) => Some(CLEAR),
                _ => None,
            });
        }
        let at = y * pitch + x * 4;
        let &[b, g, r, a] = raw.data.get(at..at + 4)? else {
            return None;
        };
        match (raw.kind, a) {
            (COLOR, _) => Some(Some([r, g, b, a])),
            (MASKED_COLOR, 0) => Some(Some([r, g, b, 255])),
            // Black XOR screen is the screen.
            (MASKED_COLOR, _) if [r, g, b] == [0; 3] => Some(Some(CLEAR)),
            (MASKED_COLOR, _) => Some(None),
            _ => None,
        }
    };
    let mut pixels = Vec::with_capacity(w.checked_mul(h)?.min(1 << 20));
    for y in 0..h {
        for x in 0..w {
            pixels.push(pixel(x, y)?);
        }
    }
    // An inverted pixel depends on the screen, so draw it black with a white edge: visible on anything.
    let beside_inverted = |x: usize, y: usize| {
        (y.saturating_sub(1)..(y + 2).min(h))
            .any(|y| (x.saturating_sub(1)..(x + 2).min(w)).any(|x| pixels[y * w + x].is_none()))
    };
    let rgba = (0..w * h)
        .flat_map(|i| match pixels[i] {
            None => BLACK,
            Some(CLEAR) if beside_inverted(i % w, i / w) => WHITE,
            Some(color) => color,
        })
        .collect::<Vec<u8>>();
    Some(CursorShape {
        width: raw.width.try_into().ok()?,
        height: height.try_into().ok()?,
        hotspot_x: raw.hotspot.0.try_into().ok()?,
        hotspot_y: raw.hotspot.1.try_into().ok()?,
        rgba: rgba.into(),
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    fn shape(kind: u32, width: u32, height: u32, pitch: u32, data: &[u8]) -> Option<Vec<[u8; 4]>> {
        let shape = convert(&Raw {
            kind,
            width,
            height,
            pitch,
            hotspot: (1, 2),
            data,
        })?;
        assert_eq!((shape.hotspot_x, shape.hotspot_y), (1, 2));
        Some(shape.rgba.as_chunks().0.to_vec())
    }

    #[test]
    fn color_swaps_red_and_blue_and_skips_padding() {
        let data = [1, 2, 3, 4, 0, 0, 0, 0, 5, 6, 7, 8, 0, 0, 0, 0];
        assert_eq!(
            shape(COLOR, 1, 2, 8, &data),
            Some(vec![[3, 2, 1, 4], [7, 6, 5, 8]])
        );
    }

    #[test]
    fn monochrome_covers_every_mask_pair() {
        // AND 0011, XOR 0101, then two pixels far from the inverted one.
        let data = [0b0011_1100, 0b0101_0000];
        let got = shape(MONOCHROME, 6, 2, 1, &data).unwrap();
        assert_eq!(got, [BLACK, WHITE, WHITE, BLACK, WHITE, CLEAR]);
    }

    #[test]
    fn masked_color_replaces_keeps_or_inverts() {
        let data = [9, 8, 7, 0, 0, 0, 0, 255, 0, 0, 0, 255, 255, 255, 255, 255];
        let got = shape(MASKED_COLOR, 4, 1, 16, &data).unwrap();
        assert_eq!(got, [[7, 8, 9, 255], CLEAR, WHITE, BLACK]);
    }

    #[test]
    fn short_or_unknown_shapes_are_refused() {
        assert_eq!(shape(COLOR, 2, 2, 8, &[0; 15]), None);
        assert_eq!(shape(MONOCHROME, 8, 4, 1, &[0; 3]), None);
        assert_eq!(shape(3, 1, 1, 4, &[0; 4]), None);
    }
}
