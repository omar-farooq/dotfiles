// The focused window's title, for this bar's monitor.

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
    // Found by the activated flag on the workspace's own toplevels, NOT by
    // `activeWorkspace.activeToplevel`. That is what this used to read and it is
    // why the pill has drawn nothing since the waybar migration: measured
    // 2026-08-16 across all three bars, activeToplevel was empty every time
    // while the workspace's `toplevels` list was correctly populated. Same
    // family as the lastIpcObject trap in Workspaces.qml -- the convenience
    // accessor is not filled in, the underlying list is.
    //
    // Known limit: `activated` is the compositor's single global focus, so only
    // the monitor that actually holds focus names a window; the other bars show
    // nothing rather than each naming the last window focused on their own
    // screen. That is a fair reading of "focused on this screen" -- an unfocused
    // monitor has no focused window -- but it does mean the pill comes and goes
    // as you move between monitors, which waybar's version did not do.
    readonly property var toplevel: {
        const mon = Hyprland.monitorFor(root.screen);
        const ws = mon ? mon.activeWorkspace : null;
        const list = (ws && ws.toplevels) ? ws.toplevels.values : [];

        for (const t of list)
            if (t.activated)
                return t;

        return null;
    }

    readonly property string title: root.toplevel ? root.shorten(root.toplevel.title) : ""

    // An empty pill floating next to the launcher looks like a rendering fault,
    // so on an empty workspace the module goes away entirely.
    visible: root.title !== ""
    interactive: false

    // Constant width, matching the track pill beside it -- see SpotifyPill.
    implicitWidth: 340

    // Trailing site and app noise the browsers and Office web apps append.
    // Carried over from waybar's rewrite table.
    function shorten(title) {
        return (title || "").replace(/ - Brave Search$/, "").replace(/ - Brave$/, "").replace(/ - Chromium$/, "").replace(/ - Outlook$/, "").replace(/ Microsoft Teams$/, "");
    }

    // The focused window's own icon. The class comes off the Wayland handle
    // rather than lastIpcObject, for the reason Workspaces.qml spells out --
    // lastIpcObject is empty for anything opened since startup.
    Image {
        readonly property string appClass: (root.toplevel && root.toplevel.wayland && root.toplevel.wayland.appId) || ""
        readonly property var entry: DesktopEntries.heuristicLookup(appClass)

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
