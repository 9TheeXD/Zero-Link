#!/usr/bin/env bash
# Pushes the PKGBUILD and .SRCINFO in the folder $1 to the AUR, with the private key in AUR_SSH_KEY.
set -euo pipefail
files=$(realpath "$1")
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
install -m600 /dev/stdin "$work/key" <<<"$AUR_SSH_KEY"
# SHA256:RFzBCUItH9LZS0cKB5UE6ceAYhBD5C8GeOBip8Z11+4, as on the front page of aur.archlinux.org.
echo 'aur.archlinux.org ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIEuBKrPzbawxA/k2g6NcyV5jmqwJ2s+zpgZGZ7tpLIcN' > "$work/known_hosts"
export GIT_SSH_COMMAND="ssh -i $work/key -o IdentitiesOnly=yes -o UserKnownHostsFile=$work/known_hosts"
remote=${AUR_REMOTE:-ssh://aur@aur.archlinux.org/zero-link-bin.git}
git -c init.defaultBranch=master clone "$remote" "$work/aur"
cp "$files"/{PKGBUILD,.SRCINFO} "$work/aur/"
cd "$work/aur"
git add PKGBUILD .SRCINFO
git diff --cached --quiet && exit # the release was run again
git -c user.name=9TheeXD -c user.email=9TheeXD@users.noreply.github.com commit -m "Update to $(sed -n 's/^pkgver=//p' PKGBUILD)"
git push origin HEAD:master
