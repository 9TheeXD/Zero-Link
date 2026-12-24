//! An Xbox 360 controller through ViGEmBus, a driver that the owner of this PC installs on their own.
use crate::{Pad, inject::NoController};
use anyhow::{Context, Result};
use vigem_client::{Client, TargetId, XButtons, XGamepad, Xbox360Wired};

/// Whether this computer has the driver, and it runs.
pub fn installed() -> bool {
    Client::connect().is_ok()
}

pub struct Controller(Xbox360Wired<Client>);

impl Controller {
    pub fn new(rumble: impl Fn(u8, u8) + Send + 'static) -> Result<Self> {
        let client = Client::connect().context(NoController)?;
        let mut target = Xbox360Wired::new(client, TargetId::XBOX360_WIRED);
        target.plugin()?;
        target.wait_ready()?;
        // Its thread ends when the controller is unplugged.
        target
            .request_notification()?
            .spawn_thread(move |_, wanted| rumble(wanted.large_motor, wanted.small_motor));
        Ok(Self(target))
    }

    pub fn update(&mut self, pad: Pad) -> Result<()> {
        Ok(self.0.update(&XGamepad {
            buttons: XButtons { raw: pad.buttons },
            left_trigger: pad.left_trigger,
            right_trigger: pad.right_trigger,
            thumb_lx: pad.left.0,
            thumb_ly: pad.left.1,
            thumb_rx: pad.right.0,
            thumb_ry: pad.right.1,
        })?)
    }
}
