#!/usr/bin/env bash

# macOS's own charge limit (System Settings > Battery) holds the battery below
# full, so "plugged in" and "charging" are different states. pmset tells them
# apart ("charging" vs "AC attached; not charging"), and `pmset -g battlimit`
# lists the limit — but only while on AC power.

source "$(dirname "$0")/../colors.sh"
source "$(dirname "$0")/../stacked.sh"

power="$(pmset -g batt)"

pct="$(printf '%s' "$power" | grep -o '[0-9]\{1,3\}%' | head -1 | tr -d '%')"

body="$PILL"

if [ -z "$pct" ]; then
  # An empty item would read as "no problem" (see desk.sh) — pmset not
  # answering is itself worth surfacing rather than hiding.
  icon="$ICON_WARN"
  cap="$RED"
  body="$PILL_WARN"
  label="batt?"
  top="—"
else
  # Absent for a few minutes after waking or plugging in.
  estimate="$(printf '%s' "$power" | grep -o '[0-9]\{1,2\}:[0-9]\{2\}' | head -1)"

  case "$power" in
    *"AC Power"*) on_ac=1 ;;
    *) on_ac=0 ;;
  esac
  # "not charging" contains "charging", so it has to be ruled out first.
  case "$power" in
    *"not charging"*) charging=0 ;;
    *"; charging;"* | *"finishing charge"*) charging=1 ;;
    *) charging=0 ;;
  esac

  # pmset reports the same "H:MM" shape for both directions, so the word matters:
  # on battery it is time left, while charging it is time until full.
  if [ "$on_ac" = 0 ]; then
    icon="$ICON_BATT"
    top="${estimate:+$estimate left}"
    top="${top:-—}"
    if [ "$pct" -le 20 ]; then cap="$RED"; else cap="$YELLOW"; fi
  elif [ "$charging" = 1 ]; then
    icon="$ICON_BATT_CHARGE"
    cap="$GREEN"
    top="${estimate:+$estimate to full}"
    top="${top:-charging}"
  else
    icon="$ICON_BATT_HOLD"
    cap="$CYAN"
    ceiling="$(pmset -g battlimit 2>/dev/null | sed -n 's/.*chargeSocLimitSoc = \([0-9]*\);.*/\1/p' | head -1)"
    top="hold${ceiling:+ ${ceiling}%}"
  fi

  label="${pct}%"
fi

sketchybar --set "$NAME" label="$label"
# Tinted to match the cap: a muted grey at 9pt disappears into the bar.
sketchybar --set "$NAME.top" label="$top" label.color="$cap"
sketchybar --set "$NAME.cap" icon="$icon" background.color="$cap"
sketchybar --set "$NAME.pill" background.color="$body"

align_stacked "$NAME"
