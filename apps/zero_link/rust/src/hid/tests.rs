use super::*;

const PHONE: Place = Place {
    turns: 0,
    width: 1200,
    height: 2400,
    touch: true,
};
const MOUSE: Place = Place {
    touch: false,
    ..PHONE
};

/// The sizes of the reports that a system reads out of the map, by their numbers.
fn sizes(map: &[u8]) -> Vec<(u8, usize)> {
    let (mut id, mut size, mut count, mut depth) = (0, 0, 0, 0);
    let mut bits = std::collections::BTreeMap::new();
    let mut rest = map;
    while let [head, tail @ ..] = rest {
        let length = [0, 1, 2, 4][usize::from(head & 3)];
        let value = (0..length).fold(0, |v, i| v | usize::from(tail[i]) << (8 * i));
        match head & 0xfc {
            0x84 => id = value as u8,
            0x74 => size = value,
            0x94 => count = value,
            0x80 => *bits.entry(id).or_insert(0) += size * count,
            0xa0 => depth += 1,
            0xc0 => depth -= 1,
            _ => {}
        }
        rest = &tail[length..];
    }
    assert_eq!(depth, 0, "a collection stays open");
    bits.into_iter().map(|(id, bits)| (id, bits / 8)).collect()
}

fn to(x: f32, y: f32) -> Input {
    Input::MoveTo {
        display: String::new(),
        x: (x * 65535.0) as u16,
        y: (y * 65535.0) as u16,
    }
}

fn button(button: Button, down: bool) -> Input {
    Input::Button { button, down }
}

/// Whether the first finger touches, where, and how many fingers there are.
fn finger(report: &Report) -> (bool, u16, u16, u8) {
    assert_eq!(report.id, TOUCH);
    let part = |at: usize| u16::from_le_bytes([report.data[at], report.data[at + 1]]);
    (report.data[0] == 1, part(2), part(4), report.data[30])
}

#[test]
fn the_map_describes_the_reports_and_fits() {
    let map = report_map();
    assert_eq!(sizes(&map), REPORTS);
    assert!(map.len() <= 512, "{} bytes", map.len());
}

#[test]
fn a_tap_stays_as_long_as_ios_needs() {
    let mut hands = Hands::default();
    let now = Instant::now();
    assert_eq!(hands.take(to(0.25, 0.5), &PHONE, now), []);
    let down = hands.take(button(Button::Left, true), &PHONE, now);
    assert_eq!(finger(&down[0]), (true, 2500, 5000, 1));
    let up = hands.take(button(Button::Left, false), &PHONE, now);
    assert_eq!(finger(&up[0]), (false, 2500, 5000, 1));
    assert_eq!(up[0].after, TAP);
    assert_eq!(finger(&up[1]), (false, 0, 0, 0));
    // A real press was long enough already.
    hands.take(button(Button::Right, true), &PHONE, now);
    let up = hands.take(button(Button::Right, false), &PHONE, now + LONG);
    assert_eq!(up[0].after, PACE);
}

#[test]
fn a_turned_device_is_touched_where_its_panel_is() {
    let expected = [(2500, 1000), (1000, 7500), (7500, 9000), (9000, 2500)];
    for (turns, (x, y)) in (0..).zip(expected) {
        let place = Place { turns, ..PHONE };
        let mut hands = Hands::default();
        hands.take(to(0.25, 0.1), &place, Instant::now());
        let down = hands.take(button(Button::Left, true), &place, Instant::now());
        assert_eq!(finger(&down[0]), (true, x, y, 1), "{turns} turns");
    }
}

#[test]
fn a_wheel_is_a_finger_that_goes_the_other_way_and_rests() {
    let mut hands = Hands::default();
    let now = Instant::now();
    hands.take(to(0.5, 0.5), &PHONE, now);
    let notch = Input::Scroll { dx: 0.0, dy: 1.0 };
    let swipe = hands.take(notch.clone(), &PHONE, now);
    assert_eq!(finger(&swipe[0]), (true, 5000, 5000, 1));
    // 800 points high: 60 for the notch and 12 so that it is no tap.
    assert_eq!(finger(&swipe[1]), (true, 5000, 4100, 1));
    let more = hands.take(notch.clone(), &PHONE, now);
    assert_eq!(finger(&more[0]), (true, 5000, 3350, 1));
    assert_eq!(hands.rest(now), []);
    let up = hands.rest(now + STILL);
    assert_eq!(finger(&up[0]), (false, 5000, 3350, 1));
    // At the edge it lifts, and starts anew.
    let far = Input::Scroll { dx: 0.0, dy: 50.0 };
    assert_eq!(hands.take(far, &PHONE, now).len(), 4);
    assert_eq!(finger(&hands.take(notch, &PHONE, now)[0]).2, 5000);
}

#[test]
fn a_mouse_moves_by_points_and_finds_the_edge() {
    let mut hands = Hands::default();
    let now = Instant::now();
    let moved = |report: &Report| {
        assert_eq!(report.id, POINTER);
        let part = |at: usize| i16::from_le_bytes([report.data[at], report.data[at + 1]]);
        (report.data[0], part(1), part(3))
    };
    hands.take(to(0.5, 0.5), &MOUSE, now);
    let step = hands.take(to(0.75, 0.5), &MOUSE, now);
    assert_eq!(moved(&step[0]), (0, 100, 0));
    // The pointer there may be anywhere, so it is pushed all the way.
    let step = hands.take(to(0.0, 0.5), &MOUSE, now);
    assert!(moved(&step[0]).1 <= -399, "{step:?}");
    // Parts of a point add up.
    let little = Input::Move { dx: 1.5, dy: 0.0 };
    assert_eq!(hands.take(little.clone(), &MOUSE, now), []);
    assert_eq!(hands.take(little, &MOUSE, now).len(), 1);
    let down = hands.take(button(Button::Right, true), &MOUSE, now);
    assert_eq!(moved(&down[0]), (2, 0, 0));
    let up = hands.take(Input::ReleaseAll, &MOUSE, now);
    assert_eq!(moved(&up[0]), (0, 0, 0));
}

#[test]
fn keys_and_text() {
    let mut hands = Hands::default();
    let mut key = |usage, down| {
        let reports = hands.take(Input::Key { usage, down }, &PHONE, Instant::now());
        let reports = reports.into_iter().map(|r| (r.id, r.data));
        reports.collect::<Vec<_>>()
    };
    let keys = |modifiers, key| (KEYS, vec![modifiers, 0, key, 0, 0, 0, 0, 0]);
    // Copy is no way home, the key alone is.
    assert_eq!(key(0xe3, true), [keys(8, 0)]);
    assert_eq!(key(0x06, true), [keys(8, 6)]);
    assert_eq!(key(0x06, false), [keys(8, 0)]);
    assert_eq!(key(0xe3, false), [keys(0, 0)]);
    key(0xe3, true);
    let home = [keys(0, 0), (HOME, vec![0x40, 0]), (HOME, vec![0, 0])];
    assert_eq!(key(0xe3, false), home);
    assert_eq!(key(0x1234, true), []);

    let text = Input::Text("ก\n😀".into());
    let text = Hands::default().take(text, &PHONE, Instant::now());
    let units: Vec<_> = text.iter().map(|r| [r.data[0], r.data[1]]).collect();
    let none = [0, 0];
    assert_eq!(
        units,
        [[0x01, 0x0e], none, [0x3d, 0xd8], none, [0, 0xde], none]
    );
}

#[test]
fn a_fast_mouse_does_not_queue_and_nothing_stays_held() {
    let (queue, inputs) = mpsc::channel();
    for i in 0..1000 {
        queue.send((to(i as f32 / 1000.0, 0.5), PHONE)).unwrap();
    }
    queue.send((button(Button::Left, true), PHONE)).unwrap();
    queue.send((to(0.1, 0.5), PHONE)).unwrap();
    queue.send((to(0.2, 0.5), PHONE)).unwrap();
    drop(queue);
    let mut sent = Vec::new();
    work(&inputs, |report| sent.push(finger(report)));
    let expected = [
        (true, 9990, 5000, 1),
        (true, 2000, 5000, 1),
        (false, 2000, 5000, 1),
        (false, 0, 0, 0),
    ];
    assert_eq!(sent, expected);
}

#[tokio::test]
async fn only_the_owner_lets_a_device_pair() {
    let (told, mut heard) = tokio::sync::mpsc::unbounded_channel();
    let port = Arc::new(Port {
        tell: Box::new(move |status| drop(told.send(status))),
        write: Mutex::default(),
        asked: Mutex::default(),
    });
    for yes in [true, false] {
        let asking = port.clone();
        let asks = tokio::spawn(async move { asking.ask(Some("012345".into())).await });
        assert_eq!(
            heard.recv().await,
            Some(Status::Asks(Some("012345".into())))
        );
        let sender = lock(&port.asked).take().unwrap();
        sender.send(yes).unwrap();
        assert_eq!(asks.await.unwrap(), yes);
    }
}
