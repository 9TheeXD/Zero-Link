#!/usr/bin/env bash
# Makes the AppImage $2 of the Linux bundle $1. Has to run on Ubuntu 24.04, the oldest system it is for:
# its GStreamer goes inside. Everything with a GPU driver, GTK or a sound server behind it comes from the
# system that runs it.
# Needs gstreamer1.0-{pipewire,plugins-bad,plugins-base,plugins-good} and zsync.
set -euo pipefail
bundle=$1 out=$(realpath -m "$2") id=net.yumistack.zerolink
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

get() { # url, sha256, file
  curl -fsSL --retry 5 --retry-all-errors -o "$work/$3" "$1"
  echo "$2 *$work/$3" | sha256sum -c -
}
get https://github.com/AppImage/appimagetool/releases/download/1.9.1/appimagetool-x86_64.AppImage \
  ed4ce84f0d9caff66f50bcca6ff6f35aae54ce8135408b3fa33abfc3cb384eb0 appimagetool
get https://github.com/AppImage/type2-runtime/releases/download/20251108/runtime-x86_64 \
  2fca8b443c92510f1483a883f60061ad09b46b978b2631c807cd873a47ec260d runtime

system=/usr/lib/x86_64-linux-gnu
app=$work/AppDir/usr/lib/zero-link
mkdir -p "$work/AppDir/usr/lib"
cp -r "$bundle" "$app"
mv "$app/share" "$work/AppDir/usr/"
rm "$app/lib/libdartjni.so" # Flutter brings it for Android. It needs Java.
cp packaging/linux/AppRun "$work/AppDir/"
chmod +x "$work/AppDir/AppRun"
ln -s "usr/share/applications/$id.desktop" "usr/share/icons/hicolor/512x512/apps/$id.png" "$work/AppDir/"
ln -s "$id.png" "$work/AppDir/.DirIcon"

# The app is MIT, so nothing under the GPL may come in: no gst-libav, whose FFmpeg has x264 and x265, no
# gst-plugins-ugly, no libayatana-appindicator (its libayatana-indicator is GPL). All of these are LGPL,
# MIT or BSD. Look at the licence of a library before you add it.
plugins=(app coreelements nvcodec openh264 pipewire pulseaudio va videoconvertscale videoparsersbad)
libraries=(libdw.so.1 libgstallocators-1.0.so.0 libgstapp-1.0.so.0 libgstaudio-1.0.so.0 libgstbase-1.0.so.0
  libgstcodecparsers-1.0.so.0 libgstcodecs-1.0.so.0 libgstcuda-1.0.so.0 libgstgl-1.0.so.0 libgstpbutils-1.0.so.0
  libgstreamer-1.0.so.0 libgsttag-1.0.so.0 libgstva-1.0.so.0 libgstvideo-1.0.so.0 libgudev-1.0.so.0
  libbz2.so.1.0 libopenh264.so.7 liborc-0.4.so.0 libunwind.so.8)
from_system='^(ld-linux-x86-64|lib(EGL|GL|X11|X11-xcb|Xau|atk-1\.0|c|cairo|cairo-gobject|dl|drm|elf|epoxy|gbm|gcc_s'\
'|fontconfig|gdk-3|gdk_pixbuf-2\.0|gio-2\.0|glib-2\.0|gmodule-2\.0|gobject-2\.0|gtk-3|harfbuzz|lzma|m|pango-1\.0|pangocairo-1\.0'\
'|pipewire-0\.3|pthread|pulse|rt|stdc\+\+|udev|va|va-drm|wayland-(client|cursor|egl)|xcb|z|zstd))\.so'
mkdir "$app/lib/gstreamer-1.0"
files=("$system"/gstreamer1.0/gstreamer-1.0/gst-plugin-scanner "${libraries[@]/#/$system/}")
cp -L "${files[@]}" "$app/lib/"
for plugin in "${plugins[@]}"; do files+=("$system/gstreamer-1.0/libgst$plugin.so"); done
cp "${files[@]: -${#plugins[@]}}" "$app/lib/gstreamer-1.0/"
patchelf --set-rpath '$ORIGIN' "$app"/lib/*.so* "$app/lib/gst-plugin-scanner"
patchelf --set-rpath '$ORIGIN/..' "$app"/lib/gstreamer-1.0/*

missing=$(find "$app" -type f -exec sh -c 'readelf -d "$1" 2>/dev/null' _ {} \; | sed -n 's/.*(NEEDED).*\[\(.*\)\]/\1/p' |
  sort -u | grep -vxF "$(ls "$app/lib")" | grep -vE "$from_system" || true)
if [ -n "$missing" ]; then echo "Neither inside nor expected on the system:" $missing >&2; exit 1; fi

# What the licences ask for: their texts, and where the source is.
licences=$work/AppDir/usr/share/licenses
install -Dm644 "$app/LICENSE" "$licences/zero-link/LICENSE"
cp /usr/share/common-licenses/{GPL-3,LGPL-2,LGPL-2.1,LGPL-3} "$licences/"
echo "The libraries inside come unchanged from Ubuntu, except for where they look for each other. Their source:" > "$licences/SOURCES"
for file in "${files[@]}"; do
  package=$(dpkg -S "$file" 2>/dev/null || dpkg -S "${file#/usr}")
  echo "${package%%:*}"
done | sort -u | while read -r package; do
  install -Dm644 "/usr/share/doc/$package/copyright" -t "$licences/$package"
  dpkg-query -W -f 'https://launchpad.net/ubuntu/+source/${source:Package}/${source:Version}\n' "$package:amd64"
done | sort -u >> "$licences/SOURCES"

chmod +x "$work/appimagetool"
mkdir -p "$(dirname "$out")"
cd "$(dirname "$out")" # the .zsync file lands here
ARCH=x86_64 "$work/appimagetool" --appimage-extract-and-run --runtime-file "$work/runtime" \
  --updateinformation 'gh-releases-zsync|9TheeXD|Zero-Link|latest-all|ZeroLink-*-Linux-x86_64.AppImage.zsync' \
  "$work/AppDir" "$out"
