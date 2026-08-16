#!/usr/bin/env bash
#  __        __         _
#  \ \      / /__  _ __| | _____ _ __   __ _  ___ ___
#   \ \ /\ / / _ \| '__| |/ / __| '_ \ / _` |/ __/ _ \
#    \ V  V / (_) | |  |   <\__ \ |_) | (_| | (_|  __/
#     \_/\_/ \___/|_|  |_|\_\___/ .__/ \__,_|\___\___|
#                               |_|
#
# Move between the workspaces of one monitor, for the bar's scroll wheel.
#
#   ws-scroll.sh next [monitor]   forward; past the last workspace it makes a new one
#   ws-scroll.sh prev [monitor]   backward; stops at the first, it does not wrap round
#   ws-scroll.sh new  [monitor]   always mints a new workspace, wherever you are
#
# Only "next" creates on the way past, so a workspace is never made going back.
#
# "new" exists for Mission Control's + tile, which offers to add a workspace to
# a row without walking to the end of it first. It shares the id-minting rule
# below rather than repeating it in QML -- that rule has to know which ids are
# pinned to other monitors, and a second copy would drift.
#
# The optional monitor names the screen to walk. The bar passes its own, because
# a bar knows which screen it is drawn on -- and the *focused* monitor is a
# different thing. This used to rely on focus following the cursor onto the
# hovered bar, but conf/keyboard.lua sets input:mouse_refocus = false, so
# hovering a bar does not necessarily move focus, and a scroll on one screen's
# bar could quietly walk another screen's row instead. With no monitor given --
# the keybind case, which has no screen of its own -- it falls back to the
# focused monitor as before.
#
# DEPENDENCY: jq

set -euo pipefail

direction="${1:-next}"
requested_monitor="${2:-}"

contains() { # $1 = needle, rest = haystack
    local needle=$1
    shift
    [[ " $* " == *" $needle "* ]]
}

# `monitors` carries the focused monitor, every monitor's name and each one's
# active workspace, so this is one round trip rather than three.
monitors_json=$(hyprctl -j monitors)

focused_monitor=$(jq -r '.[] | select(.focused) | .name' <<< "$monitors_json")
monitor="${requested_monitor:-$focused_monitor}"

current=$(jq -r --arg m "$monitor" '.[] | select(.name == $m) | .activeWorkspace.id' <<< "$monitors_json")

if [[ -z $current ]]; then
    echo "${0##*/}: no monitor named '$monitor'" >&2
    exit 1
fi

workspaces_json=$(hyprctl -j workspaces)

# This monitor's own workspaces, in order. Special workspaces have negative ids
# and are not part of the row.
mapfile -t ids < <(
    jq -r --arg m "$monitor" '[.[] | select(.monitor == $m and .id > 0) | .id] | sort | .[]' \
        <<< "$workspaces_json"
)

target=""

# The lowest id that is neither in use nor pinned to a monitor by
# conf/workspaces/default.lua, counting up from $1.
#
# Ids that the config pins are off limits: taking one would claim a slot
# belonging to another screen and drag that workspace over here. Reading the
# rules back from Hyprland rather than hardcoding the range means adding a
# monitor -- or resizing a block -- needs no change in this script. Note the
# pinned ids stay reserved even while their monitor is unplugged, which is what
# keeps the numbering stable across a TV being switched off.
mint_id() {
    local from=$1
    local -a used reserved

    mapfile -t used < <(jq -r '.[].id' <<< "$workspaces_json")
    mapfile -t reserved < <(
        hyprctl -j workspacerules | jq -r '.[].workspaceString | select(test("^[0-9]+$"))'
    )

    local candidate=$from
    while contains "$candidate" ${used[*]:-} ${reserved[*]:-}; do
        ((candidate++))
    done
    echo "$candidate"
}

case "$direction" in
next)
    for id in "${ids[@]}"; do
        if ((id > current)); then
            target=$id
            break
        fi
    done

    # End of the row, so mint a new workspace. Focusing an id that does not
    # exist yet creates it on the focused monitor.
    #
    # Counting up from the current id rather than from 1 keeps "next" going
    # forwards on a monitor with no block of its own: the id it just left is
    # free again the moment it empties, so starting from 1 would hand back the
    # same pair of ids over and over.
    [[ -z $target ]] && target=$(mint_id $((current + 1)))
    ;;
new)
    # Same rule, but unconditional -- there is no walking to do.
    target=$(mint_id $((current + 1)))
    ;;
prev)
    for id in "${ids[@]}"; do
        if ((id < current)); then
            target=$id
        fi
    done

    # Already at the front of the row. Going nowhere is the point: wrapping
    # round to the far end made scrolling down off slot 1 land on slot 3.
    [[ -z $target ]] && exit 0
    ;;
*)
    echo "usage: ${0##*/} next|prev|new [monitor]" >&2
    exit 1
    ;;
esac

# Since Hyprland 0.56 the config is Lua and `hyprctl dispatch` parses its
# argument as Lua rather than the old `dispatch <name> <args>` syntax.
#
# Focus the named screen first when it is not already focused. Focusing a
# workspace that exists elsewhere would drag focus to its monitor anyway, but
# the "next past the end" case above focuses an id that does not exist yet, and
# Hyprland creates such a workspace on the *focused* monitor -- so without this,
# scrolling off the end of one screen's row would mint the new workspace on
# whichever screen happened to hold focus.
if [[ $monitor != "$focused_monitor" ]]; then
    hyprctl dispatch "hl.dsp.focus({ monitor = '$monitor' })" > /dev/null
fi

hyprctl dispatch "hl.dsp.focus({ workspace = $target })" > /dev/null
