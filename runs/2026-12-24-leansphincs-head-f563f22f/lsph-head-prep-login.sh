#!/bin/bash
# Login node (network). New checkout of lean-sphincs at their HEAD f563f22f next to the d06a1ad1 one (which stays as
# archived). Source only: the job copies dependency builds from the old checkout (lake-manifest.json, lakefile and
# lean-toolchain are unchanged between d06a1ad1 and f563f22f; checked below). Scope register 24 Dec.
set -euo pipefail
PIN=f563f22fd4c0b08921627a74915a1b9e7422285d; OLD=d06a1ad1e1173ff2a8fcdcfd7233e633ab85423f
for B in /projects/F202600071INOVIAVERTICECRIATIVO/lean-sphincs-replay /projects/F202600071INOVIAVERTICECRIATIVO/arm-replay; do
  N=$B/lean-sphincs-f563f22f
  if [ -e $N ]; then echo "$N exists (from an earlier try), checking it"; else
    git clone -q --no-checkout https://github.com/ethereum/lean-sphincs.git $N
    git -C $N -c advice.detachedHead=false checkout -q $PIN; fi
  test -z "$(git -C $N status --short)" || { echo "$N has local changes, stopping"; exit 2; }
  test "$(git -C $N rev-parse HEAD)" = $PIN
  # lakefile.toml gained only the opt-in `Challenge` lib (#71, not a default target, states theorems with sorry):
  # accept additions only, no removed lines; log the diff.
  d=$(git -C $N diff --numstat $OLD $PIN -- formal/lakefile.toml | awk '{print $2}'); echo "lakefile.toml lines removed: ${d:-0}"
  [ "${d:-0}" = 0 ] || { echo "lakefile.toml lost lines, stopping"; exit 3; }
  git -C $N diff $OLD $PIN -- formal/lakefile.toml | grep '^+[^+]'
  for f in formal/lake-manifest.json formal/lakefile.lean formal/lean-toolchain; do
    a=$( (git -C $N show $OLD:$f 2>/dev/null || echo MISSING) | sha256sum | cut -c1-16); b=$( (git -C $N show $PIN:$f 2>/dev/null || echo MISSING) | sha256sum | cut -c1-16)
    [ "$a" = "$b" ] && echo "same $f $a" || { echo "DIFFERS $f $a $b"; exit 3; }
  done
  test "$(git -C $B/lean-sphincs rev-parse HEAD)" = $OLD
  echo "$B: new checkout at $(git -C $N rev-parse --short HEAD), $(git -C $N ls-files formal | grep -c '\.lean$') .lean files in formal/"
done
