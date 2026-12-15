import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import "../../core"
import "../../components"
import "../../services"

Item {
    id: btDevIsland

    // Standard Reticle Island Contract
    property string stage: "minimal"
    property bool detached: false
    property var windowRef: null

    readonly property color accent: Theme.btDeviceGrey
    readonly property color greyPrimary: "#D1D1D6"
    readonly property color greySecondary: "#AEAEB2"
    readonly property bool btEnabled: BluetoothService.enabled
    readonly property var connectedList: BluetoothService.connectedDevices
    readonly property var knownList: BluetoothService.knownDevices
    readonly property int connCount: connectedList.length
    readonly property var primaryDevice: connCount > 0 ? connectedList[0] : null
    readonly property string primaryType: primaryDevice ? BluetoothService.classifyDevice(primaryDevice) : "generic"

    // Dedicated Apple Dynamic Island Hot Connect Mode
    readonly property bool isHotConnectMode: !detached
        && stage === "extended"
        && ShellState.hotIslandId === "btdevices"
        && BluetoothService.lastConnectedDevice !== null

    readonly property var hotDevice: BluetoothService.lastConnectedDevice
    readonly property string hotDeviceType: hotDevice ? BluetoothService.classifyDevice(hotDevice) : "generic"
    readonly property int hotDeviceBat: hotDevice ? BluetoothService.deviceBatteryPercent(hotDevice) : -1

    // Expanded stage device selection & inline forget confirmation state
    property string selectedAddress: ""
    property bool confirmingForget: false

    readonly property var selectedDevice: {
        const list = knownList || [];
        if (selectedAddress.length > 0) {
            for (let i = 0; i < list.length; ++i) {
                if (deviceKey(list[i]) === selectedAddress) {
                    return list[i];
                }
            }
        }
        if (connCount > 0) {
            return connectedList[0];
        }
        return list.length > 0 ? list[0] : null;
    }

    readonly property string selectedType: selectedDevice ? BluetoothService.classifyDevice(selectedDevice) : "generic"
    readonly property bool selectedConnected: selectedDevice !== null && selectedDevice.connected === true
    readonly property bool selectedPaired: selectedDevice !== null && (selectedDevice.paired === true || selectedDevice.bonded === true)
    readonly property bool selectedTrusted: selectedDevice !== null && selectedDevice.trusted === true
    readonly property int selectedBat: selectedDevice ? BluetoothService.deviceBatteryPercent(selectedDevice) : -1
    readonly property bool selectedIsAudio: selectedDevice !== null && BluetoothService.isAudioDeviceType(selectedType)
    readonly property var matchedAudioSink: (selectedConnected && selectedIsAudio) ? findMatchingAudioSink(selectedDevice) : null
    readonly property bool matchedSinkIsDefault: matchedAudioSink !== null && AudioService.isDefaultOutput(matchedAudioSink)
    readonly property bool showAudioAction: selectedConnected && selectedIsAudio && matchedAudioSink !== null
    readonly property bool showSelectorStrip: btEnabled && knownList.length > 1

    readonly property int extendedTargetH: {
        if (!btEnabled || connCount === 0) {
            return 84;
        }
        const baseH = 94;
        if (connCount === 1) {
            return baseH;
        }
        const extraRows = Math.min(2, connCount - 1);
        return baseH + 17 + extraRows * 26 + Math.max(0, extraRows - 1) * 4;
    }

    readonly property int expandedTargetH: {
        if (!BluetoothService.hasAdapter || !btEnabled || selectedDevice === null) {
            return 118;
        }
        return 227 + (showSelectorStrip ? 44 : 0) + (showAudioAction ? 40 : 0);
    }

    implicitWidth: {
        if (stage === "expanded") return Theme.islandExpandedWidth;
        if (isHotConnectMode) return 290;
        if (stage === "extended") return 280;
        return Theme.islandMinimalSize;
    }

    implicitHeight: {
        if (stage === "expanded") return expandedTargetH;
        if (isHotConnectMode) return 72;
        if (stage === "extended") return extendedTargetH;
        return Theme.islandMinimalSize;
    }

    onStageChanged: {
        confirmingForget = false;
        if (stage === "expanded" && BluetoothService.lastConnectedDevice !== null && selectedAddress.length === 0) {
            selectedAddress = deviceKey(BluetoothService.lastConnectedDevice);
        }
    }

    onSelectedAddressChanged: {
        confirmingForget = false;
    }

    Connections {
        target: BluetoothService
        function onLastConnectedDeviceChanged() {
            if (BluetoothService.lastConnectedDevice !== null) {
                btDevIsland.selectedAddress = btDevIsland.deviceKey(BluetoothService.lastConnectedDevice);
                if (btDevIsland.isHotConnectMode) {
                    hotIconScaleAnim.restart();
                }
            }
        }
    }

    onIsHotConnectModeChanged: {
        if (isHotConnectMode) {
            hotIconScaleAnim.restart();
        }
    }

    function deviceKey(dev) {
        if (!dev) return "";
        const addr = (typeof dev.address === "string") ? dev.address.trim().toUpperCase() : "";
        if (addr.length > 0) return addr;
        const path = (typeof dev.dbusPath === "string") ? dev.dbusPath.trim() : "";
        if (path.length > 0) return path;
        return BluetoothService.deviceLabel(dev);
    }

    function normalizeHex(str) {
        return String(str || "").toLowerCase().replace(/[^0-9a-f]/g, "");
    }

    function findMatchingAudioSink(dev) {
        if (!dev) return null;
        const sinks = AudioService.outputDevices || [];
        if (sinks.length === 0) return null;

        const targetMac = normalizeHex(dev.address);
        const targetName = BluetoothService.deviceLabel(dev).toLowerCase().trim();

        // 1. Exact BlueZ MAC match via PipeWire node name or properties
        if (targetMac.length === 12) {
            for (let i = 0; i < sinks.length; ++i) {
                const node = sinks[i];
                if (!node) continue;
                const props = node.properties || ({});
                const candidates = [
                    node.name,
                    props["api.bluez5.address"],
                    props["device.string"],
                    props["node.name"]
                ];
                for (let j = 0; j < candidates.length; ++j) {
                    const c = normalizeHex(candidates[j]);
                    if (c.length >= 12 && c.indexOf(targetMac) !== -1) {
                        return node;
                    }
                }
            }
        }

        // 2. Fallback label match on PipeWire description / nickname
        if (targetName.length >= 3) {
            for (let k = 0; k < sinks.length; ++k) {
                const node = sinks[k];
                if (!node) continue;
                const sinkLabel = AudioService.deviceLabel(node).toLowerCase();
                const sinkDesc = String(node.description || "").toLowerCase();
                if (sinkLabel === targetName
                    || sinkDesc === targetName
                    || sinkLabel.indexOf(targetName) !== -1
                    || targetName.indexOf(sinkLabel) !== -1) {
                    return node;
                }
            }
        }

        return null;
    }

    // =========================================================================
    // STAGE 1: MINIMAL (32x32 Auto-Matched Grey Device Icon + Multi-Device Badge)
    // =========================================================================
    Item {
        id: minimalView
        visible: btDevIsland.stage === "minimal"
        anchors.centerIn: parent
        width: Theme.islandMinimalSize
        height: Theme.islandMinimalSize

        BluetoothDeviceIcon {
            anchors.centerIn: parent
            deviceType: (btDevIsland.btEnabled && btDevIsland.connCount > 0)
                ? btDevIsland.primaryType
                : "generic"
            iconSize: 17
            iconColor: (btDevIsland.btEnabled && btDevIsland.connCount > 0)
                ? btDevIsland.greyPrimary
                : Theme.tileOffIcon
        }

        // Discreet numeric badge dot when 2+ devices are connected
        Rectangle {
            visible: btDevIsland.btEnabled && btDevIsland.connCount >= 2
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.rightMargin: 1
            anchors.bottomMargin: 1
            width: 13
            height: 13
            radius: 6.5
            color: "#3A3A3C"
            border.width: 1.5
            border.color: Theme.bgPill
            antialiasing: true

            Text {
                anchors.centerIn: parent
                text: btDevIsland.connCount > 9 ? "9+" : String(btDevIsland.connCount)
                color: Theme.textPrimary
                font.family: Theme.fontFamily
                font.pixelSize: 8
                font.weight: Font.Bold
                font.features: ({ "tnum": 1 })
                textFormat: Text.PlainText
            }
        }
    }

    // =========================================================================
    // HOT CONNECT MODE: APPLE AIRPODS-STYLE DYNAMIC ISLAND CONNECT BANNER (290x72)
    // =========================================================================
    Item {
        id: hotConnectView
        visible: btDevIsland.isHotConnectMode
        anchors.fill: parent

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 14
            spacing: 12

            // Left: Oversized simplistic grey device icon inside subtle frosted circle
            Rectangle {
                id: hotIconWell
                Layout.preferredWidth: 48
                Layout.preferredHeight: 48
                Layout.alignment: Qt.AlignVCenter
                radius: 24
                color: Qt.rgba(1, 1, 1, 0.08)
                antialiasing: true
                transformOrigin: Item.Center

                NumberAnimation {
                    id: hotIconScaleAnim
                    target: hotIconWell
                    property: "scale"
                    from: 0.88
                    to: 1.0
                    duration: Theme.scaledDuration(240)
                    easing.type: Easing.OutExpo
                }

                BluetoothDeviceIcon {
                    anchors.centerIn: parent
                    deviceType: btDevIsland.hotDeviceType
                    iconSize: 32
                    iconColor: btDevIsland.greyPrimary
                }
            }

            // Center: Bold device name above quiet Connected + category subtitle
            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 2

                Text {
                    Layout.fillWidth: true
                    text: BluetoothService.deviceLabel(btDevIsland.hotDevice)
                    color: "#F5F5F7"
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 4

                    Text {
                        text: "Connected"
                        color: Theme.positive
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        textFormat: Text.PlainText
                    }

                    Text {
                        text: "·"
                        color: "#8E8E93"
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        textFormat: Text.PlainText
                    }

                    Text {
                        Layout.fillWidth: true
                        text: BluetoothService.deviceTypeLabel(btDevIsland.hotDeviceType)
                        color: "#8E8E93"
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }
                }
            }

            // Right: Crisp 36x36 battery RingProgress (or green checkmark ring if battery unavailable)
            Item {
                Layout.preferredWidth: 36
                Layout.preferredHeight: 36
                Layout.alignment: Qt.AlignVCenter

                readonly property bool hasBat: btDevIsland.hotDeviceBat >= 0
                readonly property color ringColor: (hasBat && btDevIsland.hotDeviceBat <= 20)
                    ? Theme.critical
                    : Theme.positive

                RingProgress {
                    anchors.fill: parent
                    value: parent.hasBat ? (btDevIsland.hotDeviceBat / 100.0) : 1.0
                    accentColor: parent.ringColor
                    trackColor: Qt.rgba(1, 1, 1, 0.14)
                    strokeWidth: 2.8
                }

                Text {
                    visible: parent.hasBat
                    anchors.centerIn: parent
                    text: btDevIsland.hotDeviceBat + "%"
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: 9
                    font.weight: Font.DemiBold
                    font.features: ({ "tnum": 1 })
                    textFormat: Text.PlainText
                }

                // Clean vector checkmark when device doesn't expose battery telemetry
                Shape {
                    visible: !parent.hasBat
                    anchors.centerIn: parent
                    width: 14
                    height: 14
                    preferredRendererType: Shape.CurveRenderer
                    antialiasing: true

                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: Theme.positive
                        strokeWidth: 2.0
                        capStyle: ShapePath.RoundCap
                        joinStyle: ShapePath.RoundJoin
                        startX: 2.5
                        startY: 7.4
                        PathLine { x: 5.8; y: 10.6 }
                        PathLine { x: 11.6; y: 3.8 }
                    }
                }
            }
        }
    }

    // =========================================================================
    // STAGE 2: EXTENDED (Hover — Per-Device Quick Stats & Quick Disconnect)
    // =========================================================================
    Item {
        id: extendedView
        visible: btDevIsland.stage === "extended" && !btDevIsland.isHotConnectMode
        anchors.fill: parent

        // Calm empty / off state
        ColumnLayout {
            visible: !btDevIsland.btEnabled || btDevIsland.connCount === 0
            anchors.centerIn: parent
            spacing: 6

            BluetoothDeviceIcon {
                Layout.alignment: Qt.AlignHCenter
                deviceType: "generic"
                iconSize: 24
                iconColor: Theme.tileOffIcon
            }

            Text {
                Layout.alignment: Qt.AlignHCenter
                text: btDevIsland.btEnabled ? "No Devices Connected" : "Bluetooth Off"
                color: Theme.textMuted
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSm
                font.weight: Font.Medium
                textFormat: Text.PlainText
            }
        }

        // Connected devices view
        ColumnLayout {
            visible: btDevIsland.btEnabled && btDevIsland.connCount > 0
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            anchors.topMargin: 12
            anchors.bottomMargin: 12
            spacing: 8

            // Primary connected device hero row
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Rectangle {
                    Layout.preferredWidth: 38
                    Layout.preferredHeight: 38
                    radius: 19
                    color: Qt.rgba(1, 1, 1, 0.09)
                    antialiasing: true

                    BluetoothDeviceIcon {
                        anchors.centerIn: parent
                        deviceType: btDevIsland.primaryType
                        iconSize: 22
                        iconColor: btDevIsland.greyPrimary
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        Layout.fillWidth: true
                        text: BluetoothService.deviceLabel(btDevIsland.primaryDevice)
                        color: Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSm
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }

                    Text {
                        Layout.fillWidth: true
                        text: BluetoothService.deviceTypeLabel(btDevIsland.primaryType)
                        color: Theme.textMuted
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }
                }

                // Live battery ring for primary device
                Item {
                    readonly property int bat: BluetoothService.deviceBatteryPercent(btDevIsland.primaryDevice)
                    visible: bat >= 0
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32

                    RingProgress {
                        anchors.fill: parent
                        value: parent.bat / 100.0
                        accentColor: parent.bat <= 20 ? Theme.critical : Theme.positive
                        trackColor: Qt.rgba(1, 1, 1, 0.14)
                        strokeWidth: 2.5
                    }

                    Text {
                        anchors.centerIn: parent
                        text: parent.bat + "%"
                        color: Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: 8
                        font.weight: Font.DemiBold
                        font.features: ({ "tnum": 1 })
                        textFormat: Text.PlainText
                    }
                }
            }

            // Quick status + Disconnect pill for primary device
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                RowLayout {
                    spacing: 5

                    Rectangle {
                        Layout.preferredWidth: 6
                        Layout.preferredHeight: 6
                        radius: 3
                        color: Theme.positive
                        antialiasing: true
                    }

                    Text {
                        text: btDevIsland.connCount > 1
                            ? ("Connected · " + btDevIsland.connCount + " active")
                            : "Connected"
                        color: Theme.textMuted
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.features: ({ "tnum": 1 })
                        textFormat: Text.PlainText
                    }
                }

                Item { Layout.fillWidth: true }

                Rectangle {
                    id: primaryDisconnectBtn
                    Layout.preferredWidth: primaryDiscLabel.implicitWidth + 20
                    Layout.preferredHeight: 24
                    radius: 12
                    color: primaryDiscArea.pressed
                        ? Theme.accentSurface(Theme.critical, 0.34)
                        : (primaryDiscArea.containsMouse ? Theme.accentSurface(Theme.critical, 0.22) : Qt.rgba(1, 1, 1, 0.10))
                    scale: primaryDiscArea.pressed ? 0.94 : 1.0
                    antialiasing: true

                    Behavior on color {
                        ColorAnimation { duration: Theme.scaledDuration(140); easing.type: Easing.OutCubic }
                    }
                    Behavior on scale {
                        NumberAnimation { duration: Theme.scaledDuration(90); easing.type: Easing.OutCubic }
                    }

                    Text {
                        id: primaryDiscLabel
                        anchors.centerIn: parent
                        text: "Disconnect"
                        color: primaryDiscArea.containsMouse ? Theme.critical : Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.weight: Font.Medium
                        textFormat: Text.PlainText
                    }

                    MouseArea {
                        id: primaryDiscArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: BluetoothService.toggleConnect(btDevIsland.primaryDevice)
                    }
                }
            }

            // Subtle hairline separating extra connected devices
            Rectangle {
                visible: btDevIsland.connCount > 1
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: Qt.rgba(1, 1, 1, 0.08)
            }

            // Compact rows for secondary connected devices
            ColumnLayout {
                visible: btDevIsland.connCount > 1
                Layout.fillWidth: true
                spacing: 4

                Repeater {
                    model: btDevIsland.connectedList.slice(1, 3)

                    delegate: RowLayout {
                        id: secRow
                        required property var modelData
                        readonly property string devType: BluetoothService.classifyDevice(modelData)
                        readonly property int devBat: BluetoothService.deviceBatteryPercent(modelData)

                        Layout.fillWidth: true
                        Layout.preferredHeight: 26
                        spacing: 8

                        BluetoothDeviceIcon {
                            Layout.preferredWidth: 16
                            Layout.preferredHeight: 16
                            deviceType: secRow.devType
                            iconSize: 16
                            iconColor: btDevIsland.greySecondary
                        }

                        Text {
                            Layout.fillWidth: true
                            text: BluetoothService.deviceLabel(secRow.modelData)
                            color: Theme.textPrimary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontXs
                            font.weight: Font.Medium
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                        }

                        Text {
                            visible: secRow.devBat >= 0
                            text: secRow.devBat + "%"
                            color: secRow.devBat <= 20 ? Theme.critical : Theme.positive
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            font.features: ({ "tnum": 1 })
                            textFormat: Text.PlainText
                        }

                        Rectangle {
                            Layout.preferredWidth: 20
                            Layout.preferredHeight: 20
                            radius: 10
                            color: secDiscArea.containsMouse
                                ? Theme.accentSurface(Theme.critical, 0.24)
                                : Qt.rgba(1, 1, 1, 0.08)
                            antialiasing: true

                            IconGlyph {
                                anchors.centerIn: parent
                                glyph: "\uf00d"
                                color: secDiscArea.containsMouse ? Theme.critical : Theme.textMuted
                                size: 9
                            }

                            MouseArea {
                                id: secDiscArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: BluetoothService.toggleConnect(secRow.modelData)
                            }
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // STAGE 3: EXPANDED / DETACHED (Full Device Stats & Per-Device Settings)
    // =========================================================================
    Item {
        id: expandedView
        visible: btDevIsland.stage === "expanded"
        anchors.fill: parent

        // Calm empty / disabled fallback
        ColumnLayout {
            visible: !BluetoothService.hasAdapter || !btDevIsland.btEnabled || btDevIsland.selectedDevice === null
            anchors.centerIn: parent
            spacing: 8

            BluetoothDeviceIcon {
                Layout.alignment: Qt.AlignHCenter
                deviceType: "generic"
                iconSize: 28
                iconColor: Theme.tileOffIcon
            }

            Text {
                Layout.alignment: Qt.AlignHCenter
                text: {
                    if (!BluetoothService.hasAdapter) return "No Bluetooth adapter found";
                    if (!btDevIsland.btEnabled) return "Bluetooth is turned off";
                    return "No paired Bluetooth devices";
                }
                color: Theme.textMuted
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontXs
                textFormat: Text.PlainText
            }

            Rectangle {
                visible: BluetoothService.hasAdapter && !btDevIsland.btEnabled
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: enableBtLabel.implicitWidth + 24
                Layout.preferredHeight: 28
                radius: 14
                color: enableBtArea.containsMouse ? Qt.lighter(Theme.toggleActiveBlue, 1.08) : Theme.toggleActiveBlue
                scale: enableBtArea.pressed ? 0.94 : 1.0
                antialiasing: true

                Behavior on scale {
                    NumberAnimation { duration: Theme.scaledDuration(90); easing.type: Easing.OutCubic }
                }

                Text {
                    id: enableBtLabel
                    anchors.centerIn: parent
                    text: "Turn On Bluetooth"
                    color: "#FFFFFF"
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontXs
                    font.weight: Font.Medium
                    textFormat: Text.PlainText
                }

                MouseArea {
                    id: enableBtArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: BluetoothService.setEnabled(true)
                }
            }
        }

        // Main per-device stats & settings layout (clean whitespace, zero nested boxes)
        ColumnLayout {
            visible: BluetoothService.hasAdapter && btDevIsland.btEnabled && btDevIsland.selectedDevice !== null
            anchors.fill: parent
            anchors.leftMargin: 6
            anchors.rightMargin: 6
            anchors.topMargin: 6
            anchors.bottomMargin: 8
            spacing: 8

            // 1. Horizontal Device Selector Strip (when 2+ connected/paired devices exist)
            Flickable {
                visible: btDevIsland.showSelectorStrip
                Layout.fillWidth: true
                Layout.preferredHeight: 34
                Layout.bottomMargin: 2
                contentWidth: selectorRow.implicitWidth
                contentHeight: height
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                flickableDirection: Flickable.HorizontalFlick

                Row {
                    id: selectorRow
                    spacing: 6
                    anchors.verticalCenter: parent.verticalCenter

                    Repeater {
                        model: btDevIsland.knownList

                        delegate: Rectangle {
                            id: selPill
                            required property var modelData
                            readonly property string key: btDevIsland.deviceKey(modelData)
                            readonly property bool isSel: btDevIsland.selectedDevice !== null
                                && key === btDevIsland.deviceKey(btDevIsland.selectedDevice)
                            readonly property bool isConn: modelData.connected === true
                            readonly property string dType: BluetoothService.classifyDevice(modelData)

                            width: Math.min(138, selNameText.implicitWidth + (selPill.isConn ? 46 : 36))
                            height: 30
                            radius: 15
                            color: isSel
                                ? Qt.rgba(1, 1, 1, 0.18)
                                : (selArea.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.06))
                            scale: selArea.pressed ? 0.95 : 1.0
                            antialiasing: true

                            Behavior on color {
                                ColorAnimation { duration: Theme.scaledDuration(140); easing.type: Easing.OutCubic }
                            }
                            Behavior on scale {
                                NumberAnimation { duration: Theme.scaledDuration(90); easing.type: Easing.OutCubic }
                            }

                            RowLayout {
                                id: selRowInner
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                spacing: 5

                                BluetoothDeviceIcon {
                                    Layout.preferredWidth: 15
                                    Layout.preferredHeight: 15
                                    deviceType: selPill.dType
                                    iconSize: 15
                                    iconColor: selPill.isSel || selPill.isConn ? btDevIsland.greyPrimary : Theme.textMuted
                                }

                                Text {
                                    id: selNameText
                                    Layout.fillWidth: true
                                    text: BluetoothService.deviceLabel(selPill.modelData)
                                    color: selPill.isSel ? Theme.textPrimary : Theme.textMuted
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                    font.weight: selPill.isSel ? Font.DemiBold : Font.Medium
                                    elide: Text.ElideRight
                                    textFormat: Text.PlainText
                                }

                                Rectangle {
                                    visible: selPill.isConn
                                    Layout.preferredWidth: 5
                                    Layout.preferredHeight: 5
                                    radius: 2.5
                                    color: Theme.positive
                                    antialiasing: true
                                }
                            }

                            MouseArea {
                                id: selArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: btDevIsland.selectedAddress = selPill.key
                            }
                        }
                    }
                }
            }

            // 2. Hero Device Stats Header (no nested box — pure OLED breathing room)
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 50
                spacing: 12

                Rectangle {
                    Layout.preferredWidth: 46
                    Layout.preferredHeight: 46
                    radius: 23
                    color: Qt.rgba(1, 1, 1, 0.09)
                    antialiasing: true

                    BluetoothDeviceIcon {
                        anchors.centerIn: parent
                        deviceType: btDevIsland.selectedType
                        iconSize: 28
                        iconColor: btDevIsland.selectedConnected ? btDevIsland.greyPrimary : Theme.textMuted
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        Layout.fillWidth: true
                        text: BluetoothService.deviceLabel(btDevIsland.selectedDevice)
                        color: Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 5

                        Rectangle {
                            Layout.preferredWidth: 6
                            Layout.preferredHeight: 6
                            radius: 3
                            color: btDevIsland.selectedConnected ? Theme.positive : Theme.tileOffIcon
                            antialiasing: true
                        }

                        Text {
                            text: btDevIsland.selectedConnected ? "Connected" : "Disconnected"
                            color: btDevIsland.selectedConnected ? Theme.positive : Theme.textMuted
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            font.weight: Font.Medium
                            textFormat: Text.PlainText
                        }

                        Text {
                            text: "·"
                            color: Theme.textMuted
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            textFormat: Text.PlainText
                        }

                        Text {
                            Layout.fillWidth: true
                            text: BluetoothService.deviceTypeLabel(btDevIsland.selectedType)
                            color: Theme.textMuted
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                        }
                    }
                }

                // Live battery ring (shown when device reports battery)
                Item {
                    visible: btDevIsland.selectedBat >= 0
                    Layout.preferredWidth: 40
                    Layout.preferredHeight: 40

                    RingProgress {
                        anchors.fill: parent
                        value: btDevIsland.selectedBat / 100.0
                        accentColor: btDevIsland.selectedBat <= 20 ? Theme.critical : Theme.positive
                        trackColor: Qt.rgba(1, 1, 1, 0.14)
                        strokeWidth: 3.0
                    }

                    Text {
                        anchors.centerIn: parent
                        text: btDevIsland.selectedBat + "%"
                        color: Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: 9
                        font.weight: Font.DemiBold
                        font.features: ({ "tnum": 1 })
                        textFormat: Text.PlainText
                    }
                }
            }

            // 3. Quiet Metadata Strip (MAC address in tnum + Paired/Trusted pills)
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 20
                spacing: 6

                Text {
                    Layout.fillWidth: true
                    text: btDevIsland.selectedDevice ? String(btDevIsland.selectedDevice.address || "").toUpperCase() : ""
                    color: Theme.textMuted
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.features: ({ "tnum": 1 })
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }

                Rectangle {
                    visible: btDevIsland.selectedPaired
                    Layout.preferredWidth: pairedBadgeText.implicitWidth + 12
                    Layout.preferredHeight: 18
                    radius: 9
                    color: Qt.rgba(1, 1, 1, 0.08)
                    antialiasing: true

                    Text {
                        id: pairedBadgeText
                        anchors.centerIn: parent
                        text: "Paired"
                        color: Theme.textMuted
                        font.family: Theme.fontFamily
                        font.pixelSize: 9
                        font.weight: Font.Medium
                        textFormat: Text.PlainText
                    }
                }

                Rectangle {
                    visible: btDevIsland.selectedTrusted
                    Layout.preferredWidth: trustedBadgeText.implicitWidth + 12
                    Layout.preferredHeight: 18
                    radius: 9
                    color: Theme.accentSurface(Theme.toggleActiveBlue, 0.22)
                    antialiasing: true

                    Text {
                        id: trustedBadgeText
                        anchors.centerIn: parent
                        text: "Trusted"
                        color: Theme.toggleActiveBlue
                        font.family: Theme.fontFamily
                        font.pixelSize: 9
                        font.weight: Font.Medium
                        textFormat: Text.PlainText
                    }
                }
            }

            // Whisper-thin Apple separator
            Rectangle {
                Layout.fillWidth: true
                Layout.topMargin: 2
                Layout.bottomMargin: 2
                Layout.preferredHeight: 1
                color: Qt.rgba(1, 1, 1, 0.08)
            }

            // 4. Primary Connect / Disconnect Apple Pill Button
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 34
                radius: 17
                color: {
                    if (btDevIsland.selectedConnected) {
                        if (connBtnArea.pressed) return Qt.rgba(1, 1, 1, 0.20);
                        return connBtnArea.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.10);
                    }
                    if (connBtnArea.pressed) return Qt.darker(Theme.toggleActiveBlue, 1.08);
                    return connBtnArea.containsMouse ? Qt.lighter(Theme.toggleActiveBlue, 1.06) : Theme.toggleActiveBlue;
                }
                scale: connBtnArea.pressed ? 0.96 : 1.0
                antialiasing: true

                Behavior on color {
                    ColorAnimation { duration: Theme.scaledDuration(150); easing.type: Easing.OutCubic }
                }
                Behavior on scale {
                    NumberAnimation { duration: Theme.scaledDuration(90); easing.type: Easing.OutCubic }
                }

                Text {
                    anchors.centerIn: parent
                    text: btDevIsland.selectedConnected ? "Disconnect" : "Connect"
                    color: btDevIsland.selectedConnected ? Theme.textPrimary : "#FFFFFF"
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSm
                    font.weight: Font.DemiBold
                    textFormat: Text.PlainText
                }

                MouseArea {
                    id: connBtnArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: BluetoothService.toggleConnect(btDevIsland.selectedDevice)
                }
            }

            // 5. Trusted Device Toggle Switch (System Services active blue #0A84FF)
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 32
                spacing: 8

                Text {
                    Layout.fillWidth: true
                    text: "Trusted Device"
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSm
                    font.weight: Font.Medium
                    textFormat: Text.PlainText
                }

                Rectangle {
                    id: trustSwitch
                    Layout.preferredWidth: 42
                    Layout.preferredHeight: 24
                    radius: 12
                    color: btDevIsland.selectedTrusted
                        ? Theme.toggleActiveBlue
                        : (trustArea.containsMouse ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.12))
                    antialiasing: true

                    Behavior on color {
                        ColorAnimation { duration: Theme.scaledDuration(160); easing.type: Easing.OutCubic }
                    }

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        x: btDevIsland.selectedTrusted ? (parent.width - width - 3) : 3
                        width: 18
                        height: 18
                        radius: 9
                        color: "#FFFFFF"
                        antialiasing: true

                        Behavior on x {
                            NumberAnimation { duration: Theme.scaledDuration(160); easing.type: Easing.OutExpo }
                        }
                    }

                    MouseArea {
                        id: trustArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (btDevIsland.selectedDevice) {
                                BluetoothService.setTrusted(btDevIsland.selectedDevice, !btDevIsland.selectedTrusted);
                            }
                        }
                    }
                }
            }

            // 6. Set as Audio Output (automatically shown for connected audio devices with a PipeWire sink)
            Rectangle {
                visible: btDevIsland.showAudioAction
                Layout.fillWidth: true
                Layout.preferredHeight: 32
                radius: 16
                color: {
                    if (btDevIsland.matchedSinkIsDefault) {
                        return Theme.accentSurface(Theme.toggleActiveBlue, 0.22);
                    }
                    if (audioOutArea.pressed) return Qt.rgba(1, 1, 1, 0.18);
                    return audioOutArea.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.08);
                }
                scale: audioOutArea.pressed ? 0.96 : 1.0
                antialiasing: true

                Behavior on color {
                    ColorAnimation { duration: Theme.scaledDuration(150); easing.type: Easing.OutCubic }
                }
                Behavior on scale {
                    NumberAnimation { duration: Theme.scaledDuration(90); easing.type: Easing.OutCubic }
                }

                RowLayout {
                    anchors.centerIn: parent
                    spacing: 6

                    IconGlyph {
                        glyph: btDevIsland.matchedSinkIsDefault ? "\uf00c" : "\uf028"
                        color: btDevIsland.matchedSinkIsDefault ? Theme.toggleActiveBlue : Theme.textPrimary
                        size: 11
                    }

                    Text {
                        text: btDevIsland.matchedSinkIsDefault ? "Active Audio Output" : "Set as Audio Output"
                        color: btDevIsland.matchedSinkIsDefault ? Theme.toggleActiveBlue : Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontXs
                        font.weight: Font.Medium
                        textFormat: Text.PlainText
                    }
                }

                MouseArea {
                    id: audioOutArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (btDevIsland.matchedAudioSink) {
                            AudioService.setDefaultOutput(btDevIsland.matchedAudioSink);
                        }
                    }
                }
            }

            // 7. Forget Device with Inline Wayland-Safe Confirmation (never a popup)
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 32

                // Idle Forget Device pill
                Rectangle {
                    visible: !btDevIsland.confirmingForget
                    anchors.fill: parent
                    radius: 16
                    color: forgetIdleArea.pressed
                        ? Theme.accentSurface(Theme.critical, 0.28)
                        : (forgetIdleArea.containsMouse ? Theme.accentSurface(Theme.critical, 0.18) : Qt.rgba(1, 1, 1, 0.06))
                    scale: forgetIdleArea.pressed ? 0.96 : 1.0
                    antialiasing: true

                    Behavior on color {
                        ColorAnimation { duration: Theme.scaledDuration(150); easing.type: Easing.OutCubic }
                    }
                    Behavior on scale {
                        NumberAnimation { duration: Theme.scaledDuration(90); easing.type: Easing.OutCubic }
                    }

                    Text {
                        anchors.centerIn: parent
                        text: "Forget Device"
                        color: Theme.critical
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontXs
                        font.weight: Font.Medium
                        textFormat: Text.PlainText
                    }

                    MouseArea {
                        id: forgetIdleArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: btDevIsland.confirmingForget = true
                    }
                }

                // Inline confirmation row: Cancel + Confirm Forget
                RowLayout {
                    visible: btDevIsland.confirmingForget
                    anchors.fill: parent
                    spacing: 8

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 32
                        radius: 16
                        color: cancelForgetArea.pressed
                            ? Qt.rgba(1, 1, 1, 0.20)
                            : (cancelForgetArea.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.10))
                        scale: cancelForgetArea.pressed ? 0.95 : 1.0
                        antialiasing: true

                        Behavior on color {
                            ColorAnimation { duration: Theme.scaledDuration(140); easing.type: Easing.OutCubic }
                        }

                        Text {
                            anchors.centerIn: parent
                            text: "Cancel"
                            color: Theme.textPrimary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontXs
                            font.weight: Font.Medium
                            textFormat: Text.PlainText
                        }

                        MouseArea {
                            id: cancelForgetArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: btDevIsland.confirmingForget = false
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 32
                        radius: 16
                        color: confirmForgetArea.pressed
                            ? Qt.darker(Theme.critical, 1.1)
                            : (confirmForgetArea.containsMouse ? Qt.lighter(Theme.critical, 1.06) : Theme.critical)
                        scale: confirmForgetArea.pressed ? 0.95 : 1.0
                        antialiasing: true

                        Behavior on color {
                            ColorAnimation { duration: Theme.scaledDuration(140); easing.type: Easing.OutCubic }
                        }

                        Text {
                            anchors.centerIn: parent
                            text: "Confirm Forget"
                            color: "#FFFFFF"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontXs
                            font.weight: Font.DemiBold
                            textFormat: Text.PlainText
                        }

                        MouseArea {
                            id: confirmForgetArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                const dev = btDevIsland.selectedDevice;
                                btDevIsland.confirmingForget = false;
                                btDevIsland.selectedAddress = "";
                                if (dev) {
                                    BluetoothService.forgetDevice(dev);
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
