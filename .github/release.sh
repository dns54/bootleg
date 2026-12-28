#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
set -euo pipefail

board=$1
version=$(<result/capsule-version)
guid=$(<result/capsule-guid)
repo=$(printf '%s' "$GITHUB_REPOSITORY" | tr '[:upper:]' '[:lower:]')
id=io.github.${repo/\//.}.$board
url=https://github.com/$GITHUB_REPOSITORY/releases/download/$version
timestamp=$(git log -1 --format=%ct)
edk2=$(nix flake archive --json | jq -r .inputs.edk2.path)
keys=$PWD/keys

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
(umask 077 && printf '%s\n' "$CAPSULE_SIGNER" > "$work/signer.pem")
unset CAPSULE_SIGNER
(umask 077 && openssl pkey -in "$work/signer.pem" -out "$work/signer.key")
openssl x509 -in "$work/signer.pem" -out "$work/signer.crt"
sign() { jcat-tool self-sign --kind sha256 "$@" && jcat-tool sign "$@" "$work/signer.crt" "$work/signer.key"; }

gencap() {
  PYTHONPATH=$edk2/BaseTools/Source/Python python3 "$edk2/BaseTools/Source/Python/Capsule/GenerateCapsule.py" \
    --signer-private-cert "$work/signer.pem" --other-public-cert "$keys/capsule-intermediate.pem" \
    --trusted-public-cert "$keys/capsule-root.pem" "$@"
}

rm -rf dist && mkdir -p dist
cap=bootleg-$board-$version.cap
gencap --encode --output "dist/$cap" --guid "$guid" --capflag PersistAcrossReset \
  --fw-version "$version" --lsv "$version" result/coreboot.rmap.rom
# The firmware accepts only capsules that chain to capsule-root.pem. GenerateCapsule --decode exits
# 0 even if the signature is bad or missing, so check that it found one and had no complaints.
if ! gencap --verbose --decode --output "$work/check" "dist/$cap" > "$work/check.log" 2>&1 ||
  ! grep -q '^EFI_FIRMWARE_IMAGE_AUTHENTICATION' "$work/check.log" ||
  grep -qiE 'warning|error|fail' "$work/check.log"; then
  cat "$work/check.log" >&2
  exit 1
fi
cmp "$work/check.Payload.1.bin" result/coreboot.rmap.rom

component() {
  cat <<EOF
  <component type="firmware">
    <id>$id</id>
    <name>bootleg</name>
    <summary>coreboot firmware for the $board</summary>
    <description><p>coreboot and EDK2, built by bootleg.</p></description>
    <url type="homepage">https://github.com/$GITHUB_REPOSITORY</url>
    <metadata_license>MIT</metadata_license>
    <project_license>GPL-2.0-only AND GPL-2.0-or-later AND BSD-2-Clause-Patent AND LicenseRef-proprietary</project_license>
    <developer_name>bootleg</developer_name>
    <provides><firmware type="flashed">$guid</firmware></provides>
    <custom>
      <value key="LVFS::VersionFormat">number</value>
      <value key="LVFS::UpdateProtocol">org.uefi.capsule</value>
    </custom>
    <releases>
      <release version="$version" timestamp="$timestamp">
        <description><p>Built from commit ${GITHUB_SHA:-$(git rev-parse HEAD)}.</p></description>
        $1
      </release>
    </releases>
  </component>
EOF
}

cab=bootleg-$board-$version.cab
mkdir "$work/cab"
cp "dist/$cap" "$work/cab/firmware.bin"
(
  cd "$work/cab"
  { echo '<?xml version="1.0" encoding="UTF-8"?>'
    component '<checksum type="sha256" filename="firmware.bin" target="content"/>'; } > firmware.metainfo.xml
  sign firmware.jcat firmware.bin
  sign firmware.jcat firmware.metainfo.xml
  gcab -c -n "$OLDPWD/dist/$cab" firmware.bin firmware.metainfo.xml firmware.jcat
)

{
  echo '<?xml version="1.0" encoding="UTF-8"?>'
  echo '<components origin="bootleg">'
  component "<location>$url/$cab</location>
        <checksum type=\"sha256\" target=\"container\">$(sha256sum "dist/$cab" | cut -d' ' -f1)</checksum>
        <size type=\"download\">$(stat -c %s "dist/$cab")</size>"
  echo '</components>'
} | zstd -q -o dist/firmware.xml.zst
(cd dist && sign firmware.xml.zst.jcat firmware.xml.zst)

name=bootleg-$board-$version-source
src=$(nix build --no-link --print-out-paths ".#$board-capsule.source")
tar -C "$src" -cf - --sort=name --mode=u+w --owner=0 --group=0 --numeric-owner --mtime="@$timestamp" \
  --transform "s|^\.|$name|S" . | xz -T0 -6 > "dist/$name.tar.xz"
