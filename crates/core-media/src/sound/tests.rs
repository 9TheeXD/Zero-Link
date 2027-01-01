use super::*;

fn tone(frames: usize) -> Vec<f32> {
    let sample = |i: usize| (i as f32 * 440.0 * std::f32::consts::TAU / RATE as f32).sin() / 2.0;
    (0..frames * FRAME).map(|i| sample(i / 2)).collect()
}

fn loudness(samples: &[f32]) -> f32 {
    (samples.iter().map(|s| s * s).sum::<f32>() / samples.len() as f32).sqrt()
}

fn packets(packer: &mut Packer, samples: &[f32]) -> Vec<Vec<u8>> {
    let mut packets = Vec::new();
    // Devices give any size.
    for part in samples.chunks(700) {
        let send = |packet: &[u8]| packets.push(packet.to_vec());
        packer.push(part, send).unwrap();
    }
    packets
}

fn play(ear: &mut Ear, frames: usize) -> Vec<f32> {
    let mut out = vec![9.0; frames * FRAME];
    for part in out.chunks_mut(256) {
        ear.fill(part);
    }
    out
}

#[test]
fn a_tone_comes_out_as_it_went_in() {
    let mut ear = Ear::new(7).unwrap();
    assert_eq!(loudness(&play(&mut ear, 3)), 0.0);
    let sent = packets(&mut Packer::new(7).unwrap(), &tone(20));
    assert_eq!(sent.len(), 20);
    sent.iter().for_each(|packet| ear.push(packet));
    let heard = play(&mut ear, 20);
    let expected = loudness(&tone(20));
    assert!((loudness(&heard[4 * FRAME..]) - expected).abs() < 0.02);
    // Then it fades, and does not repeat for ever.
    play(&mut ear, 10);
    assert_eq!(loudness(&play(&mut ear, 5)), 0.0);
}

#[test]
fn a_lost_packet_leaves_no_hole() {
    let mut ear = Ear::new(7).unwrap();
    let mut sent = packets(&mut Packer::new(7).unwrap(), &tone(20));
    sent.remove(10);
    sent.iter().for_each(|packet| ear.push(packet));
    for frame in play(&mut ear, 20).chunks(FRAME).skip(1) {
        assert!(loudness(frame) > 0.2);
    }
}

#[test]
fn silence_is_not_sent() {
    let mut packer = Packer::new(7).unwrap();
    let silence = vec![0.0; 100 * FRAME];
    assert!(packets(&mut packer, &silence).is_empty());
    assert_eq!(packets(&mut packer, &tone(5)).len(), 5);
    assert_eq!(packets(&mut packer, &silence).len(), QUIET as usize);
    let again = &packets(&mut packer, &tone(1))[0];
    assert_eq!(again[..12], [0, 0, 0, 0, 0, 0, 0, 7, 0, 0, 0, 25]);
}

#[test]
fn whatever_arrives_is_bounded() {
    let mut ear = Ear::new(7).unwrap();
    let sent = packets(&mut Packer::new(8).unwrap(), &tone(3));
    sent.iter().for_each(|packet| ear.push(packet));
    ear.push(&[]);
    ear.push(&[0; 12]);
    ear.push(&[0, 0, 0, 0, 0, 0, 0, 7, 0, 0, 0, 1]);
    ear.push(&[7; 5000]);
    assert!(ear.jitter.waiting.is_empty() && !ear.is_unheard());

    let mut random = 1u32;
    let mut next = || {
        random ^= random << 13;
        random ^= random >> 17;
        random ^= random << 5;
        random
    };
    for i in 0..5000 {
        let number = if i % 3 == 0 { next() } else { i };
        let mut packet = 7u64.to_be_bytes().to_vec();
        packet.extend(number.to_be_bytes());
        packet.extend((0..next() % 1100).map(|_| next() as u8));
        ear.push(&packet);
        assert!(ear.jitter.waiting.len() <= MAX_WAITING);
        if i % 2 == 0 {
            assert!(play(&mut ear, 1).iter().all(|s| s.is_finite()));
        }
    }
}

#[test]
fn it_tells_when_no_speaker_takes_the_sound() {
    let mut ear = Ear::new(7).unwrap();
    assert!(!ear.is_unheard());
    let sent = packets(&mut Packer::new(7).unwrap(), &tone(1));
    ear.push(&sent[0]);
    assert!(ear.is_unheard());
    ear.push(&sent[0]);
    play(&mut ear, 1);
    assert!(!ear.is_unheard());
}

/// Its content is its number.
fn push(jitter: &mut Jitter, number: u32) {
    jitter.push(number, vec![number as u8]);
}

fn one(number: u8) -> Pulled {
    Pulled::One(vec![number])
}

#[test]
fn packets_play_in_order_and_late_ones_not_at_all() {
    let mut jitter = Jitter::default();
    push(&mut jitter, 1);
    assert_eq!(jitter.pull(), Pulled::Nothing);
    push(&mut jitter, 0);
    push(&mut jitter, 3);
    let pulled = [(); 4].map(|()| jitter.pull());
    assert_eq!(pulled, [one(0), one(1), Pulled::Lost, one(3)]);
    push(&mut jitter, 2);
    assert!(jitter.waiting.is_empty());
}

#[test]
fn a_late_packet_makes_the_delay_longer_until_it_is_not_needed() {
    let mut jitter = Jitter::default();
    let mut number = 0;
    let mut second = |jitter: &mut Jitter, stall: u32| {
        let mut lost = 0;
        for i in 0..100 {
            if i >= stall {
                // What was held up comes at once.
                for _ in 0..if i == stall { stall + 1 } else { 1 } {
                    push(jitter, number);
                    number += 1;
                }
            }
            lost += u32::from(matches!(jitter.pull(), Pulled::Lost | Pulled::Nothing));
        }
        lost
    };
    assert_eq!(second(&mut jitter, 0), 1);
    assert_eq!(jitter.waiting.len(), 1);
    // The first stall is heard, but not the next one of the same length.
    assert_eq!(second(&mut jitter, 5), 4);
    assert_eq!(jitter.waiting.len(), 5);
    assert_eq!(second(&mut jitter, 5), 0);
    for _ in 0..2 * WINDOW / 100 + 4 {
        assert_eq!(second(&mut jitter, 0), 0);
    }
    assert!(jitter.waiting.len() <= START, "{}", jitter.waiting.len());
}

#[test]
fn a_long_hold_up_is_skipped() {
    let mut jitter = Jitter::default();
    (0..3).for_each(|n| push(&mut jitter, n));
    (0..20).for_each(|_| drop(jitter.pull()));
    assert!(!jitter.playing);
    (3..=3 + MAX_WAITING as u32).for_each(|n| push(&mut jitter, n));
    assert_eq!(jitter.waiting.len(), KEPT);
    assert_eq!(jitter.pull(), one(3 + (MAX_WAITING - KEPT) as u8 + 1));
    // Another count begins.
    push(&mut jitter, 100_000);
    push(&mut jitter, 100_001);
    assert_eq!(jitter.pull(), one(100_000u32 as u8));
}

#[test]
fn lost_packets_are_counted_and_late_ones_are_not() {
    let mut count = Count::default();
    assert_eq!(count.lost(), None);
    [7, 9, 8, 10].into_iter().for_each(|n| count.push(n));
    assert_eq!(count.lost(), Some(0.0));
    assert_eq!(count.lost(), None);
    [11, 14].into_iter().for_each(|n| count.push(n));
    assert_eq!(count.lost(), Some(0.5));
    // Another count begins.
    [100_000, 100_001].into_iter().for_each(|n| count.push(n));
    assert_eq!(count.lost(), Some(0.0));
}
