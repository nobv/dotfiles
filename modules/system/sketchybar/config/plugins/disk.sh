#!/usr/bin/env bash

# Free disk space, with what Docker holds on the line above. Docker's disks grow
# with build cache and never say so; once the volume fills, the machine freezes
# instead of failing loudly.
#
# The Data volume, not `/`: `/` is the sealed system volume, so its used and
# capacity figures say nothing about user data. Free space is shared across the
# APFS container and would read the same on either.
#
# Thresholds are free GiB, not a percentage. What runs out is absolute room for
# swap and the next build, and on a large disk 90% used can still leave plenty.
#
# Only Docker gets a line: it grows fastest and is cheap to measure. Caches that
# grow slowly (uv, ~/Library/Caches) take tens of seconds to total, so they are
# left to the free-space colour.

source "$(dirname "$0")/../colors.sh"
source "$(dirname "$0")/../stacked.sh"

WARN_GIB=20
CRIT_GIB=10

# Docker Desktop's default location. The file is sparse: `ls` reports the size
# limit set in Settings, while `du` reports the blocks it actually holds.
DOCKER_RAW="$HOME/Library/Containers/com.docker.docker/Data/vms/0/data/Docker.raw"

# Docker Sandboxes (sbx) keeps every sandbox's snapshots and block volumes here,
# gigabytes per run. A few hundred files, so `du` takes milliseconds; `sbx df`
# would need a Docker login.
SBX_DIR="$HOME/Library/Application Support/com.docker.sandboxes"

# KiB in, "28G" / "3.6G" / "512M" out. One decimal only below 10G, where it
# still changes the reading.
human() {
  awk -v k="$1" 'BEGIN {
    g = k / 1048576
    if (g >= 10)     printf "%dG", g
    else if (g >= 1) printf "%.1fG", g
    else             printf "%dM", k / 1024
  }'
}

kib() { du -sk "$1" 2>/dev/null | awk '{ print $1 }'; }

free_kib="$(df -k /System/Volumes/Data 2>/dev/null | awk 'NR == 2 { print $4 }')"
docker_kib="$(kib "$DOCKER_RAW")"
sbx_kib="$(kib "$SBX_DIR")"

body="$PILL"

if [ -z "$free_kib" ]; then
  # Same reasoning as battery.sh: a blank item would read as "nothing wrong".
  icon="$ICON_WARN"
  cap="$RED"
  body="$PILL_WARN"
  label="disk?"
else
  icon="$ICON_DISK"
  label="$(human "$free_kib") free"
  free_gib=$((free_kib / 1048576))
  if [ "$free_gib" -lt "$CRIT_GIB" ]; then
    cap="$RED"
    body="$PILL_WARN"
  elif [ "$free_gib" -lt "$WARN_GIB" ]; then
    cap="$ORANGE"
  else
    # Every hue in colors.sh is taken, and a disk with room needs no attention.
    cap="$COMMENT"
  fi
fi

# Kept apart rather than summed: each is cleaned up with a different command
# (`docker builder prune`, `sbx prune`).
top=""
[ -n "$docker_kib" ] && top="$ICON_DOCKER $(human "$docker_kib")"
[ -n "$sbx_kib" ] && top="${top:+$top  }sbx $(human "$sbx_kib")"
if [ -n "$top" ]; then
  top_color="$FG"
else
  top="—"
  top_color="$COMMENT"
fi

sketchybar --set "$NAME" label="$label"
sketchybar --set "$NAME.top" label="$top" label.color="$top_color"
sketchybar --set "$NAME.cap" icon="$icon" background.color="$cap"
sketchybar --set "$NAME.pill" background.color="$body"

align_stacked "$NAME"
