import QtQuick
import QtQuick.Shapes
import "../core"

Item {
    id: root

    // 5-stage battery icon (0 = unavailable/empty outline, 1..5 = filled segments, NO numeric %)
    property int stage: 0
    property bool charging: false
    property real bodyWidth: 20
    property real bodyHeight: 11

    readonly property int clampedStage: Math.max(0, Math.min(5, stage))
    readonly property color fillColor: {
        if (clampedStage <= 0) return Theme.textMuted;
        if (clampedStage === 1) return Theme.critical;
        if (clampedStage === 2) return Theme.amber;
        return Theme.positive;
    }
    readonly property color borderColor: {
        if (clampedStage <= 0) return Qt.rgba(1, 1, 1, Theme.isLight ? 0.35 : 0.42);
        if (clampedStage === 1) return Theme.critical;
        if (clampedStage === 2) return Theme.amber;
        return Qt.rgba(1, 1, 1, Theme.isLight ? 0.45 : 0.62);
    }

    readonly property real capW: Math.max(1.8, bodyWidth * 0.10)
    readonly property real capH: bodyHeight * 0.44
    readonly property real strokeW: Math.max(1.1, bodyHeight * 0.10)

    implicitWidth: Math.ceil(bodyWidth + capW + 2)
    implicitHeight: Math.ceil(bodyHeight + 2)

    Rectangle {
        id: shell
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        width: root.bodyWidth
        height: root.bodyHeight
        radius: Math.max(2.5, root.bodyHeight * 0.25)
        color: "transparent"
        border.width: root.strokeW
        border.color: root.borderColor
        antialiasing: true

        Row {
            anchors.fill: parent
            anchors.margins: Math.max(1.8, root.strokeW + 0.8)
            spacing: Math.max(1, Math.round(root.bodyWidth * 0.055))

            Repeater {
                model: 5

                delegate: Rectangle {
                    required property int index
                    readonly property bool activeCell: root.clampedStage >= (index + 1)
                    readonly property real cellW: Math.max(
                        1.5,
                        (shell.width - (Math.max(1.8, root.strokeW + 0.8) * 2) - (Math.max(1, Math.round(root.bodyWidth * 0.055)) * 4)) / 5.0
                    )

                    width: cellW
                    height: Math.max(2, shell.height - Math.max(1.8, root.strokeW + 0.8) * 2)
                    radius: Math.max(0.8, Math.min(cellW, height) * 0.30)
                    color: activeCell ? root.fillColor : Qt.rgba(1, 1, 1, Theme.isLight ? 0.08 : 0.10)
                    antialiasing: true
                }
            }
        }
    }

    Rectangle {
        anchors.left: shell.right
        anchors.leftMargin: 1
        anchors.verticalCenter: shell.verticalCenter
        width: root.capW
        height: root.capH
        radius: width / 2
        color: root.borderColor
        antialiasing: true
    }

    // Subtle charging bolt indicator dot when docked/charging
    Rectangle {
        visible: root.charging
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: -1
        anchors.rightMargin: -1
        width: Math.max(5, Math.round(root.bodyHeight * 0.42))
        height: width
        radius: width / 2
        color: Theme.positive
        border.width: 1
        border.color: Theme.bgPill
        antialiasing: true
    }
}
