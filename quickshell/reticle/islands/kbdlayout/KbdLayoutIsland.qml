import QtQuick
import "../../core"
import "../../services"

Item {
    id: kbdIsland

    // Minimal-only Reticle Island contract (hasExtended: false, hasExpanded: false)
    property string stage: "minimal"
    property bool detached: false
    property var windowRef: null

    readonly property string layoutCode: HyprlandService.activeLayoutCode
    readonly property color accent: Theme.mutedGrey

    implicitWidth: Theme.islandMinimalSize
    implicitHeight: Theme.islandMinimalSize

    function onMinimalClick() {
        HyprlandService.cycleKeyboardLayout();
    }

    // Sleek macOS-style minimal keycap pill displaying the active 2-letter layout code
    Rectangle {
        id: keycapWell
        anchors.centerIn: parent
        width: 26
        height: 22
        radius: 6
        color: Qt.rgba(1, 1, 1, 0.10)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.14)
        antialiasing: true

        Text {
            anchors.centerIn: parent
            text: kbdIsland.layoutCode
            color: "#E5E5EA"
            font.family: Theme.fontFamily
            font.pixelSize: 11
            font.weight: Font.DemiBold
            font.letterSpacing: 0.4
            textFormat: Text.PlainText
        }
    }

    // Direct click handler only when rendered outside DockedIslandSlot
    MouseArea {
        anchors.fill: parent
        enabled: kbdIsland.detached
        acceptedButtons: Qt.LeftButton
        cursorShape: Qt.PointingHandCursor
        onClicked: kbdIsland.onMinimalClick()
    }
}
