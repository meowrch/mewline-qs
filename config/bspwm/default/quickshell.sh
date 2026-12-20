#!/bin/sh
# mewline-qs autostart module for bspwm.
# Source from ~/.config/bspwm/bspwmrc.
#
# Shell windows are _NET_WM_WINDOW_TYPE_DOCK: bspwm does not manage them
# (no rules needed — they never enter the tiled tree). They carry no
# WM_CLASS either, so for X11 keyboard handover (xdotool SetInputFocus —
# nobody answers ICCCM activation requests for unmanaged dock windows) the
# fullscreen surfaces are tagged with unique names below, keyed by creation
# order (X ids grow with creation; each monitor gets its own BarScreen whose
# fullscreen surfaces are created in order: BarOverlayWindow, ConvexDesktop,
# GamingOverlay). Names carry the monitor suffix so multi-monitor setups
# focus the right monitor's drawer/gaming surface.

# Default: the AUR package path (read-only, updated by pacman). Override
# with MEWLINE_QS_DIR for a dev checkout or a ~/.config/quickshell copy.
QS_DIR="${MEWLINE_QS_DIR:-/usr/share/mewline-qs/quickshell}"

# Shell surfaces carry an empty WM_NAME (Qt writes only _NET_WM_NAME),
# and xdotool search --name reads WM_NAME — so enumeration goes through
# xprop and tagging sets both atoms (searchable + keeps the visible name).
tag_shell_windows() {
  tagged=0
  for mon in $(bspc query -M --names 2>/dev/null); do
    rect=$(bspc query -T -m "$mon" 2>/dev/null | grep -o '"rectangle":{[^}]*}' | head -n 1)
    [ -n "$rect" ] || continue
    mx=$(printf '%s' "$rect" | sed -n 's/.*"x":\(-\{0,1\}[0-9]*\).*/\1/p')
    my=$(printf '%s' "$rect" | sed -n 's/.*"y":\(-\{0,1\}[0-9]*\).*/\1/p')
    mw=$(printf '%s' "$rect" | sed -n 's/.*"width":\([0-9]*\).*/\1/p')
    mh=$(printf '%s' "$rect" | sed -n 's/.*"height":\([0-9]*\).*/\1/p')
    [ -n "$mx" ] && [ -n "$my" ] && [ -n "$mw" ] && [ -n "$mh" ] || continue

    ids=""
    for id in $(xdotool search --name '' 2>/dev/null); do
      nm=$(xprop -id "$id" _NET_WM_NAME 2>/dev/null)
      case "$nm" in
        *'"quickshell"'* | *'"mewline-'*) ;;
        *) continue ;;
      esac
      geom=$(xdotool getwindowgeometry --shell "$id" 2>/dev/null)
      wx=$(printf '%s\n' "$geom" | awk -F= '/^X=/ {print $2}')
      wy=$(printf '%s\n' "$geom" | awk -F= '/^Y=/ {print $2}')
      ww=$(printf '%s\n' "$geom" | awk -F= '/^WIDTH=/ {print $2}')
      wh=$(printf '%s\n' "$geom" | awk -F= '/^HEIGHT=/ {print $2}')
      if [ "$wx" = "$mx" ] && [ "$wy" = "$my" ] && [ "$ww" = "$mw" ] && [ "$wh" = "$mh" ]; then
        ids="$ids $id"
      fi
    done
    set -- $(printf '%s\n' $ids | sort -n)
    [ $# -ge 3 ] || continue
    xdotool set_window --name "mewline-bar-overlay-$mon" "$1"
    xdotool set_window --name "mewline-drawers-$mon" "$2"
    xdotool set_window --name "mewline-gaming-$mon" "$3"
    tagged=1
  done
  [ "$tagged" -eq 1 ]
}

# Launch the shell once (an already running instance wins).
if ! pgrep -x quickshell >/dev/null 2>&1; then
  quickshell -p "$QS_DIR" >/dev/null 2>&1 &
fi

# All shell windows that carry a shell name (tagged fullscreen surfaces +
# every dynamic surface still using the default name).
shell_window_ids() {
  for id in $(xdotool search --name '' 2>/dev/null); do
    nm=$(xprop -id "$id" _NET_WM_NAME 2>/dev/null)
    case "$nm" in
      *'"quickshell"'* | *'"mewline-'*) ;;
      *) continue ;;
    esac
    echo "$id"
  done
}

# Unmanaged dock windows have no WM to keep them above: every raise of a
# managed window (e.g. a floating app getting focus) sinks the shell. The
# desktop re-raises all shell windows after every bspwm event — the same
# approach aevum uses.
( bspc subscribe desktop_focus node_focus node_add node_remove node_transfer node_state 2>/dev/null | while read -r _; do
    for id in $(shell_window_ids); do
      xdotool windowraise "$id" 2>/dev/null
    done
  done ) &

# Self-healing tags: a shell restart or QML live-reload recreates the
# windows untagged, which breaks both keyboard handover and the picom
# rounding rules. Re-run the (idempotent) tagging periodically.
( while :; do
    tag_shell_windows || true
    sleep 3
  done ) &
