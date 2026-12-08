import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "."
import "../components"

PanelWindow {
    id: hostWindow

    readonly property bool hasDockedIslands: ShellState.dockedIds.length > 0
    readonly property bool hasExpandedIsland: ShellState.expandedId !== ""

    color: "transparent"
    anchors.top: true
    margins.top: 8

    // Generous static transparent Wayland surface envelope so morphing
    // never forces surface reallocation or compositor reflow.
    implicitWidth: 680
    implicitHeight: 420

    // Never push or reflow Hyprland tiled windows on hover/expand
    exclusionMode: ExclusionMode.Ignore

    WlrLayershell.namespace: "delta-island"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    // Restrict pointer input strictly to the live pill geometry
    mask: Region {
        id: pillMask
        item: mainPill
    }

    // Clicking anywhere outside the expanded pill dismisses back to minimal
    HyprlandFocusGrab {
        id: expandGrab
        windows: [hostWindow]
        active: hostWindow.hasExpandedIsland
        onCleared: {
            if (ShellState.expandedId !== "") {
                ShellState.collapseAll();
            }
        }
    }

    // Unified top-center Dynamic Island capsule
    PillSurface {
        id: mainPill

        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter

        targetWidth: hostWindow.hasDockedIslands
            ? (dockedRow.implicitWidth + Theme.pillPadding * 2)
            : 64
        targetHeight: hostWindow.hasDockedIslands
            ? (dockedRow.implicitHeight + Theme.pillPadding * 2)
            : 16
        targetRadius: hostWindow.hasExpandedIsland ? Theme.radiusExpanded : Theme.radiusFull
        springMotion: true

        // Flush Wayland wl_region input mask on every morph frame
        onXChanged: pillMask.changed()
        onYChanged: pillMask.changed()
        onWidthChanged: pillMask.changed()
        onHeightChanged: pillMask.changed()

        // Idle notch state when zero islands are docked
        Item {
            id: idleNotch
            anchors.fill: parent
            visible: !hostWindow.hasDockedIslands

            Rectangle {
                anchors.centerIn: parent
                width: idleArea.containsMouse ? 28 : 18
                height: 4
                radius: 2
                color: ShellState.controlCenterOpen
                    ? Theme.telemetry
                    : (idleArea.containsMouse ? Theme.textPrimary : Theme.textMuted)

                Behavior on width {
                    NumberAnimation { duration: Theme.animFast; easing.type: Theme.easingSmooth }
                }
                Behavior on color {
                    ColorAnimation { duration: Theme.animFast }
                }
            }

            MouseArea {
                id: idleArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: ShellState.toggleControlCenter()
            }
        }

        // Docked islands row
        RowLayout {
            id: dockedRow
            anchors.centerIn: parent
            visible: hostWindow.hasDockedIslands
            spacing: Theme.slotSpacing

            Repeater {
                model: ScriptModel {
                    values: ShellState.dockedIds
                }

                delegate: DockedIslandSlot {
                    required property string modelData
                    islandId: modelData
                    hostWindowRef: hostWindow
                }
            }
        }
    }
}
