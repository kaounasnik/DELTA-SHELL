import QtQuick
import QtQuick.Layouts
import "../../core"

Rectangle {
    id: pillBtn

    property string label: ""
    property bool primary: false
    property bool destructive: false
    signal triggered()

    Layout.preferredWidth: btnTxt.implicitWidth + 20
    Layout.preferredHeight: 28
    implicitWidth: btnTxt.implicitWidth + 20
    implicitHeight: 28
    width: implicitWidth
    height: implicitHeight
    radius: 14
    scale: btnArea.pressed ? 0.95 : 1.0
    color: {
        if (primary) {
            if (btnArea.pressed) return Qt.darker(Theme.toggleActiveBlue, 1.10);
            return btnArea.containsMouse ? Qt.lighter(Theme.toggleActiveBlue, 1.08) : Theme.toggleActiveBlue;
        }
        if (destructive) {
            if (btnArea.pressed) return Theme.accentSurface(Theme.critical, 0.34);
            return btnArea.containsMouse ? Theme.accentSurface(Theme.critical, 0.22) : Qt.rgba(1, 1, 1, 0.08);
        }
        if (btnArea.pressed) return Qt.rgba(1, 1, 1, 0.16);
        return btnArea.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.08);
    }
    antialiasing: true

    Behavior on color {
        ColorAnimation { duration: Theme.scaledDuration(120); easing.type: Easing.OutCubic }
    }
    Behavior on scale {
        NumberAnimation { duration: Theme.scaledDuration(90); easing.type: Easing.OutCubic }
    }

    Text {
        id: btnTxt
        anchors.centerIn: parent
        text: pillBtn.label
        color: {
            if (pillBtn.primary) return "#FFFFFF";
            if (pillBtn.destructive) return btnArea.containsMouse ? Theme.critical : Qt.rgba(1, 1, 1, 0.72);
            return btnArea.containsMouse ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.80);
        }
        font.family: Theme.fontFamily
        font.pixelSize: 11
        font.weight: pillBtn.primary ? Font.DemiBold : Font.Medium
        textFormat: Text.PlainText
    }

    MouseArea {
        id: btnArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: pillBtn.triggered()
    }
}
