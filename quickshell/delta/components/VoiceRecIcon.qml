import QtQuick
import "../core"

Item {
    id: root

    property color iconColor: Theme.critical
    property real iconSize: 20

    readonly property real u: iconSize / 24.0
    readonly property var barHeights: [0.34, 0.72, 1.0, 0.62, 0.30]

    implicitWidth: iconSize
    implicitHeight: iconSize
    width: iconSize
    height: iconSize

    // SF-Symbol style Voice Memos vertical waveform silhouette
    Row {
        id: iconRow
        anchors.centerIn: parent
        height: root.iconSize
        spacing: Math.max(1.6, 2.2 * root.u)

        Repeater {
            model: root.barHeights

            delegate: Rectangle {
                required property real modelData
                y: Math.round((iconRow.height - height) * 0.5)
                width: Math.max(2.0, 2.3 * root.u)
                height: Math.max(4.0, Math.round(root.iconSize * 0.78 * modelData))
                radius: width * 0.5
                color: root.iconColor
                antialiasing: true
            }
        }
    }
}
