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
    readonly property int topGap: 4

    // Fixed exclusive zone strictly equal to topGap (4) + minimal pill height (32 + 5*2 = 42) = 46px.
    // NEVER bound to mainPill.height so tiled Hyprland windows stay cleanly below the top bar
    // while hovering/expanding islands overflows smoothly downward with zero window reflow.
    readonly property int fixedExclusiveZone: topGap + Theme.islandMinimalSize + Theme.pillPadding * 2

    color: "transparent"
    anchors.top: true
    margins.top: 0

    // Generous static transparent Wayland surface envelope so morphing
    // never forces surface reallocation or compositor reflow.
    implicitWidth: 760
    implicitHeight: 460

    // Reserve fixed top screen space for the minimal bar only
    exclusionMode: ExclusionMode.Normal
    exclusiveZone: fixedExclusiveZone

    WlrLayershell.namespace: "delta-island"
    // Sits on Overlay above the WlrLayer.Top Control Center shade
    WlrLayershell.layer: WlrLayer.Overlay
    // Switches to OnDemand strictly while an expanded docked island needs text input (e.g. Wi-Fi PSK)
    WlrLayershell.keyboardFocus: ShellState.islandNeedsKeyboard
        ? WlrKeyboardFocus.OnDemand
        : WlrKeyboardFocus.None

    // Tight pointer mask covering strictly the centered pill + top-edge pull strip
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

    // Contiguous centered hit envelope (top-edge touch strip + live unified main pill)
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

        // Unified top-center Dynamic Island capsule (#000000)
        PillSurface {
            id: mainPill

            anchors.top: parent.top
            anchors.topMargin: hostWindow.topGap
            anchors.horizontalCenter: parent.horizontalCenter

            targetWidth: pillRow.implicitWidth + Theme.pillPadding * 2
            targetHeight: pillRow.implicitHeight + Theme.pillPadding * 2
            targetRadius: hostWindow.hasExpandedIsland ? Theme.radiusExpanded : Theme.radiusFull
            springMotion: true

            onWidthChanged: pillMask.changed()
            onHeightChanged: pillMask.changed()

            // Clicking the capsule background opens/closes Control Center
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton
                cursorShape: Qt.PointingHandCursor
                onClicked: ShellState.toggleControlCenter()
            }

            RowLayout {
                id: pillRow
                anchors.centerIn: parent
                spacing: Theme.slotSpacing

                // Permanent 5-dot paged Workspace Manager (always present, never an island)
                WorkspaceDots {
                    id: workspaceDots
                }

                // Minimal vertical hairline divider when 1+ islands are docked
                Rectangle {
                    visible: hostWindow.hasDockedIslands
                    Layout.alignment: Qt.AlignVCenter
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: 16
                    color: Theme.borderHairline
                }

                // Active docked islands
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
