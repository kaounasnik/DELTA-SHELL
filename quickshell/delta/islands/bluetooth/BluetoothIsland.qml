import QtQuick
import QtQuick.Layouts
import "../../core"
import "../../components"
import "../../services"

Item {
    id: btIsland

    // Standard Delta Island Contract
    property string stage: "minimal"
    property bool detached: false
    property var windowRef: null

    readonly property color accent: Theme.connectivity
    readonly property bool isOn: BluetoothService.enabled
    readonly property int connCount: BluetoothService.connectedCount

    readonly property int expandedListH: {
        if (!BluetoothService.hasAdapter || !isOn) {
            return 48;
        }
        const count = BluetoothService.availableDevices.length;
        if (count === 0) {
            return 48;
        }
        return Math.min(194, count * 40 + 6);
    }

    // Header(32) + divider(1) + list + margins(20) + spacing(18)
    readonly property int expandedTargetH: 72 + expandedListH

    implicitWidth: {
        if (stage === "expanded") return Theme.islandExpandedWidth;
        if (stage === "extended") return Theme.islandExtendedWidth;
        return Theme.islandMinimalSize;
    }

    implicitHeight: {
        if (stage === "expanded") return expandedTargetH;
        if (stage === "extended") return Theme.islandExtendedHeight;
        return Theme.islandMinimalSize;
    }

    onStageChanged: {
        if (stage !== "expanded" && BluetoothService.discovering) {
            BluetoothService.setDiscovering(false);
        }
    }

    Component.onDestruction: {
        if (BluetoothService.discovering) {
            BluetoothService.setDiscovering(false);
        }
    }

    // =========================================================================
    // STAGE 1: MINIMAL (32x32 Crisp 17px Bluetooth Logo + Connected Cue)
    // =========================================================================
    Item {
        id: minimalView
        visible: btIsland.stage === "minimal"
        anchors.centerIn: parent
        width: Theme.islandMinimalSize
        height: Theme.islandMinimalSize

        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: (btIsland.isOn && btIsland.connCount > 0)
                ? Theme.accentSurface(btIsland.accent, 0.16)
                : "transparent"
            border.width: (btIsland.isOn && btIsland.connCount > 0) ? 1.5 : 0
            border.color: Theme.accentSurface(btIsland.accent, 0.65)
            antialiasing: true
        }

        IconGlyph {
            anchors.centerIn: parent
            glyph: "\uf294"
            color: btIsland.isOn ? btIsland.accent : Theme.tileOffIcon
            size: 17
        }

        // Tiny subtle #0A84FF dot when 1+ devices are connected
        Rectangle {
            visible: btIsland.isOn && btIsland.connCount > 0
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.rightMargin: 2
            anchors.bottomMargin: 2
            width: 6
            height: 6
            radius: 3
            color: btIsland.accent
            border.width: 1
            border.color: Theme.bgPill
            antialiasing: true
        }
    }

    // =========================================================================
    // STAGE 2: EXTENDED (Hover — 260x110, Status + Connected Devices & Battery)
    // =========================================================================
    ColumnLayout {
        id: extendedView
        visible: btIsland.stage === "extended"
        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        anchors.topMargin: 12
        anchors.bottomMargin: 12
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            IconGlyph {
                Layout.preferredWidth: 18
                Layout.alignment: Qt.AlignVCenter
                glyph: "\uf294"
                color: btIsland.isOn ? btIsland.accent : Theme.textMuted
                size: 16
            }

            Text {
                Layout.fillWidth: true
                text: {
                    if (!BluetoothService.hasAdapter) return "No Adapter";
                    if (!btIsland.isOn) return "Bluetooth Off";
                    return btIsland.connCount > 0
                        ? ("Bluetooth · " + btIsland.connCount)
                        : "Bluetooth";
                }
                color: btIsland.isOn ? Theme.textPrimary : Theme.textMuted
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSm
                font.weight: Font.DemiBold
                elide: Text.ElideRight
                textFormat: Text.PlainText
            }

            // Quick Bluetooth power toggle
            Rectangle {
                visible: BluetoothService.hasAdapter
                Layout.preferredWidth: 38
                Layout.preferredHeight: 20
                radius: 10
                color: btIsland.isOn
                    ? Theme.accentSurface(btIsland.accent, 0.28)
                    : Theme.tileOffBg
                border.width: 1
                border.color: btIsland.isOn
                    ? Theme.accentSurface(btIsland.accent, 0.65)
                    : Theme.borderHairline
                antialiasing: true

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    x: btIsland.isOn ? (parent.width - width - 3) : 3
                    width: 14
                    height: 14
                    radius: 7
                    color: btIsland.isOn ? btIsland.accent : Theme.textMuted
                    antialiasing: true

                    Behavior on x {
                        NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    acceptedButtons: Qt.LeftButton
                    onClicked: BluetoothService.setEnabled(!btIsland.isOn)
                }
            }
        }

        // Connected devices list (with battery % + quick disconnect)
        ListView {
            visible: btIsland.isOn && btIsland.connCount > 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 4
            boundsBehavior: Flickable.StopAtBounds
            model: BluetoothService.connectedDevices

            delegate: RowLayout {
                id: extDevRow
                required property var modelData
                readonly property int batPct: BluetoothService.batteryPercent(modelData)

                width: ListView.view ? ListView.view.width : 230
                height: 24
                spacing: 6

                Rectangle {
                    Layout.preferredWidth: 6
                    Layout.preferredHeight: 6
                    radius: 3
                    color: btIsland.accent
                    antialiasing: true
                }

                Text {
                    Layout.fillWidth: true
                    text: BluetoothService.deviceLabel(extDevRow.modelData)
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontXs
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }

                Text {
                    visible: extDevRow.batPct >= 0
                    text: extDevRow.batPct + "%"
                    color: extDevRow.batPct <= 20 ? Theme.critical : Theme.positive
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.weight: Font.Medium
                    textFormat: Text.PlainText
                }

                Rectangle {
                    Layout.preferredWidth: 20
                    Layout.preferredHeight: 20
                    radius: 10
                    color: discArea.containsMouse ? Theme.accentSurface(Theme.critical, 0.24) : Theme.tileOffBg

                    IconGlyph {
                        anchors.centerIn: parent
                        glyph: "\uf00d"
                        color: discArea.containsMouse ? Theme.critical : Theme.textMuted
                        size: 9
                    }

                    MouseArea {
                        id: discArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: BluetoothService.toggleConnect(extDevRow.modelData)
                    }
                }
            }
        }

        Text {
            visible: !btIsland.isOn || btIsland.connCount === 0
            Layout.fillWidth: true
            text: {
                if (!BluetoothService.hasAdapter) return "No Bluetooth hardware found";
                return btIsland.isOn ? "No devices connected" : "Bluetooth is turned off";
            }
            color: Theme.textMuted
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontXs
            elide: Text.ElideRight
            textFormat: Text.PlainText
        }
    }

    // =========================================================================
    // STAGE 3: EXPANDED / DETACHED (Power + Discoverable + Scan + Device List)
    // =========================================================================
    ColumnLayout {
        id: expandedView
        visible: btIsland.stage === "expanded"
        anchors.fill: parent
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        anchors.topMargin: 8
        anchors.bottomMargin: 10
        spacing: 8

        // Top control row: Power + Discoverable + Scan
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 32
            spacing: 6

            // Bluetooth Power toggle
            Rectangle {
                Layout.preferredWidth: 68
                Layout.preferredHeight: 28
                radius: 14
                color: btIsland.isOn
                    ? Theme.accentSurface(btIsland.accent, 0.22)
                    : Theme.tileOffBg
                border.width: 1
                border.color: btIsland.isOn
                    ? Theme.accentSurface(btIsland.accent, 0.62)
                    : Theme.borderHairline
                antialiasing: true

                RowLayout {
                    anchors.centerIn: parent
                    spacing: 5

                    IconGlyph {
                        glyph: "\uf294"
                        color: btIsland.isOn ? btIsland.accent : Theme.textMuted
                        size: Theme.fontXs
                    }

                    Text {
                        text: btIsland.isOn ? "On" : "Off"
                        color: btIsland.isOn ? Theme.textPrimary : Theme.textMuted
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontXs
                        font.weight: Font.Medium
                        textFormat: Text.PlainText
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    enabled: BluetoothService.hasAdapter
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: BluetoothService.setEnabled(!btIsland.isOn)
                }
            }

            // Discoverable toggle pill (lit in #0A84FF when discoverable)
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 28
                radius: 14
                opacity: btIsland.isOn ? 1.0 : 0.4
                color: BluetoothService.discoverable
                    ? Theme.accentSurface(btIsland.accent, 0.24)
                    : (discovArea.containsMouse ? Qt.rgba(1, 1, 1, 0.10) : Theme.tileOffBg)
                border.width: 1
                border.color: BluetoothService.discoverable
                    ? btIsland.accent
                    : Theme.borderHairline
                antialiasing: true

                Behavior on color {
                    ColorAnimation { duration: Theme.animFast }
                }

                RowLayout {
                    anchors.centerIn: parent
                    spacing: 5

                    IconGlyph {
                        glyph: "\uf06e"
                        color: BluetoothService.discoverable ? btIsland.accent : Theme.textMuted
                        size: Theme.fontXs
                    }

                    Text {
                        text: "Discoverable"
                        color: BluetoothService.discoverable ? btIsland.accent : Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontXs
                        font.weight: BluetoothService.discoverable ? Font.DemiBold : Font.Normal
                        textFormat: Text.PlainText
                    }
                }

                MouseArea {
                    id: discovArea
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: BluetoothService.hasAdapter && btIsland.isOn
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: BluetoothService.setDiscoverable(!BluetoothService.discoverable)
                }
            }

            // Scan toggle button
            Rectangle {
                Layout.preferredWidth: 74
                Layout.preferredHeight: 28
                radius: 14
                opacity: btIsland.isOn ? 1.0 : 0.4
                color: BluetoothService.discovering
                    ? Theme.accentSurface(btIsland.accent, 0.22)
                    : (scanArea.containsMouse ? Qt.rgba(1, 1, 1, 0.10) : Theme.tileOffBg)
                border.width: 1
                border.color: BluetoothService.discovering
                    ? Theme.accentSurface(btIsland.accent, 0.65)
                    : Theme.borderHairline
                antialiasing: true

                RowLayout {
                    anchors.centerIn: parent
                    spacing: 5

                    IconGlyph {
                        glyph: "\uf021"
                        color: BluetoothService.discovering ? btIsland.accent : Theme.textMuted
                        size: Theme.fontXs

                        RotationAnimator on rotation {
                            running: BluetoothService.discovering && btIsland.stage === "expanded"
                            from: 0
                            to: 360
                            duration: 1100
                            loops: Animation.Infinite
                        }
                    }

                    Text {
                        text: BluetoothService.discovering ? "Stop" : "Scan"
                        color: BluetoothService.discovering ? btIsland.accent : Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontXs
                        textFormat: Text.PlainText
                    }
                }

                MouseArea {
                    id: scanArea
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: BluetoothService.hasAdapter && btIsland.isOn
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: BluetoothService.setDiscovering(!BluetoothService.discovering)
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Theme.borderHairline
        }

        // Scrollable paired & discovered devices list
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: btIsland.expandedListH
            clip: true

            ListView {
                id: btListView
                visible: BluetoothService.hasAdapter && btIsland.isOn && BluetoothService.availableDevices.length > 0
                anchors.fill: parent
                anchors.rightMargin: contentHeight > height + 1 ? 6 : 0
                clip: true
                spacing: 4
                boundsBehavior: Flickable.StopAtBounds
                model: BluetoothService.availableDevices

                delegate: Rectangle {
                    id: devCard

                    required property var modelData
                    readonly property bool isConn: modelData.connected === true
                    readonly property bool isPaired: modelData.paired === true || modelData.bonded === true
                    readonly property bool isPairing: modelData.pairing === true
                    readonly property int batPct: BluetoothService.batteryPercent(modelData)

                    width: btListView.width
                    height: 36
                    radius: 10
                    color: isConn
                        ? Theme.accentSurface(btIsland.accent, 0.16)
                        : (devArea.containsMouse ? Qt.rgba(1, 1, 1, 0.07) : "transparent")
                    border.width: isConn ? 1 : 0
                    border.color: Theme.accentSurface(btIsland.accent, 0.45)
                    antialiasing: true

                    MouseArea {
                        id: devArea
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (devCard.isPaired || devCard.isConn) {
                                BluetoothService.toggleConnect(devCard.modelData);
                            } else {
                                BluetoothService.pairDevice(devCard.modelData);
                            }
                        }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 7

                        Rectangle {
                            Layout.preferredWidth: 7
                            Layout.preferredHeight: 7
                            radius: 3.5
                            color: devCard.isConn
                                ? btIsland.accent
                                : (devCard.isPaired ? Theme.textMuted : "transparent")
                            border.width: (!devCard.isConn && !devCard.isPaired) ? 1 : 0
                            border.color: Theme.textMuted
                            antialiasing: true
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0

                            Text {
                                Layout.fillWidth: true
                                text: BluetoothService.deviceLabel(devCard.modelData)
                                color: Theme.textPrimary
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontXs
                                font.weight: devCard.isConn ? Font.DemiBold : Font.Normal
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                            }

                            Text {
                                Layout.fillWidth: true
                                text: {
                                    if (devCard.isPairing) return "Pairing...";
                                    if (devCard.isConn) {
                                        return devCard.batPct >= 0
                                            ? ("Connected · " + devCard.batPct + "%")
                                            : "Connected";
                                    }
                                    return devCard.isPaired ? "Paired" : "Available";
                                }
                                color: devCard.isConn ? btIsland.accent : Theme.textMuted
                                font.family: Theme.fontFamily
                                font.pixelSize: 9
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                            }
                        }

                        // Subtle Forget action strictly for paired/bonded devices
                        Rectangle {
                            visible: devCard.isPaired
                            Layout.preferredWidth: 20
                            Layout.preferredHeight: 20
                            radius: 10
                            color: btForgetArea.containsMouse
                                ? Theme.accentSurface(Theme.critical, 0.22)
                                : "transparent"

                            IconGlyph {
                                anchors.centerIn: parent
                                glyph: "\uf1f8"
                                color: btForgetArea.containsMouse ? Theme.critical : Theme.textMuted
                                size: 9
                            }

                            MouseArea {
                                id: btForgetArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: BluetoothService.forgetDevice(devCard.modelData)
                            }
                        }

                        // Primary Connect / Disconnect / Pair action chip
                        Rectangle {
                            Layout.preferredWidth: btActionText.implicitWidth + 12
                            Layout.preferredHeight: 22
                            radius: 11
                            color: devCard.isConn
                                ? Theme.accentSurface(btIsland.accent, 0.24)
                                : Theme.tileOffBg
                            border.width: 1
                            border.color: devCard.isConn
                                ? Theme.accentSurface(btIsland.accent, 0.65)
                                : Theme.borderHairline
                            antialiasing: true

                            Text {
                                id: btActionText
                                anchors.centerIn: parent
                                text: {
                                    if (devCard.isPairing) return "...";
                                    if (devCard.isConn) return "Disconnect";
                                    return devCard.isPaired ? "Connect" : "Pair";
                                }
                                color: devCard.isConn ? btIsland.accent : Theme.textPrimary
                                font.family: Theme.fontFamily
                                font.pixelSize: 9
                                font.weight: Font.Medium
                                textFormat: Text.PlainText
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (devCard.isPaired || devCard.isConn) {
                                        BluetoothService.toggleConnect(devCard.modelData);
                                    } else {
                                        BluetoothService.pairDevice(devCard.modelData);
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Pure-QML scroll thumb
            Rectangle {
                visible: btListView.visible && btListView.contentHeight > btListView.height + 1
                anchors.right: parent.right
                width: 2
                radius: 1
                y: Math.round(btListView.visibleArea.yPosition * parent.height)
                height: Math.max(20, Math.round(btListView.visibleArea.heightRatio * parent.height))
                color: Qt.rgba(1, 1, 1, 0.26)
            }

            // Empty / Disabled fallback
            Text {
                anchors.centerIn: parent
                visible: !btListView.visible
                text: {
                    if (!BluetoothService.hasAdapter) return "No Bluetooth adapter detected";
                    if (!btIsland.isOn) return "Bluetooth is turned off";
                    return BluetoothService.discovering ? "Scanning for devices..." : "No devices found — tap Scan";
                }
                color: Theme.textMuted
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontXs
                textFormat: Text.PlainText
            }
        }
    }
}
