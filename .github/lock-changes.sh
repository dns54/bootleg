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
for n in $(jq -r '.nodes.root.inputs | keys[]' "$new"); do
  a=$(rev "$old" "$n") b=$(rev "$new" "$n")
  [ -z "$b" ] || [ "$a" = "$b" ] && continue
  if [ -z "$a" ]; then
    echo "| $n | (added) | \`${b:0:12}\` | — |"
    continue
  fi
  url=$(jq -r --arg n "$n" '(.nodes.root.inputs[$n] | strings) as $k | .nodes[$k].locked | .url // "https://github.com/\(.owner)/\(.repo)"' "$new")
  case $url in
    https://review.coreboot.org/*) link=https://github.com/coreboot/${url#https://review.coreboot.org/}/compare/$a...$b ;;
    *) link=$url/compare/$a...$b ;;
  esac
  echo "| $n | \`${a:0:12}\` | \`${b:0:12}\` | [log]($link) |"
done

a=$(rev "$old" coreboot) b=$(rev "$new" coreboot)
[ -z "$a" ] || [ -z "$b" ] || [ "$a" = "$b" ] && exit 0
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
git clone -q --bare --filter=blob:none https://review.coreboot.org/coreboot "$work/coreboot.git"
echo
echo '### coreboot commits in files bootleg patches'
echo
shopt -s nullglob
patches=(patches/coreboot/*.patch boards/*/patches/*.patch)
files=()
if [ "${#patches[@]}" -gt 0 ]; then
  mapfile -t files < <(sed -n -e 's|^--- a/||p' -e 's|^+++ b/||p' "${patches[@]}" | sort -u)
fi
if [ "${#files[@]}" -gt 0 ]; then
  log=$(git -C "$work/coreboot.git" log --oneline --no-decorate "$a..$b" -- "${files[@]}")
else
  log=''
fi
echo "$(git -C "$work/coreboot.git" rev-list --count "$a..$b") commits in total, $(printf '%s' "$log" | grep -c . || true) of them here:"
echo
echo '```'
echo "${log:-(none)}"
echo '```'
