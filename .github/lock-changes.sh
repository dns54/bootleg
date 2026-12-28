#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
set -euo pipefail

old=$1 new=$2
rev() { jq -r --arg n "$2" '(.nodes.root.inputs[$n] | strings) as $k | .nodes[$k].locked.rev // empty' "$1"; }

echo "Weekly \`nix flake update\`. The build check on this pull request shows whether bootleg's patches"
echo "still apply. Before merging, drop the patches upstream now contains."
echo
echo "Don't push to this branch: the next weekly run resets it. Fix patches on a branch made from"
echo "this one, and merge that instead."
echo
echo '| Input | From | To | Commits |'
echo '|---|---|---|---|'
for n in $(jq -rs 'map(.nodes.root.inputs | keys[]) | unique[]' "$old" "$new"); do
  a=$(rev "$old" "$n") b=$(rev "$new" "$n")
  [ "$a" = "$b" ] && continue
  if [ -z "$a" ]; then
    echo "| $n | (added) | \`${b:0:12}\` | — |"
    continue
  fi
  if [ -z "$b" ]; then
    echo "| $n | \`${a:0:12}\` | (removed) | — |"
    continue
  fi
  url=$(jq -r --arg n "$n" '(.nodes.root.inputs[$n] | strings) as $k | .nodes[$k].locked | .url // "https://github.com/\(.owner)/\(.repo)"' "$new")
  case $url in
    https://review.coreboot.org/*) link=https://github.com/coreboot/${url#https://review.coreboot.org/}/compare/$a...$b ;;
    *) link=$url/compare/$a...$b ;;
  esac
  echo "| $n | \`${a:0:12}\` | \`${b:0:12}\` | [log]($link) |"
done

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
shopt -s nullglob

# List the new commits of an input that touch files its patches change.
patched_files_log() {
  local name=$1 url=$2 a=$3 b=$4 log='' repo=$work/$1.git files=()
  shift 4
  [ -z "$a" ] || [ -z "$b" ] || [ "$a" = "$b" ] && return
  git clone -q --bare --filter=blob:none "$url" "$repo"
  # A rebased branch no longer contains the old revision.
  git -C "$repo" cat-file -e "$a^{commit}" 2>/dev/null || git -C "$repo" fetch -q --filter=blob:none origin "$a"
  if [ "$#" -gt 0 ]; then
    mapfile -t files < <(sed -n -e 's|^--- a/||p' -e 's|^+++ b/||p' "$@" | tr -d '\r' | sort -u)
  fi
  if [ "${#files[@]}" -gt 0 ]; then
    log=$(git -C "$repo" log --oneline --no-decorate "$a..$b" -- "${files[@]}")
  fi
  echo
  echo "### $name commits in files bootleg patches"
  echo
  echo "$(git -C "$repo" rev-list --count "$a..$b") commits in total, $(printf '%s' "$log" | grep -c . || true) of them here:"
  echo
  echo '```'
  echo "${log:-(none)}"
  echo '```'
}

# iPXE's source comes from nixpkgs.
ipxe_tag() {
  curl -fsSL "https://raw.githubusercontent.com/NixOS/nixpkgs/$(rev "$1" nixpkgs)/pkgs/by-name/ip/ipxe/package.nix" |
    sed -n 's/^  version = "\(.*\)";$/v\1/p'
}

patched_files_log coreboot https://review.coreboot.org/coreboot "$(rev "$old" coreboot)" "$(rev "$new" coreboot)" \
  patches/coreboot/*.patch boards/*/patches/*.patch
patched_files_log edk2 https://github.com/MrChromebox/edk2 "$(rev "$old" edk2)" "$(rev "$new" edk2)" patches/edk2/*.patch
patched_files_log ipxe https://github.com/ipxe/ipxe "$(ipxe_tag "$old")" "$(ipxe_tag "$new")" patches/ipxe/*.patch
