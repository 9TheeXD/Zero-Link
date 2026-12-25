#!/usr/bin/env bash
# Writes the winget manifest of version $1 into the folder $3, with the hash of its setup $2.
set -euo pipefail
version=$1 sha=$(sha256sum "$2" | cut -c1-64) out=$3
id=9TheeXD.ZeroLink
site=https://zerolink.yumistack.net repo=https://github.com/9TheeXD/Zero-Link
[ "$(basename "$2")" = "ZeroLink-$version-Windows.exe" ]
mkdir -p "$out"
# 1.9.0 is what komac, which sends them, writes into one of the files. All have to say the same.
manifest() { # type, file; the rest comes from stdin
  {
    echo "# yaml-language-server: \$schema=https://aka.ms/winget-manifest.$1.1.9.0.schema.json"
    printf 'PackageIdentifier: %s\nPackageVersion: %s\n' "$id" "$version"
    cat
    printf 'ManifestType: %s\nManifestVersion: 1.9.0\n' "$1"
  } > "$out/$2.yaml"
}

manifest version "$id" <<YAML
DefaultLocale: en-US
YAML

# winget knows by itself that NSIS takes /S and /D=. The name, publisher and version in Windows' list of
# apps are those below, so it needs no AppsAndFeaturesEntries.
manifest installer "$id.installer" <<YAML
Platform:
- Windows.Desktop
MinimumOSVersion: 10.0.17763.0
InstallerType: nullsoft
Scope: machine
InstallModes:
- interactive
- silent
- silentWithProgress
UpgradeBehavior: install
ElevationRequirement: elevationRequired
ProductCode: Zero-Link
ReleaseDate: $(date -u +%F)
Installers:
- Architecture: x64
  InstallerUrl: $repo/releases/download/v$version/ZeroLink-$version-Windows.exe
  InstallerSha256: ${sha^^}
YAML

manifest defaultLocale "$id.locale.en-US" <<YAML
PackageLocale: en-US
Publisher: 9TheeXD
PublisherUrl: https://github.com/9TheeXD
PublisherSupportUrl: $repo/issues
PrivacyUrl: $site/privacy/
PackageName: Zero Link
PackageUrl: $site/en/
License: MIT
LicenseUrl: $repo/blob/main/LICENSE
Copyright: Copyright (c) 2026 9TheeXD
ShortDescription: See and control your devices from each other over your own network, with SSH and SFTP.
Description: |-
  Zero Link links Windows, Linux, Android and iOS devices directly over your own network, without an account
  and without a server in between. See and control a screen, send files, share the clipboard, and use SSH and
  SFTP with sessions that reconnect by themselves.
Moniker: zero-link
Tags:
- remote-control
- remote-desktop
- screen-sharing
- sftp
- ssh
- terminal
ReleaseNotesUrl: $repo/releases/tag/v$version
YAML

manifest locale "$id.locale.th-TH" <<YAML
PackageLocale: th-TH
Publisher: 9TheeXD
PackageName: Zero Link
PackageUrl: $site/
License: MIT
ShortDescription: ดูและควบคุมอุปกรณ์ของคุณข้ามเครื่องกัน ผ่านเครือข่ายของคุณเอง พร้อม SSH และ SFTP
Description: |-
  Zero Link เชื่อม Windows, Linux, Android และ iOS เข้าหากันโดยตรงในเครือข่ายของคุณ ไม่ต้องสมัครบัญชี
  ไม่ผ่านเซิร์ฟเวอร์กลาง ดูและคุมหน้าจอ ส่งไฟล์ แชร์ข้อความที่คัดลอก และใช้ SSH กับ SFTP ที่ต่อกลับเองเมื่อเน็ตหลุด
YAML
