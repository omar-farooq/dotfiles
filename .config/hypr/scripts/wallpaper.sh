#!/bin/bash
#                _ _                              
# __      ____ _| | |_ __   __ _ _ __   ___ _ __  
# \ \ /\ / / _` | | | '_ \ / _` | '_ \ / _ \ '__| 
#  \ V  V / (_| | | | |_) | (_| | |_) |  __/ |    
#   \_/\_/ \__,_|_|_| .__/ \__,_| .__/ \___|_|    
#                   |_|         |_|               
#
# -----------------------------------------------------
# Talking to hyprpaper
#
# The IPC surface of hyprpaper 0.8.4 is exactly two requests: `wallpaper` and
# `listactive`. `preload`, `unload`, `listloaded` and `reload` all answer
# "invalid hyprpaper request" -- measured, not assumed -- so there is no preload
# step to do here. `wallpaper` loads the image itself, and memory does not grow
# as a result: RSS plateaus around 166MB and stays flat across two dozen
# distinct images.
#
# One call per output, and NOT the empty-monitor form. `monitor =` inside
# hyprpaper.conf really does mean "every output", but over IPC
# `wallpaper ",<path>"` sets exactly ONE -- measured on 0.8.4 it moved DP-3 and
# left DP-1 and the TV untouched, which would read as a partial failure rather
# than as the wrong API being used.
# -----------------------------------------------------

_monitors() {
    hyprctl monitors | awk '/^Monitor /{print $2}'
}

_apply_wallpaper() { # $1 = image path
    local monitor
    for monitor in $(_monitors); do
        hyprctl hyprpaper wallpaper "$monitor,$1" >/dev/null
    done
    echo ":: Applied to: $(_monitors | tr '\n' ' ')"
}

# -----------------------------------------------------
# --reapply: give an output that has no wallpaper the one everything else is
# showing. For a monitor that has just been plugged in or woken up.
#
# hyprpaper only lists outputs it has actually set, so anything missing from
# `listactive` is a bare screen. Deliberately does not touch pywal or the
# derivatives: the image has not changed, only the set of screens has, so
# there is nothing to regenerate and no reason to spend ten seconds of
# ImageMagick on it.
#
# This is the other half of the TV bug. Setting every connected output below
# fixes the case where hyprpaper was restarted while a screen was waking; this
# fixes the case where the screen arrives afterwards. Wired to monitor.added in
# conf/custom.lua.
# -----------------------------------------------------

if [ "$1" == "--reapply" ] ;then
    active=$(hyprctl hyprpaper listactive 2>/dev/null)

    if [ -z "$active" ] ;then
        echo ":: Nothing set yet, nothing to copy"
        exit 0
    fi

    # "DP-1: /path/to.jpg" -> the path. Any line will do; they are all the same
    # image unless something set them apart by hand.
    current=$(printf '%s\n' "$active" | head -1 | cut -d' ' -f2-)

    for monitor in $(_monitors); do
        if printf '%s\n' "$active" | grep -q "^$monitor:" ;then
            continue
        fi
        echo ":: $monitor has no wallpaper, giving it $current"
        hyprctl hyprpaper wallpaper "$monitor,$current" >/dev/null
    done

    exit 0
fi

# -----------------------------------------------------
# Check to use wallpaper cache
#
# On the files in ~/.config/hypr/settings, since this script reads four of them:
# they hold ONE value each and are not scripts. Three were called blur.sh,
# wallpaper-effect.sh and wallpaper-automation.sh until 2026-08-16 -- an ml4w
# convention, and a plain lie about the contents ("50x30", "off", "60"). The
# worst of it was that settings/wallpaper-automation.sh and
# scripts/wallpaper-automation.sh were different things one directory apart, one
# a number and one the loop that reads it. Extensions dropped, so the directory
# now reads as what it is: a value per file, named for the value.
#
# wallpaper-cache is the odd one -- its EXISTENCE is the setting, not its
# contents, which is why it is empty and only ever tested with -f.
# -----------------------------------------------------

use_cache=0
if [ -f ~/.config/hypr/settings/wallpaper-cache ] ;then
    use_cache=1
fi

if [ "$use_cache" == "1" ] ;then
    echo ":: Using Wallpaper Cache"
else
    echo ":: Wallpaper Cache disabled"
fi

# ----------------------------------------------------- 
# Set defaults
# ----------------------------------------------------- 

force_generate=0
# Regenerable output, so it lives under ~/.cache rather than in the config tree
# -- same place and same reasoning as ~/.cache/quickshell/wallpaper-thumbs.
generated_versions="$HOME/.cache/hypr/wallpaper-generated"
# Not under the cache: this is the one genuinely stateful thing the wallpaper
# pipeline keeps -- which image is currently set -- and everything in
# ~/.cache/hypr is regenerable output that gets wiped freely. The shell passes
# the chosen path in as $1 (services/Wallpaper.qml, which took this over from
# waypaper), so this file only gets consulted on the argument-less runs: `init`,
# and a wallpaper-effect change.
cache_file="$HOME/.config/hypr/settings/current-wallpaper"
# Both of these are read by hyprlock.conf -- the blurred one as its background,
# the square one as the profile picture. hyprlock is not in use (the lock screen
# is Quickshell's now) but it is deliberately kept installed as the way back in
# if that ever wedges, so these two are still worth regenerating. There was a
# third, current_wallpaper.rasi, which only rofi ever imported; it went when rofi
# did.
blurred_wallpaper="$HOME/.cache/hypr/blurred_wallpaper.png"
square_wallpaper="$HOME/.cache/hypr/square_wallpaper.png"
blur_file="$HOME/.config/hypr/settings/blur"
default_wallpaper="$HOME/wallpaper/default.jpg"
wallpaper_effect="$HOME/.config/hypr/settings/wallpaper-effect"
blur="50x30"
blur=$(cat $blur_file)

# Create folder with generated versions of wallpaper if not exists
if [ ! -d $generated_versions ] ;then
    mkdir $generated_versions
fi

# ----------------------------------------------------- 
# Get selected wallpaper
# ----------------------------------------------------- 

if [ -z $1 ] ;then
    if [ -f $cache_file ] ;then
        wallpaper=$(cat $cache_file)
    else
        wallpaper=$default_wallpaper
    fi
else
    wallpaper=$1
fi
used_wallpaper=$wallpaper
echo ":: Setting wallpaper with original image $wallpaper"
tmp_wallpaper=$wallpaper

# ----------------------------------------------------- 
# Copy path of current wallpaper to cache file
# ----------------------------------------------------- 

if [ ! -f $cache_file ] ;then
    touch $cache_file
fi
echo "$wallpaper" > $cache_file
echo ":: Path of current wallpaper copied to $cache_file"

# ----------------------------------------------------- 
# Get wallpaper filename
# ----------------------------------------------------- 
wallpaper_filename=$(basename $wallpaper)
echo ":: Wallpaper Filename: $wallpaper_filename"

# ----------------------------------------------------- 
# Wallpaper Effects
# -----------------------------------------------------

if [ -f $wallpaper_effect ] ;then
    effect=$(cat $wallpaper_effect)
    if [ ! "$effect" == "off" ] ;then
        used_wallpaper=$generated_versions/$effect-$wallpaper_filename
        if [ -f $generated_versions/$effect-$wallpaper_filename ] && [ "$force_generate" == "0" ] && [ "$use_cache" == "1" ] ;then
            echo ":: Use cached wallpaper $effect-$wallpaper_filename"
        else
            echo ":: Generate new cached wallpaper $effect-$wallpaper_filename with effect $effect"
            notify-send "Using wallpaper effect $effect..." "with image $wallpaper_filename" -h int:value:10 -h string:x-dunst-stack-tag:wallpaper
            source $HOME/.config/hypr/effects/wallpaper/$effect
        fi
        echo ":: Loading wallpaper $generated_versions/$effect-$wallpaper_filename with effect $effect"
    else
        echo ":: Wallpaper effect is set to off"
    fi
fi

# ----------------------------------------------------- 
# Execute pywal
# ----------------------------------------------------- 

echo ":: Execute pywal with $used_wallpaper"
wal -q -i $used_wallpaper
source "$HOME/.cache/wal/colors.sh"

# -----------------------------------------------------
# Set the wallpaper
#
# This used to be `killall -e hyprpaper & sleep 1; <rewrite conf>; hyprpaper &`.
# Three things were wrong with it, and the third was doing real damage:
#
#   1. A blank second on every screen on every change, with a 4K image being
#      decoded three times on the way back.
#   2. The kill was backgrounded and then raced with a fixed sleep, so the
#      timing was a guess rather than a wait.
#   3. Any output that was not ready during that second never got a wallpaper,
#      and nothing re-applied it afterwards. That is how HDMI-A-1 came to be
#      showing nothing at all -- it was absent from `listactive` entirely while
#      DP-1 and DP-3 were fine.
#
# hyprpaper stays up now and is told over IPC, which is instant and cannot miss
# an output, because the list of outputs is read at the moment of the call.
# -----------------------------------------------------

echo ":: Setting wallpaper with $used_wallpaper"

if pgrep -x hyprpaper >/dev/null ;then
    _apply_wallpaper "$used_wallpaper"
else
    # Nothing to talk to -- start it, and let the config file below do the work.
    echo ":: hyprpaper is not running, starting it"
    hyprpaper >/dev/null 2>&1 &
fi

# -----------------------------------------------------
# Write hyprpaper.conf, for the NEXT login only
#
# Since the daemon is no longer restarted, this file is read exactly once per
# session, at startup. It is written here so a fresh login comes up on the
# wallpaper that was last chosen.
#
# Written from a heredoc rather than substituted into settings/hyprpaper.tpl.
# That template replaced every occurrence of the token WALLPAPER, comments
# included, so its own prose could not mention the token -- and it had a second,
# worse failure: the checked-in hyprpaper.conf was hand-fixed to hyprpaper 0.8's
# block syntax while the template was not, so every wallpaper change quietly put
# the broken one-liner back and the desktop came up black. Removing the restart
# makes that trap sharper, not softer: a bad conf would now go unnoticed until
# the next login. So there is no longer a template -- this is the only copy of
# the format.
# -----------------------------------------------------

cat > "$HOME/.config/hypr/hyprpaper.conf" <<EOF
# Generated by ~/.config/hypr/scripts/wallpaper.sh -- edits here are lost on the
# next wallpaper change. Read once, at hyprpaper startup; while the session is
# running the wallpaper is set over IPC instead.

preload = $used_wallpaper

wallpaper {
    monitor =
    path = $used_wallpaper
}

splash = false
EOF

# -----------------------------------------------------
# The bar needs no poke here any more.
#
# waybar had to be relaunched at this point because it only read the pywal CSS
# once, at startup. Quickshell's theme watches ~/.cache/wal/colors-hyprland.conf
# and recolours in place, so by the time pywal has written that file the bar has
# already followed.
# -----------------------------------------------------

# -----------------------------------------------------
# The blurred and square derivatives, in the background
#
# Ten seconds of ImageMagick on a 4K source, and the only thing that reads
# either file is hyprlock -- the rescue path, not the lock screen in use. Run in
# the foreground they held up the whole script behind a change that was already
# on screen, which is what made a wallpaper change feel slow when it no longer
# was. Nothing below depends on them, so they are detached and the script
# returns.
#
# The old code also had a latent bug worth not reinstating: the final `cp` sat
# OUTSIDE the blur test, so a blur of 0x0 -- which the test exists to allow --
# copied from a file that was never written and failed. Both copies are inside
# the branch now.
# -----------------------------------------------------

generate_derivatives() {
    echo ":: Generate new cached wallpaper blur-$blur-$wallpaper_filename with blur $blur"
    magick "$used_wallpaper" -resize 75% "$blurred_wallpaper"

    if [ ! "$blur" == "0x0" ] ;then
        magick "$blurred_wallpaper" -blur "$blur" "$blurred_wallpaper"
        cp "$blurred_wallpaper" "$generated_versions/blur-$blur-$wallpaper_filename.png"
        echo ":: Blurred"
    fi

    echo ":: Generate new cached wallpaper square-$wallpaper_filename"
    magick "$tmp_wallpaper" -gravity Center -extent 1:1 "$square_wallpaper"
    cp "$square_wallpaper" "$generated_versions/square-$wallpaper_filename.png"
}

generate_derivatives &
