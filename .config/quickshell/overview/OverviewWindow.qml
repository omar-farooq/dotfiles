// Mission Control: every workspace on every monitor as a live miniature.
//
// Not a Picker, for the same reason PowerWindow is not one -- there is nothing
// to search and nothing to filter towards. What it borrows is the overlay
// recipe: an overlay-layer surface with an exclusive keyboard grab, opening on
// whichever screen has focus.
//
// One row per monitor, in the order the screens physically sit, rather than one
// pooled grid. Pooling would put a 21:9 workspace beside a 16:9 one with nothing
// to say why they are different shapes, and would lose the thing a
// multi-monitor overview is for: seeing which screen a window is on.
//
// Cell height is uniform across rows and the width follows each monitor's own
// aspect, so DP-1's cells come out wider than the other two. That is honest --
// they are wider screens -- and it makes the rows identifiable at a glance.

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

    // Selection is (row, column) rather than one flat index, because the rows
    // are ragged -- monitors need not have the same number of workspaces -- and
    // a flat index would make Down mean something different in every column.
    property int selGroup: 0
    property int selIndex: 0

    readonly property var groups: Overview.monitorGroups

    onVisibleChanged: {
        if (root.visible) {
            // Start on the workspace you are actually on, so Return with no
            // other input is a no-op rather than a jump somewhere arbitrary.
            root.selGroup = 0;
            root.selIndex = 0;

            for (let g = 0; g < root.groups.length; g++) {
                const i = root.groups[g].workspaces.findIndex(ws => ws.active && ws.monitor && ws.monitor.name === root.groups[g].monitor.name);
                if (i >= 0) {
                    root.selGroup = g;
                    root.selIndex = i;
                    break;
                }
            }

            keys.forceActiveFocus();
        }
    }

    function selectedWorkspace() {
        const g = root.groups[root.selGroup];
        return g ? g.workspaces[root.selIndex] : null;
    }

    // As dark as Power's. This covers the whole screen and the miniatures are
    // small; Picker's 0.3 left enough of the real desktop showing through that
    // the previews had to compete with the windows they are pictures of.
    Rectangle {
        anchors.fill: parent
        color: "#000000"

        // Fades in rather than snapping. The window itself appears instantly,
        // so without this the whole screen changes brightness in one frame,
        // which on three monitors reads as a flicker rather than as something
        // opening.
        opacity: Overview.open ? 0.55 : 0

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.animation
                easing.type: Easing.OutCubic
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        onClicked: Overview.hide()
    }

    FocusScope {
        id: keys

        anchors.fill: parent
        focus: true

        readonly property int headerHeight: 18
        readonly property int headerGap: 6
        readonly property int rowGap: Theme.gap * 2

        // Cell height is shared by every row, and is whichever of two limits
        // bites first: the height available once the headers are paid for, or
        // the height at which the widest row still fits across.
        readonly property real cellHeight: {
            const n = root.groups.length;
            if (n === 0)
                return 100;

            const chrome = n * (keys.headerHeight + keys.headerGap) + (n - 1) * keys.rowGap;
            const byHeight = (area.height - chrome) / n;

            // Each row is `count` cells plus the square + tile, so count gaps
            // and a width of count*h*aspect + h. Solving that for h is where
            // the `+ 1` comes from.
            let byWidth = Infinity;
            for (const g of root.groups) {
                const count = g.workspaces.length;
                const usable = area.width - count * keys.rowGap;
                byWidth = Math.min(byWidth, usable / (count * Overview.aspectOf(g.monitor) + 1));
            }

            return Math.max(60, Math.min(byHeight, byWidth));
        }

        // The widest row, so the narrower ones can be centred against it rather
        // than left-aligned. Rows differ in width because the monitors differ in
        // both aspect and workspace count, and a ragged left-aligned stack reads
        // as a layout bug rather than as three different screens.
        readonly property real gridWidth: {
            let w = 0;
            for (const g of root.groups) {
                const count = g.workspaces.length;
                w = Math.max(w, count * keys.cellHeight * Overview.aspectOf(g.monitor) + keys.cellHeight + count * keys.rowGap);
            }
            return w;
        }

        function move(dx, dy) {
            if (root.groups.length === 0)
                return;

            if (dy !== 0) {
                root.selGroup = Math.max(0, Math.min(root.groups.length - 1, root.selGroup + dy));
                // Keep the column where possible; a shorter row clamps.
                root.selIndex = Math.min(root.selIndex, root.groups[root.selGroup].workspaces.length - 1);
            }

            if (dx !== 0)
                root.selIndex = Math.max(0, Math.min(root.groups[root.selGroup].workspaces.length - 1, root.selIndex + dx));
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
                Overview.activate(root.selectedWorkspace());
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
                margins: Math.round(Math.min(parent.width, parent.height) * 0.05)
                bottomMargin: Math.round(Math.min(parent.width, parent.height) * 0.05) + 28
            }

            Column {
                anchors.centerIn: parent
                spacing: keys.rowGap
                width: keys.gridWidth

                // Rises the last few percent into place as it fades in. Kept
                // small and short: this is a view you open twenty times a day
                // to answer a question, and anything longer than the bar's own
                // animation would be in the way rather than pleasant.
                opacity: Overview.open ? 1 : 0
                scale: Overview.open ? 1 : 0.97

                Behavior on opacity {
                    NumberAnimation {
                        duration: Theme.animation
                        easing.type: Easing.OutCubic
                    }
                }

                Behavior on scale {
                    NumberAnimation {
                        duration: Theme.animation
                        easing.type: Easing.OutCubic
                    }
                }

                Repeater {
                    model: root.groups

                    Column {
                        id: section

                        required property var modelData
                        required property int index

                        spacing: keys.headerGap
                        width: parent.width

                        readonly property real cellWidth: keys.cellHeight * Overview.aspectOf(section.modelData.monitor)

                        BarText {
                            height: keys.headerHeight

                            // Name plus resolution: the names alone do not say
                            // which screen is which, and the shape of the row
                            // below is the other half of the answer.
                            text: `${section.modelData.monitor.name}   ${Math.round(Overview.logicalWidth(section.modelData.monitor))}x${Math.round(Overview.logicalHeight(section.modelData.monitor))}`
                            opacity: 0.45
                            font.pixelSize: Theme.fontSize - 2
                        }

                        Row {
                            anchors.horizontalCenter: parent.horizontalCenter
                            spacing: keys.rowGap

                            Repeater {
                                model: section.modelData.workspaces

                                WorkspaceCell {
                                    required property var modelData
                                    required property int index

                                    workspace: modelData
                                    active: Overview.open

                                    width: section.cellWidth
                                    height: keys.cellHeight

                                    // The keyboard selection reads as a lift
                                    // rather than a second border, so it never
                                    // competes with the "you are here" border
                                    // the current workspace already carries.
                                    opacity: (root.selGroup === section.index && root.selIndex === index) ? 1.0 : 0.72

                                    Behavior on opacity {
                                        NumberAnimation {
                                            duration: Theme.animation
                                        }
                                    }
                                }
                            }

                            // Add a workspace to this monitor's row.
                            //
                            // Square rather than the monitor's aspect, and
                            // outlined rather than filled: it is an action, not
                            // a place, and at cell width it would read as a
                            // workspace that happens to be empty.
                            Rectangle {
                                id: addTile

                                width: keys.cellHeight
                                height: keys.cellHeight
                                radius: Theme.panelRadius

                                color: addHover.containsMouse ? Qt.rgba(1, 1, 1, 0.06) : "transparent"
                                border.width: 1
                                border.color: addHover.containsMouse ? Qt.rgba(1, 1, 1, 0.35) : Qt.rgba(1, 1, 1, 0.12)

                                Behavior on color {
                                    ColorAnimation {
                                        duration: Theme.animation
                                    }
                                }

                                Behavior on border.color {
                                    ColorAnimation {
                                        duration: Theme.animation
                                    }
                                }

                                BarIcon {
                                    anchors.centerIn: parent
                                    text: Icons.addWorkspace
                                    font.pixelSize: Math.max(14, keys.cellHeight * 0.18)
                                    opacity: addHover.containsMouse ? 0.9 : 0.4
                                }

                                MouseArea {
                                    id: addHover

                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor

                                    onClicked: Overview.createWorkspace(section.modelData.monitor)
                                }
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

            text: Overview.dragging ? "Drop on a workspace to move the window there" : "Click or Return to switch  ·  drag a window to move it  ·  a number to jump  ·  Esc to close"
            opacity: 0.5
        }
    }
}
