import QtQuick
import QtQuick.Layouts
import "."
import "../services"

Item {
    id: wsDots

    readonly property int activeId: HyprlandService.activeWorkspaceId
    readonly property int pageIndex: Math.floor((Math.max(1, activeId) - 1) / 5)
    readonly property var visibleWorkspaceIds: [
        pageIndex * 5 + 1,
        pageIndex * 5 + 2,
        pageIndex * 5 + 3,
        pageIndex * 5 + 4,
        pageIndex * 5 + 5
    ]

    property real wheelAccum: 0

    implicitWidth: dotsRow.implicitWidth + 14
    implicitHeight: Theme.islandMinimalSize

    Layout.alignment: Qt.AlignVCenter

    // Smooth wheel stepping across 5-workspace page boundaries
    WheelHandler {
        id: wsWheel
        acceptedDevices: PointerDevice.AllDevices
        onWheel: event => {
            const delta = (Math.abs(event.angleDelta.y) >= Math.abs(event.angleDelta.x))
                ? event.angleDelta.y
                : event.angleDelta.x;
            if (delta === 0) {
                return;
            }
            wsDots.wheelAccum += delta;
            if (wsDots.wheelAccum <= -120) {
                HyprlandService.stepWorkspace(1);
                wsDots.wheelAccum = 0;
            } else if (wsDots.wheelAccum >= 120) {
                HyprlandService.stepWorkspace(-1);
                wsDots.wheelAccum = 0;
            }
        }
    }

    Row {
        id: dotsRow
        anchors.centerIn: parent
        spacing: 2

        Repeater {
            model: wsDots.visibleWorkspaceIds

            delegate: Item {
                id: dotSlot

                required property int modelData
                readonly property bool isFocused: wsDots.activeId === modelData
                readonly property bool isOccupied: HyprlandService.occupiedMap[modelData] === true

                width: isFocused ? 24 : 14
                height: Theme.islandMinimalSize

                Behavior on width {
                    NumberAnimation {
                        duration: Theme.scaledDuration(180)
                        easing.type: Easing.OutCubic
                    }
                }

                Rectangle {
                    id: dotVisual
                    anchors.centerIn: parent
                    width: dotSlot.isFocused ? 18 : (dotSlot.isOccupied ? 7 : 6)
                    height: dotSlot.isFocused ? 7 : (dotSlot.isOccupied ? 7 : 6)
                    radius: height / 2
                    antialiasing: true

                    color: (dotSlot.isFocused || dotSlot.isOccupied)
                        ? Theme.systemAccent
                        : (dotArea.containsMouse ? Qt.rgba(1, 1, 1, 0.42) : Qt.rgba(1, 1, 1, 0.20))

                    opacity: {
                        if (dotSlot.isFocused) return 1.0;
                        if (dotSlot.isOccupied) return dotArea.containsMouse ? 0.92 : 0.75;
                        return 1.0;
                    }

                    Behavior on width {
                        NumberAnimation {
                            duration: Theme.scaledDuration(180)
                            easing.type: Easing.OutCubic
                        }
                    }

                    Behavior on height {
                        NumberAnimation {
                            duration: Theme.scaledDuration(160)
                            easing.type: Easing.OutCubic
                        }
                    }

                    Behavior on color {
                        ColorAnimation { duration: Theme.animFast }
                    }

                    Behavior on opacity {
                        NumberAnimation { duration: Theme.animFast }
                    }
                }

                MouseArea {
                    id: dotArea
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: HyprlandService.switchWorkspace(dotSlot.modelData)
                }
            }
        }
    }
}
