import QtQuick
import "../../core"

Rectangle {
    id: seg

    // Array of { value: string, label: string }
    property var options: []
    property string currentValue: ""
    property int segmentMinWidth: 62

    signal selected(string value)

    readonly property int selectedIndex: {
        for (let i = 0; i < options.length; ++i) {
            if (String(options[i].value) === String(currentValue)) {
                return i;
            }
        }
        return 0;
    }

    readonly property int count: Math.max(1, options.length)
    readonly property real pad: 2
    readonly property real segW: Math.max(segmentMinWidth, (implicitWidth - pad * 2) / count)

    implicitWidth: count * segmentMinWidth + pad * 2
    implicitHeight: 28
    width: implicitWidth
    height: 28
    radius: 8
    color: Qt.rgba(1, 1, 1, 0.08)
    border.width: 1
    border.color: Qt.rgba(1, 1, 1, 0.07)
    antialiasing: true
    opacity: enabled ? 1.0 : 0.45

    Behavior on opacity {
        NumberAnimation { duration: Theme.scaledDuration(160); easing.type: Easing.OutCubic }
    }

    // Concentric sliding thumb (outer radius 8 = inner radius 6 + pad 2)
    Rectangle {
        id: thumb
        y: seg.pad
        height: seg.height - seg.pad * 2
        width: (seg.width - seg.pad * 2) / seg.count
        x: seg.pad + seg.selectedIndex * width
        radius: 6
        color: Qt.rgba(1, 1, 1, 0.18)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.10)
        antialiasing: true

        Behavior on x {
            NumberAnimation {
                duration: Theme.scaledDuration(180)
                easing.type: Easing.OutCubic
            }
        }
    }

    Row {
        anchors.fill: parent
        anchors.margins: seg.pad

        Repeater {
            model: seg.options

            delegate: Item {
                id: optBtn
                required property var modelData
                required property int index
                readonly property bool active: index === seg.selectedIndex

                width: (seg.width - seg.pad * 2) / seg.count
                height: seg.height - seg.pad * 2

                Text {
                    anchors.centerIn: parent
                    text: String(optBtn.modelData.label || optBtn.modelData.value)
                    color: optBtn.active
                        ? "#FFFFFF"
                        : (optArea.containsMouse ? Qt.rgba(1, 1, 1, 0.85) : Qt.rgba(1, 1, 1, 0.56))
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.weight: optBtn.active ? Font.DemiBold : Font.Medium
                    textFormat: Text.PlainText
                }

                MouseArea {
                    id: optArea
                    anchors.fill: parent
                    enabled: seg.enabled
                    hoverEnabled: seg.enabled
                    cursorShape: seg.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: {
                        const val = String(optBtn.modelData.value);
                        if (val !== String(seg.currentValue)) {
                            seg.selected(val);
                        }
                    }
                }
            }
        }
    }
}
