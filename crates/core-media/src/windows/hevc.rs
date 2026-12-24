//! The same for HEVC. A sender pads its pictures to whole blocks of 16 pixels, and who shows them
//! cuts that off: Flutter's Android textures show all that is coded, so the size has to be known.
use super::{Bits, Copier, split};

const VPS: u8 = 32;
const SPS: u8 = 33;
const PPS: u8 = 34;

fn kind(nal: &[u8]) -> u8 {
    nal.first().map_or(0, |b| b >> 1 & 63)
}

pub fn is_set(nal: &[u8]) -> bool {
    (VPS..=PPS).contains(&kind(nal))
}

/// Like the one for H.264.
pub fn access_unit(data: &[u8], sets: &mut Vec<Vec<u8>>) -> Option<(Vec<u8>, bool)> {
    let (mut keyframe, mut picture, mut fresh) = (false, false, false);
    let mut body = Vec::new();
    for nal in split(data) {
        match kind(nal) {
            VPS..=PPS => {
                if kind(nal) == VPS && !fresh {
                    sets.clear();
                }
                fresh = true;
                if !sets.iter().any(|set| set == nal) {
                    sets.push(nal.to_vec());
                }
            }
            // Delimiter, ends and filler.
            35..=38 => {}
            other => {
                keyframe |= (16..=23).contains(&other);
                picture |= other < VPS;
                body.push(nal);
            }
        }
    }
    let sets = sets.iter().filter(|_| keyframe || fresh).map(Vec::as_slice);
    let out = join(sets.chain(body));
    picture.then_some((out, keyframe))
}

pub fn join<'a>(nals: impl Iterator<Item = &'a [u8]>) -> Vec<u8> {
    nals.flat_map(|nal| [&[0, 0, 0, 1], nal].concat()).collect()
}

/// A keyframe that shows the upper left part of this size, or without one everything that is coded.
/// Also returns the size that is coded. `None` when it is malformed or shows nothing.
pub fn prepare(data: &[u8], shown: Option<(u32, u32)>) -> Option<(Vec<u8>, (u32, u32))> {
    let mut coded = None;
    let mut nals = Vec::new();
    let mut picture = false;
    for nal in split(data) {
        picture |= kind(nal) < VPS;
        nals.push(if kind(nal) == SPS {
            let (nal, size) = rewrite(nal, shown)?;
            coded = Some(size);
            nal
        } else {
            nal.to_vec()
        });
    }
    let data = join(nals.iter().map(Vec::as_slice));
    picture.then_some((data, coded?))
}

fn rewrite(nal: &[u8], shown: Option<(u32, u32)>) -> Option<(Vec<u8>, (u32, u32))> {
    let mut c = Copier {
        bits: Bits::new(nal.get(2..)?, usize::MAX),
        out: Vec::new(),
    };
    let layers = c.u(8)? >> 1 & 7;
    // Profile and level.
    for _ in 0..3 {
        c.u(32)?;
    }
    if layers > 0 {
        let present = c.u(16)?;
        for layer in 0..layers {
            for _ in 0..if present >> (15 - 2 * layer) & 1 == 1 {
                11
            } else {
                0
            } {
                c.u(8)?;
            }
            c.u(present >> (14 - 2 * layer) & 1 << 3)?;
        }
    }
    c.ue()?;
    // Chroma of half the size, which is all that is ever sent.
    if c.ue()? != 1 {
        return None;
    }
    let coded = (c.ue()?, c.ue()?);
    if c.bits.u(1)? == 1 {
        for _ in 0..4 {
            c.bits.ue()?;
        }
    }
    let shown = shown.unwrap_or(coded);
    let cut = (
        coded.0.checked_sub(shown.0)? / 2,
        coded.1.checked_sub(shown.1)? / 2,
    );
    c.put(u32::from(cut != (0, 0)), 1);
    if cut != (0, 0) {
        for value in [0, cut.0, 0, cut.1] {
            c.put_ue(value);
        }
    }
    while let Some(bit) = c.bits.u(1) {
        c.out.push(bit == 1);
    }
    // `finish` adds another stop bit.
    let end = c.out.iter().rposition(|bit| *bit)?;
    c.out.truncate(end);
    Some(([&nal[..2], &c.finish()].concat(), coded))
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Two keyframes of 320 x 176, made with kvazaar.
    const CLIP: &[u8] = include_bytes!("../android/testdata/small.h265");

    #[test]
    fn the_shown_size_is_replaced_and_the_rest_stays() {
        let sps = split(CLIP)
            .into_iter()
            .find(|nal| kind(nal) == SPS)
            .unwrap();
        let (whole, size) = rewrite(sps, None).unwrap();
        assert_eq!((&whole[..], size), (sps, (320, 176)));
        let (cut, size) = rewrite(sps, Some((312, 170))).unwrap();
        assert_eq!(size, (320, 176));
        assert_ne!(cut, sps);
        assert_eq!(rewrite(&cut, Some((312, 170))).unwrap().0, cut);
        assert_eq!(rewrite(&cut, None).unwrap().0, sps);
        assert!(rewrite(sps, Some((322, 176))).is_none(), "more than coded");
        for length in 0..20 {
            assert!(rewrite(&sps[..length], None).is_none(), "{length}");
        }
        for bit in 0..sps.len() * 8 {
            let mut broken = sps.to_vec();
            broken[bit / 8] ^= 0x80 >> (bit % 8);
            let _ = rewrite(&broken, Some((320, 176)));
        }
    }

    #[test]
    fn keyframes_get_their_parameter_sets() {
        let nals =
            |kinds: &[u8]| -> Vec<Vec<u8>> { kinds.iter().map(|k| vec![k << 1, 1, 7]).collect() };
        let unit = |kinds: &[u8]| join(nals(kinds).iter().map(Vec::as_slice));
        let mut sets = Vec::new();
        assert_eq!(access_unit(&unit(&[32, 33, 34]), &mut sets), None);
        let whole = unit(&[32, 33, 34, 39, 19]);
        assert_eq!(
            access_unit(&unit(&[35, 39, 19]), &mut sets),
            Some((whole.clone(), true))
        );
        assert_eq!(
            access_unit(&unit(&[1, 38]), &mut sets),
            Some((unit(&[1]), false))
        );
        assert_eq!(access_unit(&whole, &mut sets), Some((whole, true)));
        assert_eq!(sets.len(), 3);
        assert!(prepare(&unit(&[32, 34, 19]), None).is_none(), "no size");
    }
}
