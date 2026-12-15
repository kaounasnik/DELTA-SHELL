import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import "../../core"
import "../../components"
import "../../services"

Item {
    id: wifiIsland

    // Standard Reticle Island Contract
    property string stage: "minimal"
    property bool detached: false
    property var windowRef: null

    // Inline password entry state (zero Wayland popups)
    property var passwordNetwork: null
    property string passwordSsid: ""
    property string passwordError: ""

    readonly property color accent: Theme.telemetry
    readonly property bool isOn: NetworkService.wifiEnabled
    readonly property bool isConnected: NetworkService.wifiConnected
    readonly property bool hasPasswordPrompt: stage === "expanded" && passwordSsid.length > 0

    readonly property int expandedListH: {
        if (!NetworkService.hasWifiDevice || !isOn) {
            return 48;
        }
        const count = NetworkService.availableWifiNetworks.length;
        if (count === 0) {
            return 48;
        }
        const extraPsk = hasPasswordPrompt ? 48 : 0;
        return Math.min(194, count * 38 + extraPsk + 6);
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

    function openPasswordFor(network) {
        if (!network) {
            return;
        }
        passwordNetwork = network;
        passwordSsid = network.name || "";
        passwordError = "";
        if (!detached) {
            ShellState.islandNeedsKeyboard = true;
        }
    }

    function closePasswordPrompt() {
        passwordNetwork = null;
        passwordSsid = "";
        passwordError = "";
        if (!detached) {
            ShellState.islandNeedsKeyboard = false;
        }
    }

    function syncLifecycleForStage() {
        if (stage === "extended" || stage === "expanded") {
            NetworkService.refreshWifiStats();
        }
        if (stage === "expanded") {
            NetworkService.startWifiScan();
        } else {
            NetworkService.stopWifiScan();
            closePasswordPrompt();
        }
    }

    Component.onCompleted: syncLifecycleForStage()
    onStageChanged: syncLifecycleForStage()

    Component.onDestruction: {
        NetworkService.stopWifiScan();
        if (!detached) {
            ShellState.islandNeedsKeyboard = false;
        }
    }

    Connections {
        target: NetworkService

        function onPasswordRequired(network) {
            if (wifiIsland.stage === "expanded" && network) {
                wifiIsland.openPasswordFor(network);
            }
        }

        function onLastWifiErrorChanged() {
            if (NetworkService.lastWifiError.length > 0
                && NetworkService.lastWifiErrorSsid === wifiIsland.passwordSsid) {
                wifiIsland.passwordError = NetworkService.lastWifiError;
            }
        }
    }

    // Crisp SF-Symbol-proportioned vector Wi-Fi glyph (deterministic across fonts)
    component WifiSignalGlyph: Item {
        id: wifiGlyph

        property real iconSize: 24
        property color iconColor: Theme.telemetry

        readonly property real u: iconSize / 24.0

        implicitWidth: iconSize
        implicitHeight: iconSize
        width: iconSize
        height: iconSize

        Shape {
            anchors.centerIn: parent
            width: wifiGlyph.iconSize
            height: wifiGlyph.iconSize
            preferredRendererType: Shape.CurveRenderer
            antialiasing: true

            // Outer arc
            ShapePath {
                fillColor: "transparent"
                strokeColor: wifiGlyph.iconColor
                strokeWidth: 2.1 * wifiGlyph.u
                capStyle: ShapePath.RoundCap

                PathAngleArc {
                    centerX: 12.0 * wifiGlyph.u
                    centerY: 18.2 * wifiGlyph.u
                    radiusX: 13.0 * wifiGlyph.u
                    radiusY: 13.0 * wifiGlyph.u
                    startAngle: -135
                    sweepAngle: 90
                }
            }

            // Middle arc
            ShapePath {
                fillColor: "transparent"
                strokeColor: wifiGlyph.iconColor
                strokeWidth: 2.1 * wifiGlyph.u
                capStyle: ShapePath.RoundCap

                PathAngleArc {
                    centerX: 12.0 * wifiGlyph.u
                    centerY: 18.2 * wifiGlyph.u
                    radiusX: 9.0 * wifiGlyph.u
                    radiusY: 9.0 * wifiGlyph.u
                    startAngle: -135
                    sweepAngle: 90
                }
            }

            // Inner arc
            ShapePath {
                fillColor: "transparent"
                strokeColor: wifiGlyph.iconColor
                strokeWidth: 2.1 * wifiGlyph.u
                capStyle: ShapePath.RoundCap

                PathAngleArc {
                    centerX: 12.0 * wifiGlyph.u
                    centerY: 18.2 * wifiGlyph.u
                    radiusX: 5.0 * wifiGlyph.u
                    radiusY: 5.0 * wifiGlyph.u
                    startAngle: -135
                    sweepAngle: 90
                }
            }

            // Solid origin dot
            ShapePath {
                fillColor: wifiGlyph.iconColor
                strokeColor: "transparent"
                strokeWidth: 0

                PathAngleArc {
                    centerX: 12.0 * wifiGlyph.u
                    centerY: 18.2 * wifiGlyph.u
                    radiusX: 1.85 * wifiGlyph.u
                    radiusY: 1.85 * wifiGlyph.u
                    startAngle: 0
                    sweepAngle: 360
                }
            }
        }
    }

    // =========================================================================
    // STAGE 1: MINIMAL (32x32 4-Segment Telemetry Cyan Ring + Crisp Vector Wi-Fi)
    // =========================================================================
    Item {
        id: minimalView
        visible: wifiIsland.stage === "minimal"
        anchors.centerIn: parent
        width: Theme.islandMinimalSize
        height: Theme.islandMinimalSize

        RingProgress {
            anchors.fill: parent
            segments: 4
            value: NetworkService.wifiSegments / 4.0
            accentColor: wifiIsland.accent
            trackColor: Qt.rgba(1, 1, 1, 0.14)
            strokeWidth: 2.5
        }

        WifiSignalGlyph {
            anchors.centerIn: parent
            iconSize: 20
            iconColor: (wifiIsland.isOn && wifiIsland.isConnected)
                ? wifiIsland.accent
                : Theme.tileOffIcon
        }
    }

    // =========================================================================
    // STAGE 2: EXTENDED (Hover — 260x110, SSID + Power Pill + Signal/Sec/IP)
    // =========================================================================
    ColumnLayout {
        id: extendedView
        visible: wifiIsland.stage === "extended"
        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        anchors.topMargin: 12
        anchors.bottomMargin: 12
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            WifiSignalGlyph {
                Layout.preferredWidth: 20
                Layout.preferredHeight: 18
                Layout.alignment: Qt.AlignVCenter
                iconSize: 18
                iconColor: (wifiIsland.isOn && wifiIsland.isConnected) ? wifiIsland.accent : Theme.textMuted
            }

            Text {
                Layout.fillWidth: true
                text: {
                    if (!NetworkService.hasWifiDevice) return "No Wi-Fi";
                    if (!wifiIsland.isOn) return "Wi-Fi Off";
                    return wifiIsland.isConnected ? NetworkService.wifiSsid : "Disconnected";
                }
                color: (wifiIsland.isOn && wifiIsland.isConnected) ? Theme.textPrimary : Theme.textMuted
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSm
                font.weight: Font.DemiBold
                elide: Text.ElideRight
                textFormat: Text.PlainText
            }

            // Quick Wi-Fi power toggle pill
            Rectangle {
                visible: NetworkService.hasWifiDevice
                Layout.preferredWidth: 38
                Layout.preferredHeight: 20
                radius: 10
                color: wifiIsland.isOn
                    ? Theme.accentSurface(wifiIsland.accent, 0.28)
                    : Theme.tileOffBg
                border.width: 1
                border.color: wifiIsland.isOn
                    ? Theme.accentSurface(wifiIsland.accent, 0.65)
                    : Theme.borderHairline
                antialiasing: true

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    x: wifiIsland.isOn ? (parent.width - width - 3) : 3
                    width: 14
                    height: 14
                    radius: 7
                    color: wifiIsland.isOn ? wifiIsland.accent : Theme.textMuted
                    antialiasing: true

                    Behavior on x {
                        NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    acceptedButtons: Qt.LeftButton
                    onClicked: NetworkService.setWifiEnabled(!wifiIsland.isOn)
                }
            }
        }

        // Compact 3-column live telemetry stats (Signal %, Security, IPv4)
        RowLayout {
            visible: wifiIsland.isOn && wifiIsland.isConnected
            Layout.fillWidth: true
            spacing: 8

            ColumnLayout {
                Layout.preferredWidth: 52
                spacing: 2

                Text {
                    text: "SIGNAL"
                    color: Theme.textMuted
                    font.family: Theme.fontFamily
                    font.pixelSize: 9
                    textFormat: Text.PlainText
                }

                Text {
                    text: NetworkService.wifiSignalPercent + "%"
                    color: wifiIsland.accent
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontXs
                    font.weight: Font.DemiBold
                    textFormat: Text.PlainText
                }
            }

            ColumnLayout {
                Layout.preferredWidth: 68
                spacing: 2

                Text {
                    text: "SECURITY"
                    color: Theme.textMuted
                    font.family: Theme.fontFamily
                    font.pixelSize: 9
                    textFormat: Text.PlainText
                }

                Text {
                    Layout.fillWidth: true
                    text: NetworkService.wifiSecurity
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontXs
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                Text {
                    text: "IPv4"
                    color: Theme.textMuted
                    font.family: Theme.fontFamily
                    font.pixelSize: 9
                    textFormat: Text.PlainText
                }

                Text {
                    Layout.fillWidth: true
                    text: NetworkService.wifiIp
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontXs
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }
            }
        }

        Text {
            visible: !wifiIsland.isOn || !wifiIsland.isConnected
            Layout.fillWidth: true
            text: {
                if (!NetworkService.hasWifiDevice) return "No wireless hardware detected";
                return wifiIsland.isOn ? "Click to browse available networks" : "Toggle switch to enable wireless";
            }
            color: Theme.textMuted
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontXs
            elide: Text.ElideRight
            textFormat: Text.PlainText
        }
    }

    // =========================================================================
    // STAGE 3: EXPANDED / DETACHED (Controls + Scrollable Networks + Inline PSK)
    // =========================================================================
    ColumnLayout {
        id: expandedView
        visible: wifiIsland.stage === "expanded"
        anchors.fill: parent
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        anchors.topMargin: 8
        anchors.bottomMargin: 10
        spacing: 8

        // Header controls: Power toggle + Rescan button
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 32
            spacing: 8

            // Power toggle pill
            Rectangle {
                Layout.preferredWidth: 84
                Layout.preferredHeight: 28
                radius: 14
                color: wifiIsland.isOn
                    ? Theme.accentSurface(wifiIsland.accent, 0.22)
                    : Theme.tileOffBg
                border.width: 1
                border.color: wifiIsland.isOn
                    ? Theme.accentSurface(wifiIsland.accent, 0.58)
                    : Theme.borderHairline
                antialiasing: true

                RowLayout {
                    anchors.centerIn: parent
                    spacing: 6

                    WifiSignalGlyph {
                        iconSize: 13
                        iconColor: wifiIsland.isOn ? wifiIsland.accent : Theme.textMuted
                    }

                    Text {
                        text: wifiIsland.isOn ? "On" : "Off"
                        color: wifiIsland.isOn ? Theme.textPrimary : Theme.textMuted
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontXs
                        font.weight: Font.Medium
                        textFormat: Text.PlainText
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    enabled: NetworkService.hasWifiDevice
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: NetworkService.setWifiEnabled(!wifiIsland.isOn)
                }
            }

            // Connected IP chip when online
            Text {
                Layout.fillWidth: true
                text: (wifiIsland.isOn && wifiIsland.isConnected && NetworkService.wifiIp !== "--")
                    ? NetworkService.wifiIp
                    : (wifiIsland.isOn ? (NetworkService.availableWifiNetworks.length + " networks") : "")
                color: Theme.textMuted
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontXs
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                textFormat: Text.PlainText
            }

            // Rescan button (subtle spin while scanning)
            Rectangle {
                Layout.preferredWidth: 82
                Layout.preferredHeight: 28
                radius: 14
                opacity: (NetworkService.hasWifiDevice && wifiIsland.isOn) ? 1.0 : 0.4
                color: rescanArea.containsMouse ? Qt.rgba(1, 1, 1, 0.11) : Theme.tileOffBg
                border.width: 1
                border.color: NetworkService.wifiScanning
                    ? Theme.accentSurface(wifiIsland.accent, 0.55)
                    : Theme.borderHairline
                antialiasing: true

                RowLayout {
                    anchors.centerIn: parent
                    spacing: 5

                    IconGlyph {
                        glyph: "\uf021"
                        color: NetworkService.wifiScanning ? wifiIsland.accent : Theme.textMuted
                        size: Theme.fontXs

                        RotationAnimator on rotation {
                            running: NetworkService.wifiScanning && wifiIsland.stage === "expanded"
                            from: 0
                            to: 360
                            duration: 1100
                            loops: Animation.Infinite
                        }
                    }

                    Text {
                        text: "Scan"
                        color: NetworkService.wifiScanning ? wifiIsland.accent : Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontXs
                        textFormat: Text.PlainText
                    }
                }

                MouseArea {
                    id: rescanArea
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: NetworkService.hasWifiDevice && wifiIsland.isOn
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: {
                        NetworkService.stopWifiScan();
                        NetworkService.startWifiScan();
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Theme.borderHairline
        }

        // Scrollable available networks list
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: wifiIsland.expandedListH
            clip: true

            ListView {
                id: wifiListView
                visible: NetworkService.hasWifiDevice && wifiIsland.isOn && NetworkService.availableWifiNetworks.length > 0
                anchors.fill: parent
                anchors.rightMargin: contentHeight > height + 1 ? 6 : 0
                clip: true
                spacing: 4
                boundsBehavior: Flickable.StopAtBounds
                model: NetworkService.availableWifiNetworks

                delegate: ColumnLayout {
                    id: netDelegate

                    required property var modelData
                    readonly property string ssid: modelData.name || ""
                    readonly property bool isConn: modelData.connected === true
                    readonly property bool isKnown: modelData.known === true
                    readonly property bool isChanging: modelData.stateChanging === true
                    readonly property bool isSecured: NetworkService.isNetworkSecured(modelData)
                    readonly property int sigPct: NetworkService.signalPercentFor(modelData)
                    readonly property bool showPskRow: wifiIsland.passwordSsid === ssid && ssid.length > 0

                    width: wifiListView.width
                    spacing: 4

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 34
                        radius: 10
                        color: netDelegate.isConn
                            ? Theme.accentSurface(wifiIsland.accent, 0.16)
                            : (rowArea.containsMouse ? Qt.rgba(1, 1, 1, 0.07) : "transparent")
                        border.width: netDelegate.isConn ? 1 : 0
                        border.color: Theme.accentSurface(wifiIsland.accent, 0.45)
                        antialiasing: true

                        MouseArea {
                            id: rowArea
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (netDelegate.isConn) {
                                    NetworkService.disconnectWifi(netDelegate.modelData);
                                } else {
                                    NetworkService.connectWifi(netDelegate.modelData);
                                }
                            }
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            spacing: 7

                            // Signal percentage pill
                            Text {
                                Layout.preferredWidth: 30
                                text: netDelegate.sigPct + "%"
                                color: netDelegate.isConn ? wifiIsland.accent : Theme.textMuted
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                font.weight: netDelegate.isConn ? Font.Bold : Font.Normal
                                textFormat: Text.PlainText
                            }

                            // SSID
                            Text {
                                Layout.fillWidth: true
                                text: netDelegate.ssid
                                color: netDelegate.isConn ? Theme.textPrimary : Theme.textPrimary
                                opacity: netDelegate.isConn ? 1.0 : 0.86
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontXs
                                font.weight: netDelegate.isConn ? Font.DemiBold : Font.Normal
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                            }

                            // Lock glyph if secured
                            IconGlyph {
                                visible: netDelegate.isSecured
                                glyph: "\uf023"
                                color: Theme.textMuted
                                size: 9
                            }

                            // Forget known network button
                            Rectangle {
                                visible: netDelegate.isKnown
                                Layout.preferredWidth: 20
                                Layout.preferredHeight: 20
                                radius: 10
                                color: forgetArea.containsMouse ? Theme.accentSurface(Theme.critical, 0.22) : "transparent"

                                IconGlyph {
                                    anchors.centerIn: parent
                                    glyph: "\uf1f8"
                                    color: forgetArea.containsMouse ? Theme.critical : Theme.textMuted
                                    size: 9
                                }

                                MouseArea {
                                    id: forgetArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: NetworkService.forgetWifi(netDelegate.modelData)
                                }
                            }

                            // Connect / Disconnect / Connecting status chip
                            Rectangle {
                                Layout.preferredWidth: actionChipLabel.implicitWidth + 12
                                Layout.preferredHeight: 22
                                radius: 11
                                color: netDelegate.isConn
                                    ? Theme.accentSurface(wifiIsland.accent, 0.24)
                                    : Theme.tileOffBg
                                border.width: 1
                                border.color: netDelegate.isConn
                                    ? Theme.accentSurface(wifiIsland.accent, 0.62)
                                    : Theme.borderHairline
                                antialiasing: true

                                Text {
                                    id: actionChipLabel
                                    anchors.centerIn: parent
                                    text: netDelegate.isChanging
                                        ? "..."
                                        : (netDelegate.isConn ? "Disconnect" : "Connect")
                                    color: netDelegate.isConn ? wifiIsland.accent : Theme.textPrimary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 9
                                    font.weight: Font.Medium
                                    textFormat: Text.PlainText
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (netDelegate.isConn) {
                                            NetworkService.disconnectWifi(netDelegate.modelData);
                                        } else {
                                            NetworkService.connectWifi(netDelegate.modelData);
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Inline Password Entry Row (triggered by ConnectionFailReason.NoSecrets)
                    Rectangle {
                        visible: netDelegate.showPskRow
                        Layout.fillWidth: true
                        Layout.preferredHeight: wifiIsland.passwordError.length > 0 ? 52 : 36
                        radius: 10
                        color: Qt.rgba(1, 1, 1, 0.05)
                        border.width: 1
                        border.color: wifiIsland.passwordError.length > 0
                            ? Theme.critical
                            : Theme.accentSurface(wifiIsland.accent, 0.55)
                        antialiasing: true

                        onVisibleChanged: {
                            if (visible) {
                                pskInput.text = "";
                                Qt.callLater(() => {
                                    if (netDelegate.showPskRow) {
                                        pskInput.forceActiveFocus();
                                    }
                                });
                            }
                        }

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 6
                            anchors.topMargin: 4
                            anchors.bottomMargin: 4
                            spacing: 2

                            RowLayout {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 26
                                spacing: 6

                                Item {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: pskInput.text.length === 0
                                        text: "Password..."
                                        color: Theme.textMuted
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontXs
                                        textFormat: Text.PlainText
                                    }

                                    TextInput {
                                        id: pskInput
                                        anchors.fill: parent
                                        verticalAlignment: TextInput.AlignVCenter
                                        color: Theme.textPrimary
                                        selectionColor: Theme.accentSurface(wifiIsland.accent, 0.35)
                                        selectedTextColor: Theme.textPrimary
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontXs
                                        echoMode: TextInput.Password
                                        passwordCharacter: "•"
                                        passwordMaskDelay: 0
                                        clip: true

                                        Keys.onEscapePressed: event => {
                                            wifiIsland.closePasswordPrompt();
                                            event.accepted = true;
                                        }

                                        Keys.onReturnPressed: event => {
                                            if (pskInput.text.length > 0) {
                                                NetworkService.connectWifiWithPassword(netDelegate.modelData, pskInput.text);
                                                wifiIsland.closePasswordPrompt();
                                            }
                                            event.accepted = true;
                                        }

                                        Keys.onEnterPressed: event => {
                                            if (pskInput.text.length > 0) {
                                                NetworkService.connectWifiWithPassword(netDelegate.modelData, pskInput.text);
                                                wifiIsland.closePasswordPrompt();
                                            }
                                            event.accepted = true;
                                        }
                                    }
                                }

                                // Submit PSK
                                Rectangle {
                                    Layout.preferredWidth: 52
                                    Layout.preferredHeight: 22
                                    radius: 11
                                    color: Theme.accentSurface(wifiIsland.accent, 0.28)
                                    border.width: 1
                                    border.color: Theme.accentSurface(wifiIsland.accent, 0.70)

                                    Text {
                                        anchors.centerIn: parent
                                        text: "Join"
                                        color: wifiIsland.accent
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 9
                                        font.weight: Font.Bold
                                        textFormat: Text.PlainText
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (pskInput.text.length > 0) {
                                                NetworkService.connectWifiWithPassword(netDelegate.modelData, pskInput.text);
                                                wifiIsland.closePasswordPrompt();
                                            }
                                        }
                                    }
                                }

                                // Cancel PSK
                                Rectangle {
                                    Layout.preferredWidth: 22
                                    Layout.preferredHeight: 22
                                    radius: 11
                                    color: Theme.tileOffBg

                                    IconGlyph {
                                        anchors.centerIn: parent
                                        glyph: "\uf00d"
                                        color: Theme.textMuted
                                        size: 9
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: wifiIsland.closePasswordPrompt()
                                    }
                                }
                            }

                            Text {
                                visible: wifiIsland.passwordError.length > 0
                                Layout.fillWidth: true
                                text: wifiIsland.passwordError
                                color: Theme.critical
                                font.family: Theme.fontFamily
                                font.pixelSize: 9
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                            }
                        }
                    }
                }
            }

            // Pure-QML scroll thumb
            Rectangle {
                visible: wifiListView.visible && wifiListView.contentHeight > wifiListView.height + 1
                anchors.right: parent.right
                width: 2
                radius: 1
                y: Math.round(wifiListView.visibleArea.yPosition * parent.height)
                height: Math.max(20, Math.round(wifiListView.visibleArea.heightRatio * parent.height))
                color: Qt.rgba(1, 1, 1, 0.26)
            }

            // Empty / Disabled fallback
            Text {
                anchors.centerIn: parent
                visible: !wifiListView.visible
                text: {
                    if (!NetworkService.hasWifiDevice) return "No Wi-Fi adapter detected";
                    if (!wifiIsland.isOn) return "Wi-Fi is turned off";
                    return NetworkService.wifiScanning ? "Scanning for networks..." : "No networks found";
                }
                color: Theme.textMuted
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontXs
                textFormat: Text.PlainText
            }
        }
    }
}
