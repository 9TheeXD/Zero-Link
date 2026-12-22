//! Where each display sits on the Wayland desktop.
use anyhow::{Context, Result};
use wayland_client::{
    Connection, Dispatch, Proxy, QueueHandle, delegate_noop,
    globals::{GlobalListContents, registry_queue_init},
    protocol::{wl_output::WlOutput, wl_registry::WlRegistry},
};
use wayland_protocols::xdg::xdg_output::zv1::client::{
    zxdg_output_manager_v1::ZxdgOutputManagerV1,
    zxdg_output_v1::{Event, ZxdgOutputV1},
};

/// Logical pixels.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Output {
    name: String,
    x: i32,
    y: i32,
    width: i32,
    height: i32,
}

#[derive(Default)]
struct State(Vec<Output>);

pub fn list() -> Result<Vec<Output>> {
    let connection = Connection::connect_to_env().context("no Wayland desktop")?;
    let (globals, mut queue) = registry_queue_init::<State>(&connection)?;
    let handle = queue.handle();
    let manager: ZxdgOutputManagerV1 = globals.bind(&handle, 2..=3, ())?;
    let mut state = State::default();
    for global in globals.contents().clone_list() {
        if global.interface == WlOutput::interface().name {
            let output: WlOutput = globals.registry().bind(global.name, 1, &handle, ());
            manager.get_xdg_output(&output, &handle, state.0.len());
            state.0.push(Output::default());
        }
    }
    queue.roundtrip(&mut state)?;
    Ok(state.0)
}

/// The place on `display`, on axes of 0..=65535 that span all displays.
pub fn position(outputs: &[Output], display: &str, x: u16, y: u16) -> Result<(i32, i32)> {
    let output = match outputs {
        [only] => only,
        many => many
            .iter()
            .find(|output| output.name == display)
            .with_context(|| format!("no display {display:?}"))?,
    };
    let axis = |at: u16, of: fn(&Output) -> (i32, i32)| {
        let start = outputs.iter().map(|output| of(output).0).min().unwrap_or(0);
        let end = outputs
            .iter()
            .map(|output| of(output).0 + of(output).1)
            .max();
        let (from, size) = of(output);
        // libinput maps back with `n * size / 65536`; aim at the middle of the pixel.
        let pixel = f64::from(at) / 65535.0 * f64::from(size - 1) + 0.5 + f64::from(from - start);
        (pixel * 65536.0 / f64::from(end.unwrap_or(1) - start)) as i32
    };
    Ok((
        axis(x, |output| (output.x, output.width)),
        axis(y, |output| (output.y, output.height)),
    ))
}

impl Dispatch<ZxdgOutputV1, usize> for State {
    fn event(
        state: &mut Self,
        _: &ZxdgOutputV1,
        event: Event,
        &index: &usize,
        _: &Connection,
        _: &QueueHandle<Self>,
    ) {
        let output = &mut state.0[index];
        match event {
            Event::LogicalPosition { x, y } => (output.x, output.y) = (x, y),
            Event::LogicalSize { width, height } => (output.width, output.height) = (width, height),
            Event::Name { name } => output.name = name,
            _ => {}
        }
    }
}

impl Dispatch<WlRegistry, GlobalListContents> for State {
    fn event(
        _: &mut Self,
        _: &WlRegistry,
        _: <WlRegistry as Proxy>::Event,
        _: &GlobalListContents,
        _: &Connection,
        _: &QueueHandle<Self>,
    ) {
    }
}

delegate_noop!(State: ignore WlOutput);
delegate_noop!(State: ZxdgOutputManagerV1);

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn positions() {
        let output = |name: &str, x, y, width, height| Output {
            name: name.into(),
            x,
            y,
            width,
            height,
        };
        let left = output("DP-1", -1080, -200, 1080, 1920);
        let right = output("eDP-1", 0, 0, 2560, 1440);
        let both = [left.clone(), right];
        // What the desktop makes of it, in pixels from its top left corner.
        let pixel = |display, x, y| {
            let (x, y) = position(&both, display, x, y).unwrap();
            (x * (1080 + 2560) / 65536, y * 1920 / 65536)
        };
        assert_eq!(pixel("DP-1", 0, 0), (0, 0));
        assert_eq!(pixel("DP-1", 65535, 65535), (1079, 1919));
        assert_eq!(pixel("eDP-1", 0, 0), (1080, 200));
        assert_eq!(pixel("eDP-1", 65535, 65535), (3639, 1639));
        assert!(position(&both, "HDMI-1", 0, 0).is_err());
        assert!(position(&[left], "whatever the capture calls it", 0, 0).is_ok());
    }

    #[test]
    #[ignore = "needs a Wayland desktop"]
    fn lists() {
        let outputs = list().unwrap();
        println!("{outputs:?}");
        assert!(!outputs.is_empty());
        assert!(
            outputs
                .iter()
                .all(|o| !o.name.is_empty() && o.width > 0 && o.height > 0)
        );
    }
}
