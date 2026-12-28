<!-- SPDX-License-Identifier: CC-BY-4.0 -->

# Updates

- Signed UEFI capsule, capsule-on-disk, ESRT
- Rewrites only the `COREBOOT` region. Descriptor, ME, EFI variables, flash layout unchanged
- Works with BIOS Lock on: SMM allows full-flash writes only in a boot where the OS requested an update
- EDK2 always resets at the end of the update boot, before booting anything
- Setup options keep their values, so a changed default doesn't reach an installed machine
- Independent of the bootloader and Secure Boot
- Refuses older versions (`YYMMDDHHMM`, the commit date)

## fwupd

Each push to `main` publishes a release: the signed capsule, its fwupd cabinet, and the
metadata (`firmware.xml.zst` plus `.jcat`). fwupd trusts both once it has bootleg's root and
intermediate certificates. Run this in a clone of this repository, for `keys/`:

```sh
for d in /etc/pki/fwupd /etc/pki/fwupd-metadata; do
  sudo install -Dm644 -t $d keys/*.pem
done
sudo tee /etc/fwupd/remotes.d/bootleg.conf <<'EOF'
[fwupd Remote]
Enabled=true
Title=bootleg
MetadataURI=https://github.com/dns54/bootleg/releases/latest/download/firmware.xml.zst
EOF
fwupdmgr refresh
fwupdmgr update
```

After this setup, only the last two commands are needed for each update.

### Proxmox VE

Run the commands above as root, without `sudo`. fwupd finds the ESP through `udisks2`, which
Proxmox leaves out because of problems on hypervisors, so it warns `UEFI ESP partition not detected`.
Tell it where the ESP is mounted instead, before `fwupdmgr refresh`.

`findmnt /boot/efi` shows whether the ESP is mounted there. With ZFS or `proxmox-boot-tool` it isn't:
`proxmox-boot-tool status` lists the ESPs by UUID. Add the one the first boot entry
(`efibootmgr -v`) uses to `/etc/fstab`, and mount it:

```sh
echo 'UUID=<uuid> /boot/efi vfat defaults,nofail 0 0' >> /etc/fstab
mkdir -p /boot/efi
systemctl daemon-reload
mount /boot/efi
```

Then:

```sh
mkdir -p /etc/systemd/system/fwupd.service.d
cat > /etc/systemd/system/fwupd.service.d/esp.conf <<'EOF'
[Service]
Environment=FWUPD_UEFI_ESP_PATH=/boot/efi
ReadWritePaths=/boot/efi
EOF
systemctl daemon-reload
systemctl restart fwupd
```

The update restarts the host, which stops its VMs and containers.

## Manual

Copy the capsule (`.cap` from the release) to `\EFI\UpdateCapsule\` on the ESP, set bit 2 of
`OsIndications`, and reboot. With the ESP at `/boot`:

```sh
sudo install -Dm644 -t /boot/EFI/UpdateCapsule bootleg-*.cap
v=/sys/firmware/efi/efivars/OsIndications-8be4df61-93ca-11d2-aa0d-00e098032b8c
[ -e $v ] && sudo chattr -i $v
printf '\007\000\000\000\004\000\000\000\000\000\000\000' | sudo tee $v > /dev/null
sudo reboot
```

- EDK2 finds the ESP through the first active boot entry: it must name a file on the ESP

## Signing

CI signs with `.github/release.sh`, which runs EDK2's `GenerateCapsule.py` and builds the
cabinet and metadata. To sign by hand with your own keys, first replace and commit
`keys/capsule-root.pem` and `keys/capsule-intermediate.pem` (the build embeds `capsule-root.pem`
into the ROM and verifies signatures against both), then run:

```sh
nix build .#<board>-capsule
CAPSULE_SIGNER="$(cat signer.pem)" GITHUB_REPOSITORY=<owner>/<repo> \
  nix shell --inputs-from . nixpkgs#coreutils nixpkgs#diffutils nixpkgs#gitMinimal \
  nixpkgs#gnugrep nixpkgs#libjcat nixpkgs#gcab nixpkgs#zstd nixpkgs#python3 \
  nixpkgs#openssl nixpkgs#jq nixpkgs#gnutar nixpkgs#xz \
  -c .github/release.sh <board>
```

- Chain: root (`keys/capsule-root.pem`, built into the ROM) → intermediate
  (`keys/capsule-intermediate.pem`) → signer, which signs both the capsule and the fwupd files
- `signer.pem` holds the signer key and certificate. CI has it as the `CAPSULE_SIGNER`
  secret of the `release` environment, which only `main` can use:
  `gh secret set CAPSULE_SIGNER --env release < signer.pem`
- The root and intermediate keys stay offline
- A leaked signer can't be revoked: the firmware accepts any certificate under the root, and
  doesn't check expiry. With it and root access, anyone can install their own capsule, even one
  with a version high enough to block later updates. To recover, make a new root and chain, and
  release firmware that trusts the new root, signed with the old chain. A machine stays exposed
  until it runs that release

## Risks and limits

- A ROM built from your own commit has that commit's date as its version. Releases from older
  commits aren't offered until upstream commits after it; to get back on track, check out an
  upstream release commit (or `main`), build the image locally, and flash it with `flashprog`
- One firmware copy: power loss during the write (about one minute) needs an external programmer
- Not by capsule: flash layout, descriptor, ME. Use [internal flashing](install.md#internal-flashing)
  with the service jumper and BIOS Lock off, or external
