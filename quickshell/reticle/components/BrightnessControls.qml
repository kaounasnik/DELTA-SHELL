import QtQuick
import QtQuick.Layouts
import "../core"
import "../services"

Item {
    id: controls

    property int controlWidth: Theme.islandExpandedWidth - 24
    property bool showEmptyFallback: true

    property int _activeDragCount: 0
    readonly property bool dragging: _activeDragCount > 0 || kbdSlider.dragging
    readonly property int displayCount: PowerService.displays.length
    readonly property bool showKbdRow: PowerService.hasKeyboardBacklight

    implicitWidth: controlWidth
    implicitHeight: controlsCol.implicitHeight

    ColumnLayout {
        id: controlsCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: 8

        // Display brightness thick-capsule sliders (pastel-orange sun vector glyph)
        Repeater {
            model: PowerService.displays

            delegate: ColumnLayout {
                id: dispRow

                required property var modelData
                readonly property bool showLabel: controls.displayCount > 1
                readonly property int currentPct: PowerService.displayValues[modelData.id] !== undefined
                    ? PowerService.displayValues[modelData.id]
                    : 50

                Layout.fillWidth: true
                spacing: 4

                Text {
                    visible: dispRow.showLabel
                    Layout.leftMargin: 6
                    text: dispRow.modelData.label
                    color: Qt.rgba(1, 1, 1, 0.62)
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }

                AppleCapsuleSlider {
                    id: dispSlider
                    Layout.fillWidth: true
                    Layout.preferredHeight: 32
                    iconKind: "sun"
                    iconColor: Theme.brightnessSunIcon
                    value: dispRow.currentPct / 100.0
                    valueText: dispRow.currentPct + "%"
                    stepSize: 0.05

                    onDraggingChanged: {
                        if (dragging) {
                            controls._activeDragCount += 1;
                        } else {
                            controls._activeDragCount = Math.max(0, controls._activeDragCount - 1);
                        }
                    }

                    Component.onDestruction: {
                        if (dragging) {
                            controls._activeDragCount = Math.max(0, controls._activeDragCount - 1);
                        }
                    }

                    onMoved: newValue => {
                        PowerService.setDisplayBrightness(
                            dispRow.modelData.id,
                            Math.round(newValue * 100)
                        );
                    }
                }
            }
        }

        // Quiet frosted fallback when no display backlight is detected
        Rectangle {
            visible: controls.showEmptyFallback && controls.displayCount === 0
            Layout.fillWidth: true
            Layout.preferredHeight: 32
            radius: 16
            color: Qt.rgba(1, 1, 1, 0.08)

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 8
                anchors.rightMargin: 12
                spacing: 8

                SunBrightnessIcon {
                    Layout.preferredWidth: 18
                    Layout.preferredHeight: 18
                    Layout.alignment: Qt.AlignVCenter
                    accentColor: Qt.rgba(1, 1, 1, 0.42)
                }

                Text {
                    Layout.fillWidth: true
                    text: PowerService.refreshingBrightness
                        ? "Detecting displays..."
                        : "No controllable displays"
                    color: Qt.rgba(1, 1, 1, 0.48)
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    textFormat: Text.PlainText
                }
            }
        }

        // Keyboard backlight thick-capsule slider (pastel-blue vector glyph + live Fn + Space sync)
        AppleCapsuleSlider {
            id: kbdSlider
            visible: controls.showKbdRow
            Layout.fillWidth: true
            Layout.preferredHeight: 32
            iconKind: "keyboard"
            iconColor: Theme.kbdBacklightIcon
            value: PowerService.keyboardBrightness / 100.0
            valueText: PowerService.keyboardBrightness + "%"
            stepSize: (PowerService.keyboardMaxValue > 0 && PowerService.keyboardMaxValue <= 10)
                ? (1.0 / PowerService.keyboardMaxValue)
                : 0.1
            onMoved: newValue => {
                PowerService.setKeyboardBrightness(Math.round(newValue * 100));
            }
        }
    }
}
