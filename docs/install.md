<!-- SPDX-License-Identifier: CC-BY-4.0 -->

# Installing

This page covers the first install. Later updates go through capsules: [updates.md](updates.md).

Writing the full image resets the setup options, the Secure Boot keys and the boot entries.

The jumper, the chip location and disassembly are on the board's page.

## Before you start

- Build the full image: [building.md](building.md)
- For internal flashing, run from a live USB (or be ready to `sync` and remount filesystems
  read-only before cutting power)

## Internal flashing

- If reflashing from bootleg, turn **BIOS Lock** off in setup (`System Configuration → System Features → Security Options`); stock vendor firmware doesn't have this setting
- Unlock the flash with the board's service jumper (descriptor override)
- Boot Linux without kernel lockdown (lockdown blocks flashprog), with `iomem=relaxed` on the kernel command line
- Back up the current ROM **after** unlocking (while locked on stock firmware, the ME region is unreadable and a backup taken without the jumper cannot recover the board). Read it twice, verify flashprog reports no unreadable regions, and compare the two reads:

```sh
sudo flashprog -p internal -r backup1.rom
sudo flashprog -p internal -r backup2.rom
cmp backup1.rom backup2.rom
```

- Flash the full image:

```sh
sudo flashprog -p internal -w bootleg-<board>-<version>+g<commit>.rom
```

- After `VERIFIED`, run `sync` (if not on a live USB) and cut AC power directly instead of rebooting: running firmware may write EFI variables on shutdown against the old flash layout
- Remove the service jumper before powering back on, so the descriptor and ME write locks take effect

## External flashing

- Remove all power
- The programmer must drive 3.3 V on the data lines (many cheap CH341A units drive 5 V)
- Back up the current ROM twice and compare:

```sh
sudo flashprog -p ch341a_spi -r backup1.rom
sudo flashprog -p ch341a_spi -r backup2.rom
cmp backup1.rom backup2.rom
```

- Flash the full image:

```sh
sudo flashprog -p ch341a_spi -w bootleg-<board>-<version>+g<commit>.rom
```

## Recovery

- Flash the backup or a known-good image externally
