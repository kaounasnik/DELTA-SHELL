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
    readonly property int topGap: 8

    color: "transparent"
    anchors.top: true
    margins.top: 0

    // Generous static transparent Wayland surface envelope so morphing
    // never forces surface reallocation or compositor reflow.
    implicitWidth: 680
    implicitHeight: 428

    // Never push or reflow Hyprland tiled windows on hover/expand
    exclusionMode: ExclusionMode.Ignore

    WlrLayershell.namespace: "delta-island"
    // Sits on Overlay above the WlrLayer.Top Control Center shade so the top
    // Dynamic Island always stays crisp and unblurred like an Android status bar.
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    // Tight pointer mask covering strictly the centered pill + the 8px top-edge
    // pull strip directly above it — leaves the rest of the top edge click-through.
    mask: Region {
        id: pillMask
        item: hitEnvelope
    }

    // Clicking anywhere outside an expanded docked island collapses it back to minimal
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

    // Contiguous centered hit envelope (top-edge 8px touch strip + live main pill)
    Item {
        id: hitEnvelope

        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.max(96, mainPill.width)
        height: hostWindow.topGap + mainPill.height

        onXChanged: pillMask.changed()
        onYChanged: pillMask.changed()
        onWidthChanged: pillMask.changed()
        onHeightChanged: pillMask.changed()

        // Touch & pointer downward swipe (> 32px) opens Control Center
        DragHandler {
            id: pullDownHandler
            target: null
            acceptedDevices: PointerDevice.AllDevices
            xAxis.enabled: false
            yAxis.enabled: true
            dragThreshold: 6

            property bool triggeredThisDrag: false

            onActiveChanged: {
                if (!active) {
                    triggeredThisDrag = false;
                }
            }

            onCentroidChanged: {
                if (!active || triggeredThisDrag || ShellState.controlCenterOpen) {
                    return;
                }
                const dy = centroid.scenePosition.y - centroid.scenePressPosition.y;
                if (dy > 32) {
                    triggeredThisDrag = true;
                    ShellState.toggleControlCenter();
                }
            }
        }

        // Unified top-center Dynamic Island capsule
        PillSurface {
            id: mainPill

            anchors.top: parent.top
            anchors.topMargin: hostWindow.topGap
            anchors.horizontalCenter: parent.horizontalCenter

            targetWidth: hostWindow.hasDockedIslands
                ? (dockedRow.implicitWidth + Theme.pillPadding * 2)
                : 64
            targetHeight: hostWindow.hasDockedIslands
                ? (dockedRow.implicitHeight + Theme.pillPadding * 2)
                : 16
            targetRadius: hostWindow.hasExpandedIsland ? Theme.radiusExpanded : Theme.radiusFull
            springMotion: true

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
}
