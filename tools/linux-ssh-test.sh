#!/usr/bin/env bash
# Runs the real app on a virtual screen against a real sshd and a linked device on this machine.
# Needs openssh-server, tmux, xvfb, gnome-keyring, dbus and imagemagick. The pictures it takes stay
# in the folder given as the only argument.
set -euo pipefail
pictures=$(mkdir -p "$1" && cd "$1" && pwd)
export SSH_TEST_DIR
SSH_TEST_DIR=$(mktemp -d)
trap 'cp "$SSH_TEST_DIR"/*.png "$pictures" 2>/dev/null; kill $(jobs -p) 2>/dev/null; rm -rf "$SSH_TEST_DIR"' EXIT

ssh-keygen -qt ed25519 -N '' -f "$SSH_TEST_DIR/host_key"
[ "$(id -u)" != 0 ] || mkdir -p /run/sshd
cat > "$SSH_TEST_DIR/sshd_config" <<CONFIG
HostKey $SSH_TEST_DIR/host_key
AuthorizedKeysFile $SSH_TEST_DIR/authorized_keys
StrictModes no
UsePAM no
PasswordAuthentication no
PermitRootLogin prohibit-password
PidFile none
Subsystem sftp internal-sftp
SetEnv TMUX_TMPDIR=$SSH_TEST_DIR
CONFIG

device=(cargo test --locked -p rust_lib_zero_link --lib)
"${device[@]}" --no-run
(cd apps/zero_link && flutter build linux --debug -t integration_test/ssh_test.dart)

export ALLOWED=$SSH_TEST_DIR/allowed
touch "$ALLOWED"
"${device[@]}" -- --ignored --nocapture the_device_of_the_app_test > "$SSH_TEST_DIR/device.log" 2>&1 &
until grep -q '://.*pair' "$SSH_TEST_DIR/device.log"; do sleep 1; done
PAIRING_URI=$(grep -om1 '[a-z]*://[^ ]*pair[^ ]*' "$SSH_TEST_DIR/device.log" | sed -E 's/([?#])h=[^&]*/\1h=127.0.0.1/')
export PAIRING_URI

export XDG_DATA_HOME=$SSH_TEST_DIR/data XDG_CONFIG_HOME=$SSH_TEST_DIR/config
export SSH_DATA=$XDG_DATA_HOME/io.github.theexd.zerolink
export LIBGL_ALWAYS_SOFTWARE=1
# A keyring of its own.
(cd apps/zero_link && dbus-run-session -- xvfb-run -a -s '-screen 0 1280x800x24' bash -c \
  'echo -n test | gnome-keyring-daemon --unlock --components=secrets > /dev/null &&
   flutter test integration_test/ssh_test.dart -d linux')
