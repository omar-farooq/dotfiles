pragma Singleton

// Every colour, size and font the bar uses. One file, so re-shaping the bar is
// one edit rather than a sweep through two dozen CSS blocks.

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    // -----------------------------------------------------------------
    // Palette
    //
    // pywal rewrites ~/.cache/wal/colors-hyprland.conf on every wallpaper
    // change. conf/colors.lua already parses that same file for Hyprland's
    // window borders -- reading it here too, rather than keeping a second copy
    // of the palette, is what stops the bar and the borders drifting apart.
    //
    // FileView watches the file, so changing wallpaper recolours the bar in
    // place. Under waybar this needed a full restart of the bar, because GTK
    // only read the imported CSS at startup.
    // -----------------------------------------------------------------

    // Seeded with the current palette rather than left empty. pywal may not have
    // run yet on a fresh machine, and an undefined colour doesn't fail locally
    // -- it breaks every binding downstream of it.
    property var wal: ({
        background: "#110f1e",
        foreground: "#78ddea",
        color5: "#5BA5B8",
        color11: "#5A6592"
    })

    FileView {
        id: paletteFile

        path: `${Quickshell.env("HOME")}/.cache/wal/colors-hyprland.conf`
        preload: true
        watchChanges: true

        onFileChanged: reload()
        // Merged over the defaults instead of replacing them, so a truncated or
        // half-written file (pywal is not atomic) can't blank the whole bar.
        onLoaded: root.wal = Object.assign({}, root.wal, root.parsePalette(paletteFile.text()))
    }

    // `$color11 = rgb(5A6592)` -> { color11: "#5A6592" }
    function parsePalette(text) {
        const out = {};
        for (const line of text.split("\n")) {
            const m = /^\s*\$(\w+)\s*=\s*rgb\(([0-9a-fA-F]{6})\)\s*$/.exec(line);
            if (m)
                out[m[1]] = "#" + m[2];
        }
        return out;
    }

    // -----------------------------------------------------------------
    // Semantic roles
    //
    // The role -> pywal slot mapping is carried over verbatim from the old
    // themes/ml4w/colored/style.css, so the bar keeps the same relationship to
    // a given wallpaper that it had under waybar.
    // -----------------------------------------------------------------

    readonly property color surface: wal.color5         // ordinary pills
    readonly property color surfaceStrong: wal.color11  // pills that should read as anchors
    readonly property color background: wal.background  // panels large enough to need a ground
    readonly property color text: "#FFFFFF"
    readonly property color danger: "#DC2F2F"
    readonly property color warning: "#FF9A3C"

    // Panels -- the launcher, the clipboard picker, the clock's calendar. Not
    // quite opaque, so the wallpaper still shows through the way the pills let
    // it, but far more solid than a pill: these carry text you have to read.
    // The border is white rather than palette-derived on purpose -- it is a
    // highlight along the panel edge, not a colour of its own.
    readonly property color panel: Qt.rgba(background.r, background.g, background.b, 0.96)
    readonly property color panelBorder: Qt.rgba(1, 1, 1, 0.12)
    readonly property int panelRadius: 14

    // The pills' own edge, and deliberately the opposite polarity to
    // panelBorder above.
    //
    // A pill is translucent and takes its colour from pywal, i.e. from the
    // wallpaper -- so it is always in the same colour family as whatever is
    // behind it. That buys harmony and guarantees nothing about contrast.
    // Measured 2026-08-16 across one bar on one wallpaper: at the dark end the
    // pill fill sat 21.6 luminance points above the wallpaper behind it and read
    // clearly; at the bright end it sat 0.8 points above and the pills all but
    // dissolved. Nothing was misconfigured -- the palette had simply landed near
    // the backdrop, which it is free to do on any wallpaper, and thinning the
    // pills to 0.55 made that more likely rather than causing it.
    //
    // A border fixes it by not depending on fill-versus-backdrop at all: an edge
    // defines the shape whatever is behind it. DARK rather than white, because
    // the failing case is a BRIGHT backdrop and a white hairline would vanish
    // into it exactly as the pill does. On a dark backdrop this is nearly
    // invisible, which is right -- that case already has 20+ points of
    // separation and needs no help. panelBorder is white for the mirror-image
    // reason: a panel is 0.96 opaque over its own dark ground, so its edge wants
    // a highlight rather than a shadow.
    readonly property color pillBorder: Qt.rgba(0, 0, 0, 0.25)

    // -----------------------------------------------------------------
    // Metrics
    // -----------------------------------------------------------------

    // Four pixels taller than the pills it holds, so there is a hair of slack
    // above and below them and no more. It was 34, which put twice that much
    // dead space under the pills and made the bar look like it was floating too
    // far above the windows -- most of which was the exclusive-zone bug fixed in
    // Bar.qml, but this was the rest of it.
    readonly property int barHeight: 30
    // Ten rather than eight to compensate for barHeight dropping 34 -> 30. The
    // pills are centred in the bar surface, and the surface is transparent, so
    // shortening it alone moved the only visible thing -- the pill row -- up two
    // pixels. Two back here lands the pills at exactly the y they sat at when
    // the bar was 34 tall, while the shorter surface still gives back the dead
    // space underneath them.
    readonly property int barMarginTop: 10
    readonly property int barMarginSide: 12

    readonly property int pillHeight: 26
    readonly property int pillPadding: 11
    readonly property real pillOpacity: 0.55

    // Gap between pills. Also the gap between workspace buttons, halved.
    readonly property int gap: 8

    readonly property int animation: 150

    // -----------------------------------------------------------------
    // Fonts
    //
    // One family each, not a list: QML's `font` value type exposes `family`
    // but not `families`, so the waybar CSS trick of naming four fonts and
    // letting the toolkit pick per glyph isn't available here. Qt still falls
    // back through fontconfig for codepoints the named family lacks, which is
    // what lets a Brands glyph appear in a Text asking for Free Solid -- but
    // words and glyphs are kept in separate Text items (BarText vs BarIcon) so
    // the common case never depends on that fallback.
    // -----------------------------------------------------------------

    readonly property string textFont: "Fira Sans"
    readonly property string iconFont: "Font Awesome 7 Free Solid"

    // For content that was typed rather than written -- clipboard entries,
    // mostly, where a proportional font makes a command line hard to scan.
    readonly property string monoFont: "FiraCode Nerd Font"

    readonly property int fontSize: 13
    readonly property int iconSize: 14
}
