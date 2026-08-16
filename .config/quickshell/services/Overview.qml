pragma Singleton

// Mission Control's data: which workspaces to draw, and where each window sits
// inside them.
//
// The windows themselves come from Quickshell.Hyprland -- `ws.toplevels.values`
// gives the live handles, and a handle is what ScreencopyView captures. What
// Quickshell does NOT expose is where a window sits on screen, so that comes
// from one `hyprctl clients -j` on open, joined to the toplevels by address.
//
// Deliberately a single query per open rather than a poll. ml4w's overview keeps
// five `hyprctl` subprocesses running (clients, monitors, layers, workspaces,
// activeworkspace) to hold the same picture live; this window is a momentary
// thing, so it reads the world once when it appears and lets the captures --
// which ARE live -- carry any motion.
//
// Note HyprlandToplevel.lastIpcObject is not usable for this: it is only filled
// by the single `hyprctl clients` query Quickshell runs at startup, so every
// window opened since is an empty map. bar/Workspaces.qml hit the same wall and
// has the long version.

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

Singleton {
    id: root

    property bool open: false

    // address -> { x, y, w, h, floating, fullscreen }, in LOGICAL pixels and
    // local to the window's own monitor.
    property var geometry: ({})

    // The overview shows one monitor's workspaces, the way each bar does -- see
    // bar/Workspaces.qml, where per-monitor is a hard requirement rather than a
    // preference. It also matches what the window itself does: like Power and
    // Picker, it opens on whichever screen has focus, so showing another
    // screen's workspaces on it would be answering a question nobody asked.
    //
    // Flip this to false to pool every monitor's workspaces into one grid. Left
    // as a property because it is the one genuinely open question in the design
    // and the answer is a matter of taste, not correctness.
    readonly property bool perMonitor: true

    readonly property var monitor: Hyprland.focusedMonitor

    // Real workspaces only, in id order. Negative ids are Hyprland's special
    // workspaces (scratchpads), which have no place in a spatial overview.
    readonly property var workspaces: {
        const all = Hyprland.workspaces.values.filter(ws => ws.id > 0);
        const mon = root.monitor;

        const mine = (root.perMonitor && mon) ? all.filter(ws => ws.monitor && ws.monitor.name === mon.name) : all;

        return mine.sort((a, b) => a.id - b.id);
    }

    // The monitor's logical size, which is what window coordinates are in. Used
    // as the aspect and the scale reference for every cell, so an empty
    // workspace is the same shape as a full one.
    readonly property real monitorWidth: (root.monitor && root.monitor.width / (root.monitor.scale || 1)) || 1920
    readonly property real monitorHeight: (root.monitor && root.monitor.height / (root.monitor.scale || 1)) || 1080

    onOpenChanged: {
        if (root.open) {
            // Re-read rather than cache. Windows move, and this is one cheap
            // subprocess against an action the user just asked for.
            Hyprland.refreshWorkspaces();
            Hyprland.refreshToplevels();
            root.refresh();
        }
    }

    function toggle() {
        root.open = !root.open;
    }

    function hide() {
        root.open = false;
    }

    function refresh() {
        if (!clients.running)
            clients.running = true;
    }

    Process {
        id: clients

        command: ["hyprctl", "clients", "-j"]

        stdout: StdioCollector {
            onStreamFinished: root.geometry = root.parseClients(text)
        }
    }

    // `hyprctl clients` reports `at` in GLOBAL compositor coordinates -- a
    // window on the second monitor starts at x=3440, not x=0 -- so the monitor's
    // own origin comes off here. Every consumer then gets coordinates local to
    // the workspace it is drawing, which is the only frame a cell can lay out in.
    function parseClients(text) {
        let raw = [];
        try {
            raw = JSON.parse(text);
        } catch (e) {
            console.warn("Overview: could not parse hyprctl clients:", e);
            return {};
        }

        // Monitor id -> origin, so each window can be made local to its own
        // screen rather than to the focused one.
        const origins = {};
        for (const m of Hyprland.monitors.values)
            origins[m.id] = {
                x: m.x,
                y: m.y
            };

        const out = {};
        for (const c of raw) {
            if (!c.address)
                continue;

            const origin = origins[c.monitor] || {
                x: 0,
                y: 0
            };

            out[root.normaliseAddress(c.address)] = {
                x: c.at[0] - origin.x,
                y: c.at[1] - origin.y,
                w: c.size[0],
                h: c.size[1],
                floating: !!c.floating,
                fullscreen: (c.fullscreen || 0) > 0,

                // Stacking. `focusHistoryID` counts up from 0 for the most
                // recently focused window, which is the order they are drawn
                // in, so negating it gives a usable z.
                //
                // This replaced keying z off `floating`, which looked right and
                // was backwards for the case that matters here: the cava
                // visualiser wallpapered onto DP-1 reports floating AND pinned,
                // so a "floating goes on top" rule drew it over every terminal
                // on that monitor -- the exact opposite of where it sits.
                stack: c.focusHistoryID || 0
            };
        }
        return out;
    }

    // hyprctl writes addresses as `0x55ad52140f40`; HyprlandToplevel.address is
    // the same value without the prefix. Normalised in one place so the join
    // cannot silently miss and leave every window at 0,0.
    function normaliseAddress(addr) {
        const s = `${addr}`;
        return s.startsWith("0x") ? s.slice(2) : s;
    }

    function geometryFor(toplevel) {
        return toplevel ? root.geometry[root.normaliseAddress(toplevel.address)] : undefined;
    }

    // Switching workspace closes the overview: it is a chooser, and leaving it
    // up over the workspace just chosen would hide the thing being looked at.
    function activate(ws) {
        if (!ws)
            return;

        ws.activate();
        root.hide();
    }

    function focusWindow(toplevel) {
        if (!toplevel)
            return;

        Hyprland.dispatch(`focuswindow address:0x${root.normaliseAddress(toplevel.address)}`);
        root.hide();
    }

    // For dragging a window between workspaces. `silent` keeps the current
    // workspace on screen instead of following the window across, which is the
    // whole point when the overview is showing both.
    function moveWindow(toplevel, wsId) {
        if (!toplevel)
            return;

        Hyprland.dispatch(`movetoworkspacesilent ${wsId},address:0x${root.normaliseAddress(toplevel.address)}`);

        // The window has moved but `hyprctl clients` was read on open, so the
        // cached geometry now describes the old workspace. Re-read rather than
        // patching the entry by hand: the move also re-tiles whatever is left
        // behind, so one stale record is never the only thing that changed.
        root.refresh();
    }
}
