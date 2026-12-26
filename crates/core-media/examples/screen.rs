//! `screen <seconds> [out.h264]` captures the primary display at 60 fps and prints how long each
//! step takes. Play a video or move a window meanwhile, a still screen sends nothing. Keeps nothing
//! of what it saw, unless given a file.

#[cfg(windows)]
fn main() -> anyhow::Result<()> {
    use anyhow::Context;
    use core_media::windows::{Capture, Timing, displays};
    use core_media::{Output, Settings};
    use std::io::Write;
    use std::time::{Duration, Instant};

    let mut args = std::env::args().skip(1);
    let usage = "usage: screen <seconds> [out.h264]";
    let seconds: u64 = args.next().context(usage)?.parse().context(usage)?;
    let mut file = args.next().map(std::fs::File::create).transpose()?;

    let displays = displays()?;
    for d in &displays {
        println!(
            "{} {} {}x{} primary: {}",
            d.id, d.name, d.width, d.height, d.primary
        );
    }
    let display = displays
        .iter()
        .find(|d| d.primary)
        .context("no primary display")?;
    let settings = Settings {
        max_size: 1920,
        fps: 60,
        bits_per_second: 20_000_000,
        hevc: false,
    };
    let (sender, outputs) = std::sync::mpsc::channel();
    let capture = Capture::start(
        &display.id,
        settings,
        || true,
        move |output| {
            let _ = sender.send(output);
        },
    )?;

    let (mut timings, mut sizes, mut keyframes) = (Vec::<Timing>::new(), Vec::new(), 0);
    let (mut cursors, mut size) = (0, (0, 0));
    let start = Instant::now();
    let end = start + Duration::from_secs(seconds);
    let mut asked = false;
    while Instant::now() < end {
        if let Ok(output) = outputs.recv_timeout(Duration::from_millis(100)) {
            match output? {
                Output::Frame(frame) => {
                    if let Some(file) = &mut file {
                        file.write_all(&frame.data)?;
                    }
                    sizes.push(frame.data.len());
                    keyframes += u32::from(frame.keyframe);
                    size = (frame.width, frame.height);
                }
                Output::Cursor(_) => cursors += 1,
                Output::Displays(_) | Output::Resized => {}
            }
        }
        if !asked && start.elapsed() > Duration::from_secs(seconds) / 2 {
            asked = true;
            capture.request_keyframe();
        }
        timings.extend(capture.stats().timings);
    }
    let took = start.elapsed().as_secs_f64();
    let stats = capture.stats();
    let stopping = Instant::now();
    drop(capture);
    println!(
        "stopped in {:.1} ms",
        stopping.elapsed().as_secs_f64() * 1000.0
    );

    println!(
        "encoder: {}, holds back {} frames",
        stats.encoder, stats.held
    );
    println!("display {:?} encoded as {size:?}", stats.size);
    for note in &stats.notes {
        println!("note: {note}");
    }
    let bytes: usize = sizes.iter().sum();
    println!(
        "{} frames, {:.1} fps, {:.2} Mbit/s, largest {} KB, {keyframes} keyframes, {cursors} cursors",
        sizes.len(),
        sizes.len() as f64 / took,
        bytes as f64 * 8.0 / took / 1e6,
        sizes.iter().max().unwrap_or(&0) / 1000,
    );
    println!(
        "ms, over {} frames that changed   median    p95    max",
        timings.len()
    );
    let print = |name: &str, step: &dyn Fn(&Timing) -> Duration| {
        let mut ms: Vec<f64> = timings
            .iter()
            .map(|t| step(t).as_secs_f64() * 1000.0)
            .collect();
        ms.sort_by(f64::total_cmp);
        let at = |part: f64| ms.get((ms.len() as f64 * part) as usize).or(ms.last());
        println!(
            "{name:<32} {:>8.2} {:>6.2} {:>6.2}",
            at(0.5).unwrap_or(&0.0),
            at(0.95).unwrap_or(&0.0),
            at(1.0).unwrap_or(&0.0),
        );
    };
    print("change on screen until convert", &|t| t.wait);
    print("convert (hand over to the GPU)", &|t| t.convert);
    print("encode (with the GPU's convert)", &|t| t.encode);
    print("all", &|t| t.wait + t.convert + t.encode);
    Ok(())
}

#[cfg(not(windows))]
fn main() {
    eprintln!("only Windows can capture so far");
}
