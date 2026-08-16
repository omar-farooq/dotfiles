-- Replaces `source = ~/.cache/wal/colors-hyprland.conf`.
--
-- pywal writes that file in hyprlang syntax (`$color11 = rgb(5A6592)`), which the
-- Lua config can't `source`. It's still regenerated on every wallpaper change, so
-- rather than freezing the palette we parse it here and hand back a table.
--
-- Usage:
--   local colors = require("conf.colors")
--   colors.color11              --> "rgb(5A6592)"
--   colors.dim(colors.color11, 0.2) --> "rgba(5A659233)"

---@module 'hl'

local colors = {
    background = "rgb(000000)",
    foreground = "rgb(ffffff)",
}

-- Fallbacks, so a missing/not-yet-generated pywal file can't leave a nil colour
-- in a `col.active_border` and fail the whole config parse.
for i = 0, 15 do
    colors["color" .. i] = "rgb(ffffff)"
end

local path = (os.getenv("HOME") or "~") .. "/.cache/wal/colors-hyprland.conf"
local file = io.open(path, "r")

if file then
    for line in file:lines() do
        local key, value = line:match("^%s*%$([%w_]+)%s*=%s*(.-)%s*$")
        if key and value ~= "" then
            colors[key] = value
        end
    end
    file:close()
end

-- The same colour at a lower strength, as `rgba(RRGGBBAA)`.
--
-- For expressing a pair like active/inactive as one hue at two intensities
-- rather than as two different hues -- the eye reads brightness faster than it
-- reads colour, and one hue survives a wallpaper change that swaps the whole
-- palette around. Returns the input untouched if it is not a plain `rgb(...)`,
-- so a hand-written literal or a fallback cannot break the config parse.
function colors.dim(value, alpha)
    local hex = tostring(value):match("^rgba?%((%x+)%)$")

    if not hex or #hex < 6 then
        return value
    end

    return string.format("rgba(%s%02x)", hex:sub(1, 6), math.floor(alpha * 255 + 0.5))
end

return colors
