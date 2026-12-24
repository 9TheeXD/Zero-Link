//! The little of H.264 syntax needed to keep decoders from buffering and to notice lost references.
#[path = "hevc.rs"]
pub mod hevc;

const SLICE: u8 = 1;
const IDR: u8 = 5;
const SPS: u8 = 7;
const PPS: u8 = 8;
const DELIMITER: u8 = 9;
const FILLER: u8 = 12;

fn kind(nal: &[u8]) -> u8 {
    nal.first().map_or(0, |b| b & 31)
}

/// NAL units of an Annex B stream, without start codes.
pub fn split(data: &[u8]) -> Vec<&[u8]> {
    let mut starts = Vec::new();
    let mut i = 0;
    while i + 2 < data.len() {
        match data[i + 2] {
            0 => i += 1,
            1 if data[i] == 0 && data[i + 1] == 0 => {
                starts.push(i + 3);
                i += 3;
            }
            _ => i += 3,
        }
    }
    let ends = starts.iter().skip(1).map(|s| s - 3).chain([data.len()]);
    starts
        .iter()
        .zip(ends)
        .map(|(&start, end)| {
            let nal = &data[start..end];
            // A NAL unit never ends in zero, so these belong to the next start code.
            &nal[..nal.iter().rposition(|&b| b != 0).map_or(0, |last| last + 1)]
        })
        .filter(|nal| !nal.is_empty())
        .collect()
}

/// Rebuilds one encoder output: parameter sets in front of every keyframe, no filler.
/// `sets` carries the parameter sets from one call to the next. `None` when there is no picture in it.
pub fn access_unit(data: &[u8], sets: &mut Vec<Vec<u8>>) -> Option<(Vec<u8>, bool)> {
    let mut keyframe = false;
    let mut picture = false;
    let mut fresh = false;
    let mut body = Vec::new();
    for nal in split(data) {
        match kind(nal) {
            SPS => {
                if !fresh {
                    sets.clear();
                }
                fresh = true;
                sets.push(Sps::parse(nal).map_or_else(|| nal.to_vec(), |sps| sps.nal));
            }
            PPS => {
                if !sets.iter().any(|set| set == nal) {
                    sets.push(nal.to_vec());
                }
                fresh = true;
            }
            DELIMITER | FILLER => {}
            other => {
                keyframe |= other == IDR;
                picture |= matches!(other, SLICE | IDR);
                body.push(nal);
            }
        }
    }
    let mut out = Vec::with_capacity(data.len() + 64);
    let sets = sets.iter().filter(|_| keyframe || fresh).map(Vec::as_slice);
    for nal in sets.chain(body) {
        out.extend([0, 0, 0, 1]);
        out.extend(nal);
    }
    picture.then_some((out, keyframe))
}

/// `access_unit` of either codec.
pub fn unit(data: &[u8], sets: &mut Vec<Vec<u8>>, hevc: bool) -> Option<(Vec<u8>, bool)> {
    if hevc {
        hevc::access_unit(data, sets)
    } else {
        access_unit(data, sets)
    }
}

pub struct Sps {
    /// The same parameters, plus BT.709 limited range and "frames are never reordered". Without
    /// the latter many decoders hold back several frames.
    pub nal: Vec<u8>,
    /// Before cropping, so up to 15 pixels more than the picture.
    pub coded: (u32, u32),
    frame_num_bits: u32,
    gaps_allowed: bool,
}

impl Sps {
    /// `None` when it is malformed.
    pub fn parse(nal: &[u8]) -> Option<Self> {
        let mut c = Copier {
            bits: Bits::new(nal.get(1..)?, usize::MAX),
            out: Vec::new(),
        };
        let profile = c.u(8)?;
        c.u(16)?;
        c.ue()?;
        if [100, 110, 122, 244, 44, 83, 86, 118, 128, 138, 139, 134, 135].contains(&profile) {
            let chroma = c.ue()?;
            if chroma == 3 {
                c.u(1)?;
            }
            c.ue()?;
            c.ue()?;
            c.u(1)?;
            if c.u(1)? == 1 {
                for list in 0..if chroma == 3 { 12 } else { 8 } {
                    c.scaling_list(if list < 6 { 16 } else { 64 })?;
                }
            }
        }
        let frame_num_bits = c.ue()?.checked_add(4).filter(|&n| n <= 16)?;
        match c.ue()? {
            0 => {
                c.ue()?;
            }
            1 => {
                c.u(1)?;
                c.ue()?;
                c.ue()?;
                for _ in 0..c.ue()?.min(255) {
                    c.ue()?;
                }
            }
            _ => {}
        }
        let references = c.ue()?;
        let gaps_allowed = c.u(1)? == 1;
        let width = c.ue()?.checked_add(1)?.checked_mul(16)?;
        let height = c.ue()?.checked_add(1)?.checked_mul(16)?;
        let interlaced = c.u(1)? == 0;
        if interlaced {
            c.u(1)?;
        }
        let coded = (width, height.checked_mul(1 + u32::from(interlaced))?);
        c.u(1)?;
        if c.u(1)? == 1 {
            for _ in 0..4 {
                c.ue()?;
            }
        }
        let vui = c.bits.u(1)? == 1;
        c.put(1, 1);
        c.vui(vui, references)?;
        Some(Self {
            nal: [&nal[..1], &c.finish()].concat(),
            coded,
            frame_num_bits,
            gaps_allowed,
        })
    }
}

/// Reads bits of an escaped payload, skipping emulation prevention bytes.
struct Bits {
    data: Vec<u8>,
    at: usize,
}

impl Bits {
    fn new(escaped: &[u8], limit: usize) -> Self {
        let mut zeros = 0;
        let mut data = Vec::new();
        for &b in escaped.iter().take(limit) {
            if zeros >= 2 && b == 3 {
                zeros = 0;
                continue;
            }
            zeros = if b == 0 { zeros + 1 } else { 0 };
            data.push(b);
        }
        Self { data, at: 0 }
    }

    fn u(&mut self, count: u32) -> Option<u32> {
        let mut value = 0;
        for _ in 0..count {
            let byte = self.data.get(self.at / 8)?;
            value = value << 1 | u32::from(byte >> (7 - self.at % 8) & 1);
            self.at += 1;
        }
        Some(value)
    }

    fn ue(&mut self) -> Option<u32> {
        let mut zeros = 0;
        while self.u(1)? == 0 {
            zeros += 1;
            if zeros > 31 {
                return None;
            }
        }
        Some((1 << zeros) - 1 + self.u(zeros)?)
    }
}

/// Copies fields from one bit stream to another, returning them on the way.
struct Copier {
    bits: Bits,
    out: Vec<bool>,
}

impl Copier {
    fn put(&mut self, value: u32, count: u32) {
        self.out
            .extend((0..count).rev().map(|i| value >> i & 1 == 1));
    }

    fn put_ue(&mut self, value: u32) {
        let bits = (value + 1).ilog2() + 1;
        self.put(0, bits - 1);
        self.put(value + 1, bits);
    }

    fn u(&mut self, count: u32) -> Option<u32> {
        let value = self.bits.u(count)?;
        self.put(value, count);
        Some(value)
    }

    fn ue(&mut self) -> Option<u32> {
        let value = self.bits.ue().filter(|&v| v < u32::MAX)?;
        self.put_ue(value);
        Some(value)
    }

    /// Copies a presence flag, or writes zero when there is no VUI to read it from.
    fn flag(&mut self, vui: bool) -> Option<bool> {
        if vui {
            return Some(self.u(1)? == 1);
        }
        self.put(0, 1);
        Some(false)
    }

    fn vui(&mut self, present: bool, references: u32) -> Option<()> {
        // Aspect ratio, where 255 means an explicit one.
        if self.flag(present)? && self.u(8)? == 255 {
            self.u(32)?;
        }
        if self.flag(present)? {
            self.u(1)?; // overscan
        }
        if present && self.bits.u(1)? == 1 {
            self.bits.u(4)?;
            if self.bits.u(1)? == 1 {
                self.bits.u(24)?;
            }
        }
        // Signal type present, unspecified format, limited range, BT.709 three times.
        self.put(1, 1);
        self.put(5, 3);
        self.put(0, 1);
        self.put(1, 1);
        self.put(0x01_01_01, 24);
        if self.flag(present)? {
            self.ue()?; // chroma location, top and bottom field
            self.ue()?;
        }
        if self.flag(present)? {
            self.u(32)?; // timing
            self.u(32)?;
            self.u(1)?;
        }
        let nal_hrd = self.flag(present)?;
        if nal_hrd {
            self.hrd()?;
        }
        let vcl_hrd = self.flag(present)?;
        if vcl_hrd {
            self.hrd()?;
        }
        if nal_hrd || vcl_hrd {
            self.u(1)?;
        }
        self.flag(present)?; // pic_struct
        // Bitstream restriction: motion vectors may leave the picture and are as long as any level
        // allows, no size promise, no reordering, no more buffers than references.
        self.put(0b11, 2);
        for value in [0, 0, 13, 13, 0, references] {
            self.put_ue(value);
        }
        Some(())
    }

    fn scaling_list(&mut self, entries: u32) -> Option<()> {
        if self.u(1)? == 0 {
            return Some(());
        }
        let (mut last, mut next) = (8, 8);
        for _ in 0..entries {
            if next != 0 {
                let code = i64::from(self.ue()?);
                let change = if code % 2 == 1 {
                    (code + 1) / 2
                } else {
                    -code / 2
                };
                next = (last + change).rem_euclid(256);
            }
            if next != 0 {
                last = next;
            }
        }
        Some(())
    }

    fn hrd(&mut self) -> Option<()> {
        let count = self.ue()?.min(31);
        self.u(8)?;
        for _ in 0..=count {
            self.ue()?;
            self.ue()?;
            self.u(1)?;
        }
        self.u(20)?;
        Some(())
    }

    /// Adds the stop bit and the emulation prevention bytes.
    fn finish(mut self) -> Vec<u8> {
        self.put(1, 1);
        let mut out = Vec::new();
        let mut zeros = 0;
        for byte in self.out.chunks(8) {
            let byte = (0..8).fold(0, |b, i| b << 1 | u8::from(byte.get(i) == Some(&true)));
            if zeros >= 2 && byte <= 3 {
                out.push(3);
                zeros = 0;
            }
            zeros = if byte == 0 { zeros + 1 } else { 0 };
            out.push(byte);
        }
        out
    }
}

/// Follows `frame_num`, because the Windows decoder hides a missing reference instead of reporting it.
#[derive(Default)]
pub struct References {
    sps: Option<Sps>,
    last: Option<u32>,
}

impl References {
    /// False when a frame this one depends on never arrived.
    pub fn follows(&mut self, data: &[u8]) -> bool {
        for nal in split(data) {
            match kind(nal) {
                SPS => self.sps = Sps::parse(nal),
                IDR => {
                    self.last = Some(0);
                    return true;
                }
                SLICE => {
                    let Some(sps) = self.sps.as_ref().filter(|sps| !sps.gaps_allowed) else {
                        return true;
                    };
                    // Three Exp-Golomb fields and frame_num fit well within this.
                    let mut bits = Bits::new(&nal[1..], 24);
                    let number = (|| {
                        bits.ue()?;
                        bits.ue()?;
                        bits.ue()?;
                        bits.u(sps.frame_num_bits)
                    })();
                    let next = self.last.map(|n| (n + 1) % (1 << sps.frame_num_bits));
                    if number.is_none() || number != next {
                        return false;
                    }
                    if nal[0] >> 5 & 3 != 0 {
                        self.last = number;
                    }
                    return true;
                }
                _ => {}
            }
        }
        true
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    // x264 1920x1080 High, with VUI and timing.
    const X264: &[u8] = &[
        0x67, 0x64, 0x00, 0x28, 0xac, 0xd9, 0x40, 0x78, 0x02, 0x27, 0xe5, 0xc0, 0x44, 0x00, 0x00,
        0x03, 0x00, 0x04, 0x00, 0x00, 0x03, 0x00, 0xf0, 0x3c, 0x60, 0xc6, 0x58,
    ];

    fn bits(text: &str) -> Vec<bool> {
        text.bytes()
            .filter(|b| *b != b' ')
            .map(|b| b == b'1')
            .collect()
    }

    fn payload(text: &str) -> Vec<u8> {
        Copier {
            bits: Bits::new(&[], 0),
            out: bits(text),
        }
        .finish()
    }

    // Baseline, frame_num of 4 bits, no VUI.
    fn plain_sps() -> Vec<u8> {
        // sps_id, log2_max_frame_num, poc type 2, one reference, no gaps, 40x23 blocks, frames, 8x8, no crop, no VUI
        let mut nal = vec![0x67, 66, 0xc0, 31];
        nal.extend(payload("1 1 011 010 0 00000101000 000010111 1 1 0 0"));
        nal
    }

    fn slice(header: u8, frame_num: &str) -> Vec<u8> {
        let mut nal = vec![0, 0, 1, header];
        nal.extend(payload(&format!("1 00110 1 {frame_num} 1111 1111")));
        nal
    }

    #[test]
    fn splits_both_start_codes_and_drops_padding() {
        let data = [
            0, 0, 0, 1, 0x67, 1, 0, 0, 3, 0, 0, 1, 0x65, 5, 0, 0, 0, 0, 1, 0x41, 7, 0, 0,
        ];
        assert_eq!(
            split(&data),
            [&[0x67, 1, 0, 0, 3][..], &[0x65, 5], &[0x41, 7]]
        );
        assert!(split(&[0, 0]).is_empty());
        assert!(split(&[0, 0, 1]).is_empty());
    }

    #[test]
    fn keyframes_get_the_last_parameter_sets_and_filler_goes() {
        let mut sets = Vec::new();
        let (first, key) = access_unit(
            &[0, 0, 1, 0x67, 9, 0, 0, 1, 0x68, 8, 0, 0, 1, 0x65, 1],
            &mut sets,
        )
        .unwrap();
        assert!(key);
        assert_eq!(split(&first), [&[0x67, 9][..], &[0x68, 8], &[0x65, 1]]);
        let (delta, key) = access_unit(
            &[0, 0, 1, 9, 16, 0, 0, 1, 0x41, 2, 0, 0, 1, 12, 255, 128],
            &mut sets,
        )
        .unwrap();
        assert!(!key);
        assert_eq!(split(&delta), [&[0x41, 2][..]]);
        let (bare, key) = access_unit(&[0, 0, 1, 0x65, 3], &mut sets).unwrap();
        assert!(key);
        assert_eq!(split(&bare), [&[0x67, 9][..], &[0x68, 8], &[0x65, 3]]);
        assert_eq!(access_unit(&[0, 0, 1, 0x67, 7], &mut sets), None);
        assert_eq!(sets, [[0x67, 7]], "headers sent on their own are kept");
    }

    #[test]
    fn rewriting_an_sps_is_stable_and_keeps_its_size() {
        // High profile, where the first scaling list is there and says "use the default".
        let mut scaled = vec![0x67, 100, 0, 31];
        scaled.extend(payload(
            "1 010 1 1 0 1 1 000010001 0000000 1 011 010 0 00000101000 000010111 1 1 0 0",
        ));
        for (original, coded) in [
            (X264.to_vec(), (1920, 1088)),
            (plain_sps(), (640, 368)),
            (scaled, (640, 368)),
        ] {
            let sps = Sps::parse(&original).unwrap();
            assert_ne!(sps.nal, original);
            assert_eq!(sps.nal[..6], original[..6], "profile, level and size stay");
            assert_eq!(sps.coded, coded);
            assert_eq!(
                Sps::parse(&sps.nal).unwrap().nal,
                sps.nal,
                "a second pass changes nothing"
            );
        }
        assert!(Sps::parse(&X264[..8]).is_none(), "truncated");
    }

    #[test]
    fn a_missing_reference_is_noticed_until_the_next_keyframe() {
        let mut key = vec![0, 0, 1];
        key.extend(plain_sps());
        key.extend(slice(0x65, "0000"));
        let mut refs = References::default();
        assert!(!{
            let mut fresh = References {
                sps: Sps::parse(&plain_sps()),
                last: None,
            };
            fresh.follows(&slice(0x41, "0001"))
        });
        assert!(refs.follows(&key));
        assert!(refs.follows(&slice(0x41, "0001")));
        assert!(refs.follows(&slice(0x01, "0010")), "not a reference itself");
        assert!(refs.follows(&slice(0x41, "0010")));
        assert!(!refs.follows(&slice(0x41, "0100")));
        assert!(refs.follows(&key));
        for n in 1..40 {
            assert!(refs.follows(&slice(0x41, &format!("{:04b}", n % 16))));
        }
    }
}
