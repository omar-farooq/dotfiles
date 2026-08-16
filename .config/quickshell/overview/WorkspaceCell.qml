// One workspace in the Mission Control grid: a scaled-down model of what that
// workspace actually looks like.
//
// The windows are placed by their real coordinates rather than flowed into a
// row, which is the whole reason this is worth having over the bar's pill row.
// Everything is scaled by one factor -- cell width over monitor width -- so the
// cell is a true miniature: a window taking the left half of the screen takes
// the left half of the cell.
//
// The cell keeps the monitor's aspect ratio whether or not anything is open in
// it, so an empty workspace is the same shape as a full one and the grid does
// not jump around as windows come and go.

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

    // One factor for both axes. Taking the smaller of the two keeps the
    // miniature undistorted if the cell is ever not exactly the monitor's
    // aspect -- which it is, but a layout change should not silently start
    // stretching the previews.
    readonly property real scaleFactor: Math.min(body.width / Overview.monitorWidth, body.height / Overview.monitorHeight)

    Rectangle {
        id: body

        anchors.fill: parent

        color: Qt.rgba(0, 0, 0, 0.25)
        radius: Theme.panelRadius

        // The workspace you are on is called out the way the bar calls it out:
        // fully opaque border against a recessive one. Hovering lifts it part of
        // the way, so the thing under the pointer reads as a target.
        border.width: root.current ? 2 : 1
        border.color: root.current ? Theme.surfaceStrong : (cellHover.containsMouse ? Qt.rgba(1, 1, 1, 0.35) : Theme.panelBorder)

        Behavior on border.color {
            ColorAnimation {
                duration: Theme.animation
            }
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
                        w: Overview.monitorWidth,
                        h: Overview.monitorHeight,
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
                // not keyed off `floating`.
                z: -geom.stack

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
            z: 2

            color: Qt.rgba(Theme.surfaceStrong.r, Theme.surfaceStrong.g, Theme.surfaceStrong.b, root.current ? 1.0 : 0.55)

            BarText {
                id: idLabel

                anchors.centerIn: parent
                text: root.workspace ? root.workspace.id : ""
            }
        }
    }
}
