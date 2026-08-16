// One workspace in the Mission Control grid: a scaled-down model of what that
// workspace actually looks like, and a drop target for windows dragged onto it.
//
// The windows are placed by their real coordinates rather than flowed into a
// row, which is the whole reason this is worth having over the bar's pill row.
// Everything is scaled by one factor -- cell width over monitor width -- so the
// cell is a true miniature: a window taking the left half of the screen takes
// the left half of the cell.
//
// The scale reference is THIS workspace's own monitor, not the focused one. The
// three outputs here are not the same shape (DP-1 is 2.39:1, DP-3 and HDMI-A-1
// are 16:9), so a single global reference would squash two thirds of the grid.
//
// The cell keeps its monitor's aspect whether or not anything is open in it, so
// an empty workspace is the same shape as a full one and the grid does not jump
// around as windows come and go.

import QtQuick
import Quickshell
import Quickshell.Hyprland
import "root:/theme"
import "root:/components"
import "root:/services"

Item {
    id: root

    required property var workspace

    // True while the overview is up; forwarded to the captures.
    property bool active: false

    readonly property bool current: root.workspace && root.workspace.active
    readonly property var toplevels: root.workspace ? root.workspace.toplevels.values : []
    readonly property var mon: root.workspace ? root.workspace.monitor : null

    // One factor for both axes. Taking the smaller of the two keeps the
    // miniature undistorted if the cell is ever not exactly the monitor's
    // aspect -- which it is, but a layout change should not silently start
    // stretching the previews.
    readonly property real scaleFactor: Math.min(body.width / Overview.logicalWidth(root.mon), body.height / Overview.logicalHeight(root.mon))

    // Does this cell hold the window being dragged? If so it lifts above its
    // neighbours, so the dragged preview is not clipped behind the cell next
    // door on its way across.
    readonly property bool holdsDragged: Overview.dragging && root.toplevels.indexOf(Overview.dragging) >= 0

    // A drag is in flight and this is not where it came from, so this cell is
    // somewhere it could land.
    readonly property bool candidate: Overview.dragging && !root.holdsDragged

    z: root.holdsDragged ? 100 : 0


    Rectangle {
        id: body

        anchors.fill: parent

        color: Qt.rgba(0, 0, 0, 0.25)
        radius: Theme.panelRadius

        // Three states rather than two. The workspace you are on is called out
        // the way the bar calls it out -- fully opaque border against a
        // recessive one -- and a cell under a live drag is called out more
        // loudly still, because during a drag "where will this land?" is the
        // only question on screen.
        border.width: (drop.containsDrag || root.current) ? 2 : 1
        border.color: {
            if (drop.containsDrag)
                return Theme.text;
            if (root.current)
                return Theme.surfaceStrong;
            return cellHover.containsMouse ? Qt.rgba(1, 1, 1, 0.35) : Theme.panelBorder;
        }

        Behavior on border.color {
            ColorAnimation {
                duration: Theme.animation
            }
        }

        // Candidate cells brighten slightly so the whole grid reads as a set of
        // places to put the thing, rather than only the one under the pointer.
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            visible: root.candidate
            color: drop.containsDrag ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.04)
        }

        // Clicking the workspace -- anywhere that is not a window -- switches to
        // it. Declared before the previews so they sit above it and keep their
        // own clicks.
        MouseArea {
            id: cellHover

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor

            onClicked: Overview.activate(root.workspace)
        }

        DropArea {
            id: drop

            anchors.fill: parent
            keys: ["overview-window"]

            onDropped: drag => {
                const preview = drag.source;
                if (preview && preview.toplevel && root.workspace)
                    Overview.moveWindow(preview.toplevel, root.workspace.id);

                drag.accept();
            }
        }

        Repeater {
            model: root.toplevels

            WindowPreview {
                required property var modelData

                // Position comes from the one hyprctl read, not from the
                // capture -- see services/Overview.qml. A window the query did
                // not cover falls back to filling the workspace, which is what a
                // lone tiled window looks like anyway; better than piling
                // everything unplaced at the origin.
                readonly property var geom: Overview.geometryFor(modelData) || ({
                        x: 0,
                        y: 0,
                        w: Overview.logicalWidth(root.mon),
                        h: Overview.logicalHeight(root.mon),
                        stack: 0
                    })

                toplevel: modelData
                active: root.active

                x: geom.x * root.scaleFactor
                y: geom.y * root.scaleFactor
                width: Math.max(8, geom.w * root.scaleFactor)
                height: Math.max(8, geom.h * root.scaleFactor)

                // Compositor stacking order, so the miniature layers the way the
                // real workspace does. See services/Overview.qml for why this is
                // not keyed off `floating`. Assigned as baseZ rather than z,
                // because the preview overrides z to lift itself while dragged.
                //
                // Biased positive rather than the obvious `-geom.stack`. That
                // put every window except the most recently focused one at a
                // NEGATIVE z, which sank it below the cell's own click handler
                // at z 0 -- so those previews could not be clicked or dragged at
                // all, and the press went to the cell instead and merely
                // switched workspace. It looked like "drag works only for
                // windows on the monitor you are viewing", because the window
                // being used is the one with focusHistoryID 0.
                baseZ: 1000 - geom.stack

                onActivated: Overview.focusWindow(modelData)
            }
        }

        // The id, bottom-left, over the miniature rather than above it. A label
        // in its own row would cost vertical space in every cell to say one
        // digit, and the corner of a scaled desktop is reliably empty.
        Rectangle {
            anchors {
                left: parent.left
                bottom: parent.bottom
                margins: 6
            }

            width: Math.max(20, idLabel.implicitWidth + 12)
            height: 20
            radius: height / 2

            // Above every preview, including a lifted one -- see WindowPreview
            // for the z bands.
            z: 20000

            color: Qt.rgba(Theme.surfaceStrong.r, Theme.surfaceStrong.g, Theme.surfaceStrong.b, root.current ? 1.0 : 0.55)

            BarText {
                id: idLabel

                anchors.centerIn: parent
                text: root.workspace ? root.workspace.id : ""
            }
        }
    }
}
