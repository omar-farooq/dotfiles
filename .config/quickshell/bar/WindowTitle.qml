// The title of the window in use on this bar's monitor -- the one focused
// there, or the last one that was, once focus has moved to another screen.

import QtQuick
import Quickshell
import Quickshell.Hyprland
import "root:/theme"
import "root:/components"

Pill {
    id: root

    required property var screen

    // waybar's `separate-outputs`. Each bar names the window focused on its own
    // screen -- not whichever window holds focus globally, which would have all
    // three bars saying the same thing.
    //
    // Everything below works off the workspace's own `toplevels` list, NOT
    // `activeWorkspace.activeToplevel`. That is what this used to read and it is
    // why the pill drew nothing at all until 2026-08-16: measured across all
    // three bars, activeToplevel was empty every time while the workspace's
    // `toplevels` list was correctly populated. Same family as the
    // lastIpcObject trap in Workspaces.qml -- the convenience accessor is not
    // filled in, the underlying list is.
    //
    // The windows this monitor could be naming: whatever is on the workspace it
    // is currently showing, minus the cava visualiser. That one is wallpapered
    // onto DP-1 by hyprwinwrap and is scenery rather than a window you are
    // using -- Workspaces.qml leaves it out of the icon row for the same
    // reason, and naming it here would give DP-1 a permanent title of "cava".
    readonly property var candidates: {
        const mon = Hyprland.monitorFor(root.screen);
        const ws = mon ? mon.activeWorkspace : null;
        const list = (ws && ws.toplevels) ? ws.toplevels.values : [];

        return list.filter(t => root.classOf(t) !== "alacritty-cava-bg");
    }

    // The window this monitor holds focus on, or null when focus is elsewhere.
    //
    // `activated` is the compositor's single *global* focus, so at most one of
    // the three bars ever has this.
    readonly property var focusedToplevel: {
        for (const t of root.candidates)
            if (t.activated)
                return t;

        return null;
    }

    // So a bar that only ever reads `activated` names a window on one monitor
    // and goes blank on the other two, which is what this did until 2026-08-16
    // -- the pill came and went as you moved between screens. waybar's
    // `separate-outputs` did not do that, because it tracked `activewindow` per
    // output and kept the last one; per-monitor focus has to be remembered as
    // it passes rather than asked for after the fact.
    //
    // Nothing in the Hyprland module carries that history -- `focusHistoryID`
    // from `hyprctl clients` is the only ordering the compositor offers and it
    // is not on the toplevel object (only in the startup-snapshot
    // lastIpcObject, which is empty for anything opened since login). So each
    // bar latches its own.
    property var lastFocused: null

    onFocusedToplevelChanged: {
        if (root.focusedToplevel)
            root.lastFocused = root.focusedToplevel;
    }

    readonly property var toplevel: {
        if (root.focusedToplevel)
            return root.focusedToplevel;

        // Only if it is still here. `lastFocused` is a bare reference that
        // survives the window closing and the monitor being switched to another
        // workspace, so it is matched against the current list rather than
        // trusted -- which also means a dead one is never dereferenced.
        for (const t of root.candidates)
            if (t === root.lastFocused)
                return t;

        // Nothing on this screen has been focused since the shell started --
        // true of two monitors out of three on every reload, which is often
        // while the bar is being worked on. The most recently opened window is
        // the best guess available, and beats going blank.
        return root.candidates.length ? root.candidates[root.candidates.length - 1] : null;
    }

    readonly property string title: root.toplevel ? root.shorten(root.toplevel.title) : ""

    // An empty pill floating next to the launcher looks like a rendering fault,
    // so on an empty workspace the module goes away entirely.
    visible: root.title !== ""
    interactive: false

    // Constant width, matching the track pill beside it -- see SpotifyPill.
    implicitWidth: 340

    // A window's class, off the Wayland handle rather than lastIpcObject -- see
    // the long note in Workspaces.qml, which has the same function for the same
    // reason. lastIpcObject is an empty map for anything opened since startup.
    function classOf(t) {
        return (t && t.wayland && t.wayland.appId) || "";
    }

    // Trailing site and app noise the browsers and Office web apps append.
    // Carried over from waybar's rewrite table.
    function shorten(title) {
        return (title || "").replace(/ - Brave Search$/, "").replace(/ - Brave$/, "").replace(/ - Chromium$/, "").replace(/ - Outlook$/, "").replace(/ Microsoft Teams$/, "");
    }

    // The named window's own icon.
    Image {
        readonly property var entry: DesktopEntries.heuristicLookup(root.classOf(root.toplevel))

        visible: source !== ""
        source: entry && entry.icon ? `image://icon/${entry.icon}` : ""

        width: Theme.iconSize + 2
        height: Theme.iconSize + 2
        sourceSize: Qt.size(width, height)

        // A Row lays its children out along x and leaves y alone, so without
        // this the icon sits at the top of the pill rather than beside the
        // text. The text items get away with it because BarText fills the
        // pill's height and centres inside itself; a bare Image does not.
        anchors.verticalCenter: parent.verticalCenter
    }

    BarText {
        text: root.title
        font.weight: Font.Normal
        elide: Text.ElideRight

        // Fixed, not capped -- same reasoning as the track name in
        // SpotifyPill. A capped width still tracked the content below the cap,
        // so the centre section moved every time focus changed or a browser tab
        // retitled itself. Narrower than the old 420 cap because it now shares
        // the centre with the track rather than sitting alone on the left.
        // Natural width, capped -- the pill holds the constant size, so the
        // icon and the text stay together as one centred block.
        width: Math.min(implicitWidth, 300)
    }
}
