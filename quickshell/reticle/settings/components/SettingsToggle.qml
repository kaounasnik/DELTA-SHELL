import QtQuick
import "../../core"

Item {
    id: toggle

    property bool checked: false
    signal toggled(bool checked)

    implicitWidth: 40
    implicitHeight: 22
    width: 40
    height: 22
    opacity: enabled ? 1.0 : 0.42

    // Authentic Apple HIG capsule track (standardized Theme.toggleActiveBlue #0A84FF)
    Rectangle {
        id: track
        anchors.fill: parent
        radius: height / 2
        color: toggle.checked
            ? (mouseArea.pressed ? Qt.darker(Theme.toggleActiveBlue, 1.08) : Theme.toggleActiveBlue)
            : (mouseArea.containsMouse ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(1, 1, 1, 0.15))
        antialiasing: true

        Behavior on color {
            ColorAnimation {
                duration: Theme.scaledDuration(160)
                easing.type: Easing.OutCubic
            }
        }

        // Concentric knob: track radius 11 = knob radius 9 + padding 2
        Rectangle {
            id: knob
            readonly property real pad: 2
            readonly property real targetW: mouseArea.pressed ? 21 : 18

            height: 18
            width: targetW
            radius: 9
            y: pad
            x: toggle.checked ? (track.width - width - pad) : pad
            color: "#FFFFFF"
            antialiasing: true

            Behavior on x {
                NumberAnimation {
                    duration: Theme.scaledDuration(170)
                    easing.type: Easing.OutCubic
                }
            }

            Behavior on width {
                NumberAnimation {
                    duration: Theme.scaledDuration(110)
                    easing.type: Easing.OutCubic
                }
            }
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        anchors.margins: -4
        enabled: toggle.enabled
        hoverEnabled: true
        cursorShape: toggle.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: {
            const next = !toggle.checked;
            toggle.toggled(next);
        }
    }
}
