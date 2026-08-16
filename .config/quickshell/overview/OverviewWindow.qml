// Mission Control: every workspace on this monitor as a live miniature.
//
// Not a Picker, for the same reason PowerWindow is not one -- there is nothing
// to search and nothing to filter towards. What it borrows is the overlay
// recipe: an overlay-layer surface with an exclusive keyboard grab, opening on
// whichever screen has focus.
//
// The grid geometry is computed rather than fixed. Cells have to keep the
// monitor's aspect ratio to be honest miniatures, so the column count is chosen
// to make them as large as will fit rather than being a constant -- three
// workspaces on the ultrawide want a very different shape from eight.

import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "root:/theme"
import "root:/components"
import "root:/services"

PanelWindow {
    id: root

    visible: Overview.open

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: Overview.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    WlrLayershell.namespace: "quickshell-overview"

    screen: {
        const mon = Hyprland.focusedMonitor;
        return (mon && Quickshell.screens.find(s => s.name === mon.name)) || Quickshell.screens[0];
    }

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    exclusiveZone: 0
    color: "transparent"

    property int selected: 0

    onVisibleChanged: {
        if (root.visible) {
            // Start on the workspace you are actually on, so Return with no
            // other input is a no-op rather than a jump somewhere arbitrary.
            const i = Overview.workspaces.findIndex(ws => ws.active);
            root.selected = i < 0 ? 0 : i;
            keys.forceActiveFocus();
        }
    }

    // As dark as Power's. This covers the whole screen and the miniatures are
    // small; Picker's 0.3 left enough of the real desktop showing through that
    // the previews had to compete with the windows they are pictures of.
    Rectangle {
        anchors.fill: parent
        color: "#000000"
        opacity: 0.55
    }

    MouseArea {
        anchors.fill: parent
        onClicked: Overview.hide()
    }

    FocusScope {
        id: keys

        anchors.fill: parent
        focus: true

        readonly property int count: Overview.workspaces.length

        // Chosen so the cells come out as large as possible while still fitting
        // the area and keeping the monitor's aspect. Tried smallest-first
        // because a wide, short grid suits an ultrawide better than a square
        // one: at equal cell size, fewer rows means bigger cells.
        readonly property int columns: {
            if (keys.count <= 1)
                return 1;

            const aspect = Overview.monitorWidth / Overview.monitorHeight;
            let best = 1;
            let bestSide = 0;

            for (let cols = 1; cols <= keys.count; cols++) {
                const rows = Math.ceil(keys.count / cols);
                const w = (area.width - (cols - 1) * Theme.gap * 2) / cols;
                const h = (area.height - (rows - 1) * Theme.gap * 2) / rows;

                // The limiting dimension, given the cell must keep `aspect`.
                const side = Math.min(w, h * aspect);
                if (side > bestSide) {
                    bestSide = side;
                    best = cols;
                }
            }
            return best;
        }

        readonly property int rows: Math.max(1, Math.ceil(keys.count / keys.columns))

        readonly property real cellWidth: {
            const w = (area.width - (keys.columns - 1) * Theme.gap * 2) / keys.columns;
            const h = (area.height - (keys.rows - 1) * Theme.gap * 2) / keys.rows;
            return Math.max(80, Math.min(w, h * (Overview.monitorWidth / Overview.monitorHeight)));
        }

        readonly property real cellHeight: keys.cellWidth * (Overview.monitorHeight / Overview.monitorWidth)

        function move(dx, dy) {
            if (keys.count === 0)
                return;

            let col = root.selected % keys.columns;
            let row = Math.floor(root.selected / keys.columns);

            col = Math.max(0, Math.min(keys.columns - 1, col + dx));
            row = Math.max(0, Math.min(keys.rows - 1, row + dy));

            root.selected = Math.min(keys.count - 1, row * keys.columns + col);
        }

        Keys.onPressed: event => {
            // This window holds an exclusive grab, so Hyprland's own binds do
            // not fire while it is up -- including the one that opened it. Same
            // problem PowerWindow has, and the same fix.
            const chord = event.modifiers & (Qt.ControlModifier | Qt.MetaModifier | Qt.AltModifier);

            if (event.key === Qt.Key_Escape) {
                Overview.hide();
            } else if (event.key === Qt.Key_Tab && chord) {
                // SUPER+TAB again, closing it. Without this the toggle only
                // toggles one way and the overview reads as having hung.
                Overview.hide();
            } else if (event.key === Qt.Key_Left || (event.key === Qt.Key_H && !chord)) {
                keys.move(-1, 0);
            } else if (event.key === Qt.Key_Right || (event.key === Qt.Key_L && !chord)) {
                keys.move(1, 0);
            } else if (event.key === Qt.Key_Up || (event.key === Qt.Key_K && !chord)) {
                keys.move(0, -1);
            } else if (event.key === Qt.Key_Down || (event.key === Qt.Key_J && !chord)) {
                keys.move(0, 1);
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                Overview.activate(Overview.workspaces[root.selected]);
            } else if (event.key >= Qt.Key_1 && event.key <= Qt.Key_9 && !chord) {
                // Jump straight to a workspace by number, matching SUPER+<n>.
                // Matched on id rather than position, so the digit means the
                // same thing here as it does everywhere else.
                const id = event.key - Qt.Key_0;
                const ws = Overview.workspaces.find(w => w.id === id);
                if (ws)
                    Overview.activate(ws);
            } else {
                return;   // not ours
            }

            event.accepted = true;
        }

        Item {
            id: area

            anchors {
                fill: parent
                margins: Math.round(Math.min(parent.width, parent.height) * 0.06)
                bottomMargin: Math.round(Math.min(parent.width, parent.height) * 0.06) + 28
            }

            Grid {
                anchors.centerIn: parent

                columns: keys.columns
                spacing: Theme.gap * 2

                Repeater {
                    model: Overview.workspaces

                    WorkspaceCell {
                        required property var modelData
                        required property int index

                        workspace: modelData
                        active: Overview.open

                        width: keys.cellWidth
                        height: keys.cellHeight

                        // The keyboard selection reads as a lift rather than a
                        // second border, so it never competes with the "you are
                        // here" border the current workspace already carries.
                        opacity: root.selected === index ? 1.0 : 0.72

                        Behavior on opacity {
                            NumberAnimation {
                                duration: Theme.animation
                            }
                        }
                    }
                }
            }
        }

        BarText {
            anchors {
                horizontalCenter: parent.horizontalCenter
                bottom: parent.bottom
                bottomMargin: 24
            }

            text: "Click or Return to switch  ·  a number to jump  ·  Esc to close"
            opacity: 0.5
        }
    }
}
