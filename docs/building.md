<!-- SPDX-License-Identifier: CC-BY-4.0 -->

# Building

bootleg is built with Nix flakes for `x86_64-linux`. You can build with `./build` (using Docker or
Podman, no Nix install required), in a dev container / GitHub Codespaces, or directly with Nix.

## Without Nix (Docker or Podman)

Works on macOS (Apple silicon or Intel via Docker Desktop, OrbStack, Colima, or Podman) and any
Linux distribution (`x86_64` or `arm64`):

```sh
./build optiplex-3050
```

Outputs are copied into `out/<target>/` (for example, `out/optiplex-3050/bootleg-optiplex-3050-<version>+g<commit>.rom`).
Nix state stays inside a named container volume (`bootleg-nix-*`) and never touches the host system.

Other subcommands:

| Command | Action |
|---|---|
| `./build <target> [args...]` | Build `.#<target>` into `out/<target>/` |
| `./build nix <args...>` | Run any `nix` command (e.g. `./build nix flake show`, `./build nix flake update`) |
| `./build shell` | Open an interactive shell with `nix` |
| `./build clean` | Remove `out/` and the container Nix volumes, including those of older Nix versions |

On `x86_64-linux` with Nix already installed, `./build` uses local Nix directly (set
`BOOTLEG_CONTAINER=1` to force the container, or `CONTAINER_RUNTIME=podman` to pick a runtime).

## Dev container / GitHub Codespaces

The repository includes a `.devcontainer/` configuration pinned to `linux/amd64` with Nix and
`bootleg.cachix.org` preconfigured. Open the repo in VS Code Dev Containers, DevPod, or GitHub
Codespaces (which requires neither Nix nor Docker locally) and run `nix build .#optiplex-3050` or
`./build optiplex-3050`.

## With Nix directly

Requirements:

- Nix with flakes
- An `x86_64-linux` build host, or a builder for it:
  - remote builder (`builders` in `nix.conf`)
  - nix-darwin `nix.linux-builder` with Rosetta (Apple silicon)
  - NixOS `boot.binfmt.emulatedSystems = [ "x86_64-linux" ]`

## Outputs

Each `boards/<board>/` has two outputs.

| Target | Result |
|---|---|
| `<board>` (`nix build .#<board>`) | Full image: `bootleg-<board>-<version>+g<commit>.rom`. Contains the Intel ME, so don't publish it |
| `<board>-capsule` (`nix build .#<board>-capsule`) | No ME: unsigned capsule payload (`coreboot.rmap.rom`), BIOS region, descriptor |

## Full image

- Pulls the cached ME-less build and most sources from `bootleg.cachix.org` (the flake's
  `nixConfig`; Nix asks before using it unless you pass `--accept-flake-config`, which `./build`
  enables automatically)
- Fetches coreboot's source, deguard and the ME donor from their own servers. They and the full
  image contain Intel ME firmware or settings, so they aren't cached
- Runs me_cleaner and deguard
- Checks: ME hash, all regions (`descriptor`, `bios`, `intel_me`), and descriptor locks (verified when building the descriptor)

## Version

- The commit date, `YYMMDDHHMM` in UTC. With uncommitted changes, `<commit>` gets `-dirty` appended, but the date stays that of the last commit
- Shown as `bootleg <version>+g<commit>` (SMBIOS BIOS version); the same number is the ESRT version

## Board layout

```
boards/<board>/
  default.nix   # also pins the COREBOOT region, which capsules can't move
  defconfig
  patches/      # optional
  blobs/        # optional
```
