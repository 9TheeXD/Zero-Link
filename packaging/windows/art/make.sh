#!/usr/bin/env bash
# Draws the pictures of setup again: the panel for each scale of Windows, and the two icons.
# Needs rsvg-convert and ImageMagick.
set -euo pipefail
cd "$(dirname "$0")"
for scale in 100 125 150 175 200; do
  rsvg-convert -w $((240 * scale / 100)) panel.svg | convert - -background '#10201b' -flatten -colors 64 -type Palette -compress none "BMP3:panel-$scale.bmp"
done
icon() { # name, background, ring, slash
  for size in 16 20 24 32 40 48 64 128 256; do
    sed -e "s/#10201b/BACK/; s/#eef4f1/RING/; s/#5fd6b2/$4/; s/BACK/$2/; s/RING/$3/" ../../../apps/zero_link/assets/icon/icon_desktop.svg |
      rsvg-convert -w $size -o "$1-$size.png"
  done
  convert $(printf "$1-%s.png " 16 20 24 32 40 48 64 128 256) "$1.ico"
  rm "$1"-*.png
}
icon setup '#5fd6b2' '#10201b' '#ffffff'
icon uninstall '#56627f' '#ffffff' '#c3cad9'
