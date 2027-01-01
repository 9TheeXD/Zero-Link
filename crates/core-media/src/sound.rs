//! What the shared device plays, next to its video: every packet holds 10 ms of Opus. Packets may
//! get lost, because sound that comes late is worth nothing.
//!
//! Samples are 48 kHz stereo everywhere, interleaved.
use anyhow::Result;
use opus::{Application, Bitrate, Channels, Decoder, Encoder};
use std::collections::BTreeMap;

/// Gets what the device plays. An error is the last thing it gets. Must not block.
pub type Heard = Box<dyn FnMut(Result<&[f32]>) + Send>;
/// Fills the buffer with what comes next. Called at the pace of the speaker.
pub type Fill = Box<dyn FnMut(&mut [f32]) + Send>;

pub const RATE: u32 = 48_000;
/// Samples in a packet, of both channels.
pub const FRAME: usize = 960;
/// What a viewer gets that asks for nothing else.
pub const BITS_PER_SECOND: u32 = 128_000;
/// Fits the smallest packet of a link.
const MAX_OPUS: usize = 1000;

/// So many silent frames are sent before nothing is.
const QUIET: u32 = 20;
const SILENCE: f32 = 1e-4;

/// Frames that wait before it plays.
const START: usize = 2;
/// More than this is late, and skipped.
const MAX_WAITING: usize = 40;
/// What is left then: the link may be held up as long again, and more is too late for the picture.
const KEPT: usize = 20;
/// Pulls between two looks at how many frames always waited, which is delay without use.
/// A radio is held up every few seconds, so a shorter look forgets it before the next time.
const WINDOW: u32 = 4500;
/// Gaps up to here are filled from the sound before them.
const MAX_CONCEALED: u32 = 5;
/// Numbers this far apart belong to something else.
const FAR: u32 = 500;

/// Makes packets of what the device plays.
pub struct Packer {
    encoder: Encoder,
    stream: u64,
    next: u32,
    waiting: Vec<f32>,
    quiet: u32,
}

impl Packer {
    /// `stream` is the number that `Ear` expects.
    pub fn new(stream: u64) -> Result<Self> {
        let mut encoder = Encoder::new(RATE, Channels::Stereo, Application::LowDelay)?;
        // At this bitrate more cannot be heard, and a phone has other work.
        encoder.set_complexity(5)?;
        let mut packer = Self {
            encoder,
            stream,
            next: 0,
            waiting: Vec::new(),
            quiet: QUIET,
        };
        packer.set_bitrate(BITS_PER_SECOND)?;
        Ok(packer)
    }

    /// It comes from the viewer, so anything is taken.
    pub fn set_bitrate(&mut self, bits_per_second: u32) -> Result<()> {
        let bits = bits_per_second.clamp(24_000, 510_000) as i32;
        Ok(self.encoder.set_bitrate(Bitrate::Bits(bits))?)
    }

    pub fn push(&mut self, samples: &[f32], mut send: impl FnMut(&[u8])) -> Result<()> {
        self.waiting.extend_from_slice(samples);
        let (frames, rest) = self.waiting.as_chunks::<FRAME>();
        for frame in frames {
            let silent = frame.iter().all(|s| s.abs() < SILENCE);
            self.quiet = if silent { self.quiet + 1 } else { 0 };
            if self.quiet > QUIET {
                self.quiet = QUIET;
                continue;
            }
            let mut packet = [0; 12 + MAX_OPUS];
            packet[..8].copy_from_slice(&self.stream.to_be_bytes());
            packet[8..12].copy_from_slice(&self.next.to_be_bytes());
            let size = self.encoder.encode_float(frame, &mut packet[12..])?;
            self.next = self.next.wrapping_add(1);
            send(&packet[..12 + size]);
        }
        self.waiting = rest.to_vec();
        Ok(())
    }
}

/// Plays the packets of one `Packer`.
pub struct Ear {
    stream: u64,
    decoder: Decoder,
    jitter: Jitter,
    frame: [f32; FRAME],
    /// Samples of `frame` that were played.
    played: usize,
    arrived: bool,
    filled: bool,
    count: Count,
}

/// Of the packets since somebody asked.
#[derive(Default)]
struct Count {
    got: u32,
    /// The newest number, and the one that was it at the last question.
    newest: Option<(u32, u32)>,
}

impl Ear {
    pub fn new(stream: u64) -> Result<Self> {
        Ok(Self {
            stream,
            decoder: Decoder::new(RATE, Channels::Stereo)?,
            jitter: Jitter::default(),
            frame: [0.0; FRAME],
            played: FRAME,
            arrived: false,
            filled: false,
            count: Count::default(),
        })
    }

    /// Ignores what is no packet for it.
    pub fn push(&mut self, packet: &[u8]) {
        if let Some((stream, rest)) = packet.split_first_chunk()
            && let Some((number, opus)) = rest.split_first_chunk()
            && u64::from_be_bytes(*stream) == self.stream
            && (1..=MAX_OPUS).contains(&opus.len())
        {
            let number = u32::from_be_bytes(*number);
            self.count.push(number);
            self.jitter.push(number, opus.into());
            self.arrived = true;
        }
    }

    pub fn fill(&mut self, mut out: &mut [f32]) {
        self.filled = true;
        while !out.is_empty() {
            if self.played == FRAME {
                self.next_frame();
                self.played = 0;
            }
            let size = out.len().min(FRAME - self.played);
            let (now, later) = out.split_at_mut(size);
            now.copy_from_slice(&self.frame[self.played..][..size]);
            self.played += size;
            out = later;
        }
    }

    /// Whether packets came since the last call and no speaker took them.
    pub fn is_unheard(&mut self) -> bool {
        let filled = std::mem::take(&mut self.filled);
        std::mem::take(&mut self.arrived) && !filled
    }

    /// The share of packets since the last call that got lost. None when there were none.
    pub fn lost(&mut self) -> Option<f32> {
        self.count.lost()
    }

    fn next_frame(&mut self) {
        self.frame = match self.jitter.pull() {
            Pulled::Nothing => [0.0; FRAME],
            Pulled::Lost => self.decode(&[]),
            Pulled::One(packet) => self.decode(&packet),
            Pulled::Two(first, second) => {
                let (mut mixed, second) = (self.decode(&first), self.decode(&second));
                for (i, (sample, next)) in mixed.iter_mut().zip(second).enumerate() {
                    *sample += (next - *sample) * (i / 2) as f32 / (FRAME / 2) as f32;
                }
                mixed
            }
        };
    }

    /// What cannot be decoded is guessed from what came before it, like an empty packet.
    fn decode(&mut self, packet: &[u8]) -> [f32; FRAME] {
        let mut frame = [0.0; FRAME];
        for packet in [packet, &[]] {
            if self.decoder.decode_float(packet, &mut frame, false).ok() == Some(FRAME / 2) {
                return frame;
            }
        }
        [0.0; FRAME]
    }
}

impl Count {
    fn push(&mut self, number: u32) {
        let (newest, _) = *self.newest.get_or_insert((number, number.wrapping_sub(1)));
        let ahead = number.wrapping_sub(newest) as i32;
        if ahead.unsigned_abs() > FAR {
            *self = Self::default();
            return self.push(number);
        }
        self.got += 1;
        if let Some((newest, _)) = &mut self.newest
            && ahead > 0
        {
            *newest = number;
        }
    }

    fn lost(&mut self) -> Option<f32> {
        let (newest, before) = self.newest.as_mut()?;
        let sent = newest.wrapping_sub(*before);
        *before = *newest;
        let got = std::mem::take(&mut self.got);
        (sent > 0).then(|| sent.saturating_sub(got) as f32 / sent as f32)
    }
}

#[derive(Debug, PartialEq)]
enum Pulled {
    Nothing,
    Lost,
    One(Vec<u8>),
    /// To be played in the time of one.
    Two(Vec<u8>, Vec<u8>),
}

/// Puts packets in order and hides that they do not come evenly. A packet that is late makes the
/// delay longer by as much, and delay that was not needed for a while is taken out again. That also
/// makes up for the two devices' clocks.
#[derive(Default)]
struct Jitter {
    waiting: BTreeMap<u32, Vec<u8>>,
    next: Option<u32>,
    playing: bool,
    /// Pulls in a row without their packet.
    missing: u32,
    /// Since the start of the window.
    pulls: u32,
    fewest: usize,
    /// Frames to get rid of.
    spare: usize,
}

impl Jitter {
    fn push(&mut self, number: u32, packet: Vec<u8>) {
        if let Some(next) = self.next {
            let ahead = number.wrapping_sub(next) as i32;
            if ahead.unsigned_abs() > FAR {
                *self = Self::default();
            } else if ahead < 0 {
                return;
            }
        }
        self.waiting.insert(number, packet);
        if self.waiting.len() > MAX_WAITING {
            while self.waiting.len() > KEPT {
                self.waiting.pop_first();
            }
            self.skip_to_first();
        }
    }

    fn skip_to_first(&mut self) {
        self.next = self.waiting.first_key_value().map(|(number, _)| *number);
        self.missing = 0;
    }

    fn take(&mut self) -> Option<Vec<u8>> {
        let next = self.next?;
        let packet = self.waiting.remove(&next)?;
        self.next = Some(next.wrapping_add(1));
        Some(packet)
    }

    fn pull(&mut self) -> Pulled {
        if !self.playing {
            if self.waiting.len() < START {
                return Pulled::Nothing;
            }
            self.skip_to_first();
            self.playing = true;
            (self.pulls, self.fewest, self.spare) = (0, usize::MAX, 0);
        }
        self.fewest = self.fewest.min(self.waiting.len());
        self.pulls += 1;
        if self.pulls == WINDOW {
            self.spare = self.fewest.saturating_sub(START);
            (self.pulls, self.fewest) = (0, usize::MAX);
        }
        if self.missing == MAX_CONCEALED && !self.waiting.is_empty() {
            self.skip_to_first();
        }
        if let Some(packet) = self.take() {
            self.missing = 0;
            // Not one after the other, which would be heard.
            if self.spare > 0
                && self.pulls.is_multiple_of(5)
                && let Some(second) = self.take()
            {
                self.spare -= 1;
                return Pulled::Two(packet, second);
            }
            return Pulled::One(packet);
        }
        if self.missing == MAX_CONCEALED {
            // It may just be silent there.
            self.playing = false;
            self.missing = 0;
            return Pulled::Nothing;
        }
        self.missing += 1;
        // With others there it is lost. Without, it may still come, and playing waits for it.
        if !self.waiting.is_empty() {
            self.next = self.next.map(|next| next.wrapping_add(1));
        }
        Pulled::Lost
    }
}

#[cfg(test)]
mod tests;
