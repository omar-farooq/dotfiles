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

    // The toplevel currently being dragged, or null. Held here rather than in
    // the cell that owns it because two other things need to know: that cell has
    // to lift its z so the dragged preview draws over its neighbours, and every
    // OTHER cell wants to show itself as a target. Only one drag at a time, so
    // one slot is enough.
    property var dragging: null

    // address -> { x, y, w, h, floating, fullscreen, stack }, in LOGICAL pixels
    // and local to the window's own monitor.
    property var geometry: ({})

    readonly property var monitor: Hyprland.focusedMonitor

    // Real workspaces only, in id order. Negative ids are Hyprland's special
    // workspaces (scratchpads), which have no place in a spatial overview.
    readonly property var workspaces: Hyprland.workspaces.values.filter(ws => ws.id > 0).sort((a, b) => a.id - b.id)

    // Every monitor, each with its own workspaces: [{ monitor, workspaces }].
    //
    // Grouped rather than pooled into one flat grid. Pooling would put a 16:9
    // workspace next to a 21:9 one with nothing to say why they are different
    // shapes, and it would lose the one thing a multi-monitor overview is for --
    // seeing which screen a window is on. Monitors are in x order, so the rows
    // read left-to-right in the same order the screens physically sit.
    readonly property var monitorGroups: {
        const mons = Hyprland.monitors.values.slice().sort((a, b) => a.x - b.x);

        return mons.map(m => ({
                    monitor: m,
                    workspaces: root.workspaces.filter(ws => ws.monitor && ws.monitor.name === m.name)
                })).filter(g => g.workspaces.length > 0);
    }

    // A monitor's logical size -- the frame window coordinates are expressed in.
    // Per monitor rather than one global pair, because the three outputs here
    // are not the same shape (DP-1 is 2.39:1, the other two are 16:9) and a cell
    // has to carry its own screen's aspect to be an honest miniature of it.
    function logicalWidth(mon) {
        return (mon && mon.width / (mon.scale || 1)) || 1920;
    }

    function logicalHeight(mon) {
        return (mon && mon.height / (mon.scale || 1)) || 1080;
    }

    function aspectOf(mon) {
        return root.logicalWidth(mon) / root.logicalHeight(mon);
    }

    onOpenChanged: {
        // A drag cannot survive the window closing under it.
        root.dragging = null;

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

    // Dispatchers go through the Lua API, NOT the plain Hyprland names.
    //
    // This config is Lua, and Hyprland evaluates everything arriving on
    // `/dispatch` as Lua before anything else -- verified at the raw socket, so
    // it is the compositor doing it rather than hyprctl. `focuswindow
    // address:0x…` therefore comes back as a Lua syntax error, and it fails
    // *silently* from Quickshell's point of view: the call returns, nothing
    // happens, and only the shell log says why. Anything dispatched from here
    // has to be an `hl.dsp.*` expression.
    //
    // The argument names are not in the stubs at /usr/share/hypr/stubs -- they
    // are `fun(...)` there. They came out of the runtime errors, which list
    // them: `hl.focus` takes one of direction/monitor/window/urgent_or_last/last.
    // Add a workspace to a monitor's row.
    //
    // Shells out to ws-scroll.sh rather than dispatching from here, for the
    // reason bar/Workspaces.qml gives about its scroll wheel: choosing the id
    // means knowing which ids conf/workspaces/default.lua pins to *other*
    // monitors, and a second copy of that rule in QML would drift from the
    // script's. `new` was added there for this.
    //
    // Nothing has to undo it afterwards. Ids 1-9 are `persistent = true`, so
    // they survive being empty; anything minted above that is unbound, and
    // Hyprland removes it the moment it is empty and no longer active. Verified
    // 2026-08-16 -- which is the whole of the "auto-delete unused workspaces"
    // half of this, already true before it was asked for.
    function createWorkspace(mon) {
        if (!mon)
            return;

        Quickshell.execDetached([`${Quickshell.env("HOME")}/.config/hypr/scripts/ws-scroll.sh`, "new", mon.name]);

        // Creating switches to the new workspace, so staying open would leave
        // the overview covering the empty screen it just put you on.
        root.hide();
    }

    function focusWindow(toplevel) {
        if (!toplevel)
            return;

        Hyprland.dispatch(`hl.dsp.focus({ window = "address:0x${root.normaliseAddress(toplevel.address)}" })`);
        root.hide();
    }

    // For dragging a window between workspaces. `silent` keeps the current
    // workspace on screen instead of following the window across, which is the
    // whole point when the overview is showing both.
    //
    // One window at a time is deliberate and is what makes this safe: a bulk
    // swap of two workspaces' contents would be a movetoworkspacesilent per
    // window, which rebuilds the tiling tree and scrambles a dwindle layout.
    // One deliberate move re-tiles only what it has to.
    function moveWindow(toplevel, wsId) {
        if (!toplevel)
            return;

        // Dropping a window back where it started is a no-op, not a move --
        // without this it still costs a dispatch and a re-read, and Hyprland
        // re-tiles the workspace for nothing.
        if (toplevel.workspace && toplevel.workspace.id === wsId)
            return;

        // There is no silent variant in the Lua API. `hl.dsp.window.move`
        // accepts direction / x+y / workspace / into_group / out_of_group and
        // nothing else -- a `silent = true` is accepted and then ignored, since
        // unknown keys are not rejected. Measured: the view followed the window
        // across, leaving you on the destination workspace once the overview
        // closed.
        //
        // So the follow is undone instead. Where you were is captured first,
        // because the move itself changes it -- and it is a workspace object
        // rather than an id, so re-activating it lands on the right monitor even
        // when the window was dragged onto a different screen.
        const wasOn = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.activeWorkspace : null;

        Hyprland.dispatch(`hl.dsp.window.move({ workspace = ${wsId}, window = "address:0x${root.normaliseAddress(toplevel.address)}" })`);

        if (wasOn)
            wasOn.activate();

        // The window has moved but `hyprctl clients` was read on open, so the
        // cached geometry now describes the old workspace. Re-read rather than
        // patching the entry by hand: the move also re-tiles whatever is left
        // behind, so one stale record is never the only thing that changed.
        root.refresh();
    }
}
