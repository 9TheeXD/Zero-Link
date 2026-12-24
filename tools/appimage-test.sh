#!/usr/bin/env bash
# Looks for GPL parts in the AppImage $1, then starts it on a Debian without GStreamer until it listens
# for peers. Needs docker and gst-inspect-1.0.
set -euo pipefail
image=$(realpath "$1")
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"
"$image" --appimage-extract > /dev/null
gpl=$(find squashfs-root/usr/lib | grep -iE '(x264|x265|libav(codec|format|util|filter)|libsw(scale|resample)|postproc|gstlibav|ayatana|dbusmenu|faad|mpeg2|dvd|dtsdec)' || true)
gpl+=$(grep -rl -- --enable-gpl squashfs-root/usr/lib || true)
if [ -n "$gpl" ]; then echo "GPL, so it cannot be inside: $gpl" >&2; exit 1; fi

docker run --rm -v "$image:/zero-link.AppImage" -v "$work/squashfs-root:/app" -v "$(command -v gst-inspect-1.0):/gst-inspect" debian:trixie-slim bash -euc '
  export DEBIAN_FRONTEND=noninteractive
  apt-get update -qq
  apt-get install -qq -y --no-install-recommends iproute2 libegl1 libgles2 libgl1-mesa-dri libgtk-3-0t64 libpipewire-0.3-0t64 libpulse0 \
    libva-drm2 libva2 xauth xvfb > /dev/null
  lib=/app/usr/lib/zero-link/lib
  export GST_PLUGIN_SYSTEM_PATH_1_0=$lib/gstreamer-1.0 GST_PLUGIN_SCANNER_1_0=$lib/gst-plugin-scanner
  for part in appsink appsrc h264parse openh264dec openh264enc pipewiresrc pulsesink pulsesrc videoconvert; do
    LD_LIBRARY_PATH=$lib /gst-inspect "$part" > /dev/null || { echo "The AppImage lacks $part"; exit 1; }
  done
  # Their elements are only there with the hardware.
  for plugin in nvcodec va; do LD_LIBRARY_PATH=$lib /gst-inspect "$plugin" | grep Version; done
  unset GST_PLUGIN_SYSTEM_PATH_1_0 GST_PLUGIN_SCANNER_1_0
  data=~/.local/share
  mkdir -p $data/io.github.theexd.zerolink && touch $data/io.github.theexd.zerolink/kept # from up to 0.2
  APPIMAGE_EXTRACT_AND_RUN=1 xvfb-run -a /zero-link.AppImage &
  for _ in {1..30}; do
    ss -Hlunp | grep "zero[-_]link" | grep -qv ":5353 " && test -e $data/net.yumistack.zerolink/kept && exit 0 # 5353 is mDNS
    sleep 1
  done
  echo "The AppImage never opened its port"; exit 1'
