-- Converted from hyprland.conf by hyprconf2lua v1.4.0, then reviewed by hand.
-- https://github.com/Prateek-squadron/hyprconf2lua

---@module 'hl'

--  _   _                  _                 _
-- | | | |_   _ _ __  _ __| | __ _ _ __   __| |
-- | |_| | | | | '_ \| '__| |/ _` | '_ \ / _` |
-- |  _  | |_| | |_) | |  | | (_| | | | | (_| |
-- |_| |_|\__, | .__/|_|  |_|\__,_|_| |_|\__,_|
--        |___/|_|
--
-- One file per concern, each required once from here. Module names are relative
-- to ~/.config/hypr (package.path is `<config dir>/?.lua`), and each applies its
-- settings as a side effect rather than returning a table -- hyprlang's
-- `source =` in Lua form.
--
-- This used to be two hops rather than one: every line below named a
-- single-line file (conf/animation.lua) whose whole body was `require` of the
-- real one (conf/animations/default.lua), sitting in a directory of six or ten
-- alternatives. That was ML4W's "configuration variations" mechanism -- its
-- settings GUI picked a variant by rewriting the middle file. That app is
-- deleted, so nothing could select any of them and the alternatives were
-- unreachable by anything but a hand edit, which is what editing the one live
-- file already is. Thirty-two dead variants and eight middle files went on
-- 2026-08-16; the survivors moved up to where the middle files used to be.
--
-- conf/environments/ is the one directory left, and deliberately: default,
-- nvidia and kvm are real alternatives for real hardware, so conf/environment.lua
-- is a selector with something to select. Everything else here selected from a
-- set of one.

-- -----------------------------------------------------
-- Monitor
-- -----------------------------------------------------
require("conf.monitors")

-- -----------------------------------------------------
-- Autostart
-- -----------------------------------------------------
require("conf.autostart")

-- -----------------------------------------------------
-- Cursor
-- -----------------------------------------------------
require("conf.cursor")

-- -----------------------------------------------------
-- Environment
-- -----------------------------------------------------
require("conf.environment")

-- -----------------------------------------------------
-- Keyboard
-- -----------------------------------------------------
require("conf.keyboard")

-- -----------------------------------------------------
-- Load pywal color file
-- -----------------------------------------------------
-- Was `source = ~/.cache/wal/colors-hyprland.conf`, which defined $color0..$color15
-- as hyprlang variables. Lua has no equivalent, so conf/colors.lua parses that
-- same pywal file into a table and the modules that need a colour require() it
-- directly -- see conf/windows.lua. Nothing to pull in here.

-- -----------------------------------------------------
-- Load configuration files
-- -----------------------------------------------------
require("conf.windows")
require("conf.workspaces")
require("conf.decorations")
require("conf.layouts")
require("conf.misc")
require("conf.keybindings")
require("conf.windowrules")

-- -----------------------------------------------------
-- Animation
-- -----------------------------------------------------
require("conf.animations")

-- -----------------------------------------------------
-- Custom
-- -----------------------------------------------------
require("conf.custom")

-- conf/ml4w.lua was dissolved rather than renamed: its environment variables
-- are in conf/environments/base.lua and its window rules in
-- conf/windowrules.lua, both of which are already required above.

-- -----------------------------------------------------
-- Environment for xdg-desktop-portal-hyprland
-- -----------------------------------------------------
hl.on("hyprland.start", function()
    hl.exec_cmd(
        "dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP && systemctl --user reset-failed xdg-desktop-portal xdg-desktop-portal-hyprland && systemctl --user start xdg-desktop-portal-hyprland xdg-desktop-portal")
end)
