#!/bin/bash

# SUPER+SHIFT+A. Flips animations off and on again, remembering which way round
# it is in ~/.cache so the next press does the other thing.

cache_file="$HOME/.cache/toggle_animation"

# `hyprctl keyword` refuses to run against a Lua config ("keyword can't work
# with non-legacy parsers. Use eval."), so set the option through hl.config.
set_animations() { # $1 = true|false
    hyprctl eval "hl.config({ animations = { enabled = $1 } })" > /dev/null
}

# Gone with the ml4w purge, 2026-08-16: this used to read conf/animation.lua and
# refuse to do anything if the file contained the string "disabled", because
# ML4W's settings GUI could point that file at an animations/disabled.lua
# variant and the toggle had no business overriding a deliberate choice. There
# are no variants and no GUI any more -- conf/animations.lua is the only
# animation config there is -- so the check could never fire again, and the file
# it read no longer exists.

if [ -f "$cache_file" ] ;then
    set_animations true
    rm "$cache_file"
else
    set_animations false
    touch "$cache_file"
fi
