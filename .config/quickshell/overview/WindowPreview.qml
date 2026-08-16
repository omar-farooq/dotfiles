// One window inside a workspace cell: a live capture of it, or its icon when
// there is nothing to capture.
//
// The capture is a ScreencopyView pointed at the toplevel's `wayland` handle.
// Two of its properties do work here that ml4w's overview does without:
//
//   `hasContent` gates the icon fallback, so the icon is only built for windows
//   that genuinely have no frame -- ml4w paints one under every preview
//   unconditionally, which is a decoded image per window for nothing.
//
//   `sourceSize` gives the capture's real dimensions, so nothing here needs the
//   window's size from hyprctl. Note it is in PHYSICAL pixels: a window on the
//   scale-2 monitor reports 3780x2020 where hyprctl says 1890x1010. Only ever
//   use it as a ratio -- the layout coordinates come from Overview.geometry,
//   which is logical.
//
// `live` is bound to the overview being open, so nothing is being captured
// while the window is down. That is the single biggest cost in a preview grid:
// left unbound, every window on every workspace would be captured continuously
// for a panel nobody is looking at.

import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "root:/theme"
import "root:/components"
import "root:/services"

Item {
    id: root

    required property var toplevel

    // True while the whole overview is up. Gates capture rather than visibility.
    property bool active: false

    signal activated

    readonly property string appClass: (toplevel && toplevel.wayland && toplevel.wayland.appId) || ""
    readonly property var entry: DesktopEntries.heuristicLookup(root.appClass)

    Rectangle {
        anchors.fill: parent

        // An opaque ground under the capture. Without it a window with any
        // transparency of its own -- Alacritty here -- composites against the
        // dimmed desktop showing through the overlay, so the preview looks
        // washed out in a way the real window never does.
        color: Theme.background
        radius: 4

        border.width: hover.containsMouse ? 2 : 1
        border.color: hover.containsMouse ? Theme.surfaceStrong : Theme.panelBorder

        // ScreencopyView paints its capture at NATIVE size and has no fill mode
        // -- setting width/height (or anchors.fill) sizes the item but not the
        // picture, so a 240x140 view of a 3440x1440 window draws a 1:1 crop of
        // the top-left corner rather than a miniature. Measured, not assumed:
        // a probe at 240x140 rendered full-size browser chrome.
        //
        // So the view is given its true size and scaled down by a transform.
        // `scale` is about the item centre by default and `anchors.centerIn`
        // keeps it there, which avoids the circular binding that sizing the
        // parent from the scaled child would create.
        Item {
            id: box

            anchors.fill: parent
            anchors.margins: 1
            clip: true

            ScreencopyView {
                id: capture

                anchors.centerIn: parent

                // Floored at 1: sourceSize is 0x0 until the first frame lands,
                // and a zero-sized item makes the scale below a division by zero.
                width: Math.max(1, capture.sourceSize.width)
                height: Math.max(1, capture.sourceSize.height)

                scale: Math.min(box.width / capture.width, box.height / capture.height)

                // Load-bearing, and not for the reason it looks like. Without
                // it the capture is painted straight into the scene at native
                // size and BOTH the item's size and its scale transform are
                // ignored -- verified by logging: scale reads 0.411 while the
                // picture stays 1:1. Rendering through a layer puts the capture
                // in a texture first, and the texture is what the transform
                // then applies to. ml4w's overview sets this too, but attributes
                // it to their rounded-corner mask.
                layer.enabled: true
                layer.smooth: true

                captureSource: root.active && root.toplevel ? root.toplevel.wayland : null

                // Live only while the overview is open. See the note at the top.
                live: root.active
            }
        }

        // Shown only when the capture has produced nothing. A frame that has
        // arrived but is black still counts as content, so this does not catch
        // every empty-looking preview -- it catches the ones with no frame at
        // all, which is the case that would otherwise be a blank rectangle.
        Image {
            anchors.centerIn: parent

            visible: !capture.hasContent
            source: root.entry && root.entry.icon ? `image://icon/${root.entry.icon}` : ""

            readonly property int side: Math.max(16, Math.min(64, Math.min(parent.width, parent.height) * 0.4))

            width: side
            height: side
            sourceSize: Qt.size(side, side)
        }

        // Class name, for a window whose capture and icon both came to nothing.
        BarText {
            anchors.centerIn: parent
            visible: !capture.hasContent && (!root.entry || !root.entry.icon)
            text: root.appClass
            opacity: 0.7
            elide: Text.ElideRight
            width: parent.width - 8
            horizontalAlignment: Text.AlignHCenter
        }

        MouseArea {
            id: hover

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor

            onClicked: root.activated()
        }
    }
}
