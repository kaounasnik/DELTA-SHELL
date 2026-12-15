import QtQuick
import QtQuick.Layouts
import "../../core"
import "../../components"
import "../../services"
import "../components"

ColumnLayout {
    id: page

    property Item overlayHost: null

    Layout.fillWidth: true
    spacing: 20

    // External Blueman Manager Bridge Card
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: bridgeCol.implicitHeight + 36
        radius: 14
        color: Qt.rgba(1, 1, 1, 0.045)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.08)
        antialiasing: true

        RowLayout {
            id: bridgeCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: 20
            anchors.rightMargin: 20
            spacing: 16

            SettingsCategoryIcon {
                kind: "bluetooth"
                badgeSize: 44
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4

                Text {
                    text: "Blueman Manager Opened"
                    color: "#FFFFFF"
                    font.family: Theme.fontFamily
                    font.pixelSize: 16
                    font.weight: Font.DemiBold
                    textFormat: Text.PlainText
                }

                Text {
                    Layout.fillWidth: true
                    text: "Bluetooth pairing, audio profiles, and device trust are managed natively in Blueman."
                    color: Qt.rgba(1, 1, 1, 0.58)
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    wrapMode: Text.WordWrap
                    textFormat: Text.PlainText
                }
            }

            Rectangle {
                Layout.preferredWidth: openBmTxt.implicitWidth + 28
                Layout.preferredHeight: 34
                radius: 9
                color: openBmArea.pressed
                    ? Qt.darker(Theme.toggleActiveBlue, 1.1)
                    : (openBmArea.containsMouse ? Qt.lighter(Theme.toggleActiveBlue, 1.08) : Theme.toggleActiveBlue)
                antialiasing: true

                Behavior on color {
                    ColorAnimation { duration: Theme.scaledDuration(140); easing.type: Easing.OutCubic }
                }

                Text {
                    id: openBmTxt
                    anchors.centerIn: parent
                    text: "Open Blueman ↗"
                    color: "#FFFFFF"
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    textFormat: Text.PlainText
                }

                MouseArea {
                    id: openBmArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: SettingsService.openBlueman()
                }
            }
        }
    }

    // Live Bluetooth Radio Status
    SettingsGroup {
        title: "Adapter"

        SettingsRow {
            title: "Bluetooth"
            settingKey: "bluetooth-power"
            subtitle: BluetoothService.hasAdapter
                ? (BluetoothService.adapterName + (BluetoothService.enabled
                    ? (" · " + BluetoothService.connectedCount + " connected")
                    : " · Powered off"))
                : "No Bluetooth adapter detected"

            SettingsToggle {
                checked: BluetoothService.enabled
                enabled: BluetoothService.hasAdapter
                onToggled: next => BluetoothService.setEnabled(next)
            }
        }
    }

    // Currently Connected Devices Snapshot
    SettingsGroup {
        title: "Connected Devices"
        visible: BluetoothService.enabled

        SettingsRow {
            visible: BluetoothService.connectedDevices.length === 0
            title: "No devices connected"
            subtitle: "Use Blueman Manager to pair or connect Bluetooth devices"
            showDivider: false
        }

        Repeater {
            model: BluetoothService.connectedDevices

            delegate: SettingsRow {
                required property var modelData
                required property int index
                readonly property string devType: BluetoothService.classifyDevice(modelData)
                readonly property int batPct: BluetoothService.deviceBatteryPercent(modelData)

                title: BluetoothService.deviceLabel(modelData)
                subtitle: BluetoothService.deviceTypeLabel(devType)
                valueText: batPct >= 0 ? (batPct + "%") : "Connected"
                valueColor: batPct >= 0
                    ? (batPct <= 20 ? Theme.critical : Theme.positive)
                    : Theme.toggleActiveBlue
                isLastInGroup: index === BluetoothService.connectedDevices.length - 1

                leading: [
                    BluetoothDeviceIcon {
                        deviceType: devType
                        iconSize: 18
                        iconColor: "#D1D1D6"
                    }
                ]
            }
        }
    }
}
