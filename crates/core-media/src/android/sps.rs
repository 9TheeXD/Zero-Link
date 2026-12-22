//! Rewrites the sequence parameter set (H.264 7.3.2.1.1 and E.1.1). Unless it says that frames are
//! never reordered, MediaTek and Qualcomm decoders hold several back.

/// One access unit ready for the decoder. The parameter sets have start codes, and are empty when
/// it had none.
#[derive(Debug, Default, PartialEq)]
pub struct Keyframe {
    pub sps: Vec<u8>,
    pub pps: Vec<u8>,
    pub data: Vec<u8>,
}

const START: &[u8] = &[0, 0, 1];

fn find_start(data: &[u8]) -> Option<usize> {
    data.windows(3).position(|w| w == START)
}

pub fn prepare(unit: &[u8]) -> Keyframe {
    let mut out = Keyframe::default();
    let mut rest = unit;
    while let Some(start) = find_start(rest) {
        let nal = &rest[start + 3..];
        let kind = nal.first().map_or(0, |b| b & 0x1f);
        // SEI, SPS, PPS and access unit delimiter. The slices come after them.
        if !(6..=9).contains(&kind) {
            break;
        }
        let end = find_start(nal).unwrap_or(nal.len());
        let mut body = &nal[..end];
        while let [shorter @ .., 0] = body {
            body = shorter;
        }
        // One we cannot read may still mean something to the decoder.
        let sps = (kind == 7).then(|| rewrite(body)).flatten();
        let whole = [&[0], START, sps.as_deref().unwrap_or(body)].concat();
        out.data.extend(&whole);
        match kind {
            7 => out.sps.extend(&whole),
            8 => out.pps.extend(&whole),
            _ => {}
        }
        rest = &nal[end..];
    }
    out.data.extend(rest);
    out
}

/// Reads bits and copies each to `out`, where the caller can take the last ones back.
struct Bits<'a> {
    data: &'a [u8],
    at: usize,
    out: Vec<bool>,
}

impl Bits<'_> {
    fn bit(&mut self) -> Option<bool> {
        let byte = self.data.get(self.at / 8)?;
        let bit = byte >> (7 - self.at % 8) & 1 == 1;
        self.at += 1;
        self.out.push(bit);
        Some(bit)
    }

    fn bits(&mut self, count: u32) -> Option<u32> {
        (0..count).try_fold(0, |n, _| Some(n << 1 | u32::from(self.bit()?)))
    }

    /// Exp-Golomb, ue(v). For se(v) only the length matters here, which is the same.
    fn ue(&mut self) -> Option<u32> {
        let mut zeros = 0;
        while !self.bit()? {
            zeros += 1;
            if zeros > 31 {
                return None;
            }
        }
        Some((1 << zeros) - 1 + self.bits(zeros)?)
    }

    fn se(&mut self) -> Option<i32> {
        let n = i64::from(self.ue()?);
        i32::try_from(if n % 2 == 1 { (n + 1) / 2 } else { -n / 2 }).ok()
    }

    fn scaling_list(&mut self, size: u32) -> Option<()> {
        let (mut last, mut next) = (8, 8);
        for _ in 0..size {
            if next != 0 {
                next = self.se()?.checked_add(last)?.rem_euclid(256);
            }
            if next != 0 {
                last = next;
            }
        }
        Some(())
    }

    fn hrd(&mut self) -> Option<()> {
        let count = self.ue()?;
        if count > 31 {
            return None;
        }
        self.bits(8)?;
        for _ in 0..=count {
            self.ue()?;
            self.ue()?;
            self.bit()?;
        }
        self.bits(20)?;
        Some(())
    }
}

/// Says that no frame is reordered, and drops the cropping: Flutter's Android textures ignore it,
/// so `VideoView` crops instead. None if `nal` is not a sequence parameter set that makes sense.
fn rewrite(nal: &[u8]) -> Option<Vec<u8>> {
    let data = unescape(nal);
    let mut b = Bits {
        data: &data,
        at: 0,
        out: Vec::new(),
    };
    if b.bits(8)? & 0x1f != 7 {
        return None;
    }
    let profile = b.bits(8)?;
    b.bits(16)?;
    b.ue()?;
    if [100, 110, 122, 244, 44, 83, 86, 118, 128].contains(&profile) {
        let chroma = b.ue()?;
        if chroma == 3 {
            b.bit()?;
        }
        b.ue()?;
        b.ue()?;
        b.bit()?;
        if b.bit()? {
            for i in 0..if chroma == 3 { 12 } else { 8 } {
                if b.bit()? {
                    b.scaling_list(if i < 6 { 16 } else { 64 })?;
                }
            }
        }
    }
    b.ue()?;
    match b.ue()? {
        0 => drop(b.ue()?),
        1 => {
            b.bit()?;
            b.ue()?;
            b.ue()?;
            let count = b.ue()?;
            if count > 255 {
                return None;
            }
            for _ in 0..count {
                b.ue()?;
            }
        }
        2 => {}
        _ => return None,
    }
    let references = b.ue()?;
    if references > 16 {
        return None;
    }
    b.bit()?;
    b.ue()?;
    b.ue()?;
    if !b.bit()? {
        b.bit()?;
    }
    b.bit()?;

    let cropping = b.out.len();
    if b.bit()? {
        for _ in 0..4 {
            b.ue()?;
        }
    }
    b.out.truncate(cropping);
    b.out.push(false);

    if b.bit()? {
        vui(&mut b)?;
    } else {
        b.out.pop();
        b.out.push(true);
        b.out.extend([false; 8]);
    }
    let out = &mut b.out;
    // bitstream_restriction_flag, motion_vectors_over_pic_boundaries_flag
    out.extend([true, true]);
    // max_bytes_per_pic_denom, max_bits_per_mb_denom, log2_max_mv_length_horizontal and _vertical,
    // max_num_reorder_frames, max_dec_frame_buffering
    for value in [0, 0, 15, 15, 0, references] {
        let length = (value + 1).ilog2();
        out.extend((0..length).map(|_| false));
        out.extend((0..=length).rev().map(|i| (value + 1) >> i & 1 == 1));
    }
    out.push(true);
    let bytes = out.chunks(8);
    let bytes = bytes.map(|c| (0..8).fold(0, |n, i| n << 1 | u8::from(c.get(i) == Some(&true))));
    Some(escape(bytes))
}

/// Copies everything before bitstream_restriction_flag.
fn vui(b: &mut Bits) -> Option<()> {
    if b.bit()? && b.bits(8)? == 255 {
        b.bits(32)?;
    }
    if b.bit()? {
        b.bit()?;
    }
    if b.bit()? {
        b.bits(4)?;
        if b.bit()? {
            b.bits(24)?;
        }
    }
    if b.bit()? {
        b.ue()?;
        b.ue()?;
    }
    if b.bit()? {
        b.bits(32)?;
        b.bits(32)?;
        b.bit()?;
    }
    let nal_hrd = b.bit()?;
    if nal_hrd {
        b.hrd()?;
    }
    let vcl_hrd = b.bit()?;
    if vcl_hrd {
        b.hrd()?;
    }
    if nal_hrd || vcl_hrd {
        b.bit()?;
    }
    b.bit()?;
    b.bit()?;
    b.out.pop();
    Some(())
}

fn unescape(nal: &[u8]) -> Vec<u8> {
    let mut out = Vec::with_capacity(nal.len());
    let mut zeros = 0;
    for &byte in nal {
        if zeros >= 2 && byte == 3 {
            zeros = 0;
            continue;
        }
        zeros = if byte == 0 { zeros + 1 } else { 0 };
        out.push(byte);
    }
    out
}

fn escape(bytes: impl Iterator<Item = u8>) -> Vec<u8> {
    let mut out = Vec::new();
    let mut zeros = 0;
    for byte in bytes {
        if zeros >= 2 && byte <= 3 {
            out.push(3);
            zeros = 0;
        }
        zeros = if byte == 0 { zeros + 1 } else { 0 };
        out.push(byte);
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    fn hex(text: &str) -> Vec<u8> {
        let digits = |i| u8::from_str_radix(&text[i..i + 2], 16).unwrap();
        (0..text.len()).step_by(2).map(digits).collect()
    }

    /// Written by x264 and OpenH264. ffmpeg's trace_headers read the results as intended.
    const SAMPLES: [(&str, &str); 6] = [
        // High, 1920 x 1080
        (
            "6764002aacd940780227e5c044000003000400000301e03c60c658",
            "6764002aacd940780226c044000003000400000301e03c201096",
        ),
        // 4:4:4 with timing and HRD
        (
            "67f4002a919b280f0044fc4e0220000003002000000f0c88001e848003d09c1a700f183196",
            "67f4002a919b280f0044d80880000003008000003c3220007a12000f427069c03c201096",
        ),
        // Interlaced
        (
            "6764001eacd940b424d80b50502024000003000400000300c87c50a658",
            "6764001eacd940b424d80b50502024000003000400000300c87c201096",
        ),
        // The first one with scaling lists put in
        (
            "6764002aad843fffc221ffffffffffffffff6ca03c0113f2e022000003000200000300f01e30632c",
            "6764002aad843fffc221ffffffffffffffff6ca03c01136022000003000200000300f01e10084b",
        ),
        // OpenH264
        (
            "67640c28ac191a80780227e58078442350",
            "67640c28ac191a807802268078402150",
        ),
        // The same without its VUI
        (
            "67640c28ac191a80780227e540",
            "67640c28ac191a807802268078402150",
        ),
    ];

    #[test]
    fn forbids_reordering() {
        for (before, after) in SAMPLES {
            assert_eq!(rewrite(&hex(before)), Some(hex(after)));
            assert_eq!(rewrite(&hex(after)), Some(hex(after)));
        }
    }

    #[test]
    fn survives_malformed_ones() {
        for (sample, _) in SAMPLES {
            let sample = hex(sample);
            // The last byte may hold nothing but padding and fields that are replaced.
            for length in 0..sample.len() - 4 {
                assert_eq!(rewrite(&sample[..length]), None, "{length}");
            }
            for bit in 0..sample.len() * 8 {
                let mut broken = sample.clone();
                broken[bit / 8] ^= 0x80 >> (bit % 8);
                let _ = rewrite(&broken);
                broken.truncate(bit / 8 + 1);
                broken.resize(200, 0xff);
                let _ = rewrite(&broken);
                broken[bit / 8 + 1..].fill(0);
                let _ = rewrite(&broken);
            }
        }
        assert_eq!(rewrite(&[0x68, 0xee, 0x3c, 0x80]), None);
    }

    #[test]
    fn splits_a_keyframe() {
        let (before, after) = SAMPLES[0];
        let (before, after) = (hex(before), hex(after));
        let slices = [&[0, 0, 0, 1, 0x65, 1, 2, 3][..], &[0, 0, 1, 0x65, 4]].concat();
        let pps = [0, 0, 0, 1, 0x68, 0xee, 0x3c, 0x80];
        let unit = [&[0, 0, 0, 1, 9, 0xf0, 0, 0, 1][..], &before, &pps, &slices].concat();
        let sps = [&[0, 0, 0, 1][..], &after].concat();
        // A start code may be three or four bytes long.
        let data = [&[0, 0, 0, 1, 9, 0xf0][..], &sps, &pps, &slices[1..]].concat();
        let pps = pps.to_vec();
        assert_eq!(prepare(&unit), Keyframe { sps, pps, data });

        for odd in [&[][..], &[1, 2, 3], &[0, 0, 1], &slices] {
            let data = odd.to_vec();
            let (sps, pps) = Default::default();
            assert_eq!(prepare(odd), Keyframe { sps, pps, data });
        }
        // An SPS we cannot read stays as it is.
        let broken = [0, 0, 0, 1, 0x67, 1, 0, 0, 1, 0x65];
        assert_eq!(prepare(&broken).data, broken);
    }
}
