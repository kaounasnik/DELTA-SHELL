import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import "../../core"
import "../../components"
import "../../services"
import "../components"

ColumnLayout {
    id: page

    property Item overlayHost: null

    // Inline password prompt state for available networks
    property var passwordNetwork: null
    property string passwordSsid: ""
    property string passwordError: ""
    property bool showPskText: false

    // Inline hidden network join form state
    property bool hiddenFormOpen: false
    property bool showHiddenPskText: false

    readonly property bool isOn: NetworkService.wifiEnabled
    readonly property bool isConnected: NetworkService.wifiConnected
    readonly property var st: SettingsService.wifiStatus

    Layout.fillWidth: true
    spacing: 20

    function openPasswordFor(network) {
        if (!network) return;
        passwordNetwork = network;
        passwordSsid = network.name || "";
        passwordError = "";
        showPskText = false;
    }

    function closePasswordPrompt() {
        passwordNetwork = null;
        passwordSsid = "";
        passwordError = "";
        showPskText = false;
    }

    Connections {
        target: NetworkService

        function onPasswordRequired(network) {
            if (SettingsService.windowOpen && SettingsService.activeCategoryId === "wifi" && network) {
                page.openPasswordFor(network);
            }
        }

        function onLastWifiErrorChanged() {
            if (NetworkService.lastWifiError.length > 0
                && NetworkService.lastWifiErrorSsid === page.passwordSsid) {
                page.passwordError = NetworkService.lastWifiError;
            }
        }
    }

    // Crisp monochrome SF Wi-Fi strength glyph
    component MiniWifiIcon: Item {
        id: miniWifi
        property int signalPct: 100
        property color activeColor: Theme.toggleActiveBlue
        property color dimColor: Qt.rgba(1, 1, 1, 0.22)
        property real iconSize: 16

        readonly property real u: iconSize / 24.0
        readonly property int bars: signalPct <= 25 ? 1 : (signalPct <= 55 ? 2 : (signalPct <= 80 ? 3 : 4))

        implicitWidth: iconSize
        implicitHeight: iconSize
        width: iconSize
        height: iconSize

        Shape {
            anchors.centerIn: parent
            width: miniWifi.iconSize
            height: miniWifi.iconSize
            preferredRendererType: Shape.CurveRenderer
            antialiasing: true

            ShapePath {
                fillColor: "transparent"
                strokeColor: miniWifi.bars >= 4 ? miniWifi.activeColor : miniWifi.dimColor
                strokeWidth: 2.3 * miniWifi.u
                capStyle: ShapePath.RoundCap
                PathAngleArc {
                    centerX: 12 * miniWifi.u; centerY: 18.6 * miniWifi.u
                    radiusX: 13.0 * miniWifi.u; radiusY: 13.0 * miniWifi.u
                    startAngle: -135; sweepAngle: 90
                }
            }
            ShapePath {
                fillColor: "transparent"
                strokeColor: miniWifi.bars >= 3 ? miniWifi.activeColor : miniWifi.dimColor
                strokeWidth: 2.3 * miniWifi.u
                capStyle: ShapePath.RoundCap
                PathAngleArc {
                    centerX: 12 * miniWifi.u; centerY: 18.6 * miniWifi.u
                    radiusX: 8.8 * miniWifi.u; radiusY: 8.8 * miniWifi.u
                    startAngle: -135; sweepAngle: 90
                }
            }
            ShapePath {
                fillColor: "transparent"
                strokeColor: miniWifi.bars >= 2 ? miniWifi.activeColor : miniWifi.dimColor
                strokeWidth: 2.3 * miniWifi.u
                capStyle: ShapePath.RoundCap
                PathAngleArc {
                    centerX: 12 * miniWifi.u; centerY: 18.6 * miniWifi.u
                    radiusX: 4.8 * miniWifi.u; radiusY: 4.8 * miniWifi.u
                    startAngle: -135; sweepAngle: 90
                }
            }
            ShapePath {
                fillColor: miniWifi.bars >= 1 ? miniWifi.activeColor : miniWifi.dimColor
                strokeColor: "transparent"
                PathAngleArc {
                    centerX: 12 * miniWifi.u; centerY: 18.6 * miniWifi.u
                    radiusX: 1.85 * miniWifi.u; radiusY: 1.85 * miniWifi.u
                    startAngle: 0; sweepAngle: 360
                }
            }
        }
    }

    // =========================================================================
    // 1. WI-FI RADIO + CONNECTED NETWORK HERO
    // =========================================================================
    SettingsGroup {
        title: "Wireless"

        SettingsRow {
            title: "Wi-Fi"
            settingKey: "wifi-radio"
            subtitle: {
                if (!NetworkService.hasWifiDevice) return "No wireless hardware detected";
                if (!page.isOn) return "Radio disabled";
                if (page.isConnected) return "Connected to " + NetworkService.wifiSsid;
                return "Not connected";
            }

            SettingsToggle {
                checked: page.isOn
                enabled: NetworkService.hasWifiDevice
                onToggled: next => NetworkService.setWifiEnabled(next)
            }
        }

        // Connected network hero row
        SettingsRow {
            visible: page.isOn && page.isConnected
            settingKey: "wifi-connected"
            minRowHeight: 56
            title: NetworkService.wifiSsid || page.st.ssid || "Connected"
            subtitle: {
                const parts = [];
                parts.push(NetworkService.wifiSignalPercent + "% signal");
                if (page.st.band && page.st.band !== "--") parts.push(page.st.band);
                const sec = (page.st.security && page.st.security !== "--") ? page.st.security : NetworkService.wifiSecurity;
                if (sec && sec !== "--") parts.push(sec);
                return parts.join(" · ");
            }

            leading: [
                Rectangle {
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    radius: 16
                    color: Theme.accentSurface(Theme.toggleActiveBlue, 0.20)
                    antialiasing: true

                    MiniWifiIcon {
                        anchors.centerIn: parent
                        iconSize: 17
                        signalPct: NetworkService.wifiSignalPercent
                        activeColor: Theme.toggleActiveBlue
                    }
                }
            ]

            Rectangle {
                Layout.preferredWidth: discTxt.implicitWidth + 22
                Layout.preferredHeight: 28
                radius: 8
                color: discArea.containsMouse ? Theme.accentSurface(Theme.critical, 0.24) : Qt.rgba(1, 1, 1, 0.08)
                antialiasing: true

                Behavior on color {
                    ColorAnimation { duration: Theme.scaledDuration(140); easing.type: Easing.OutCubic }
                }

                Text {
                    id: discTxt
                    anchors.centerIn: parent
                    text: "Disconnect"
                    color: discArea.containsMouse ? Theme.critical : Qt.rgba(1, 1, 1, 0.88)
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    textFormat: Text.PlainText
                }

                MouseArea {
                    id: discArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: NetworkService.disconnectWifi()
                }
            }
        }
    }

    // =========================================================================
    // 2. LIVE LINK TELEMETRY TABLE
    // =========================================================================
    SettingsGroup {
        title: "Connection Details"
        visible: page.isOn && page.isConnected

        headerAction: [
            Rectangle {
                Layout.preferredWidth: detRefTxt.implicitWidth + 16
                Layout.preferredHeight: 22
                radius: 6
                color: detRefArea.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.06)
                antialiasing: true

                Text {
                    id: detRefTxt
                    anchors.centerIn: parent
                    text: SettingsService.wifiDetailsLoading ? "Updating..." : "Refresh"
                    color: Qt.rgba(1, 1, 1, 0.72)
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.weight: Font.Medium
                    textFormat: Text.PlainText
                }

                MouseArea {
                    id: detRefArea
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: !SettingsService.wifiDetailsLoading
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: {
                        NetworkService.refreshWifiStats();
                        SettingsService.refreshWifiDetails();
                    }
                }
            }
        ]

        SettingsRow {
            title: "IPv4 Address"
            settingKey: "wifi-ipv4"
            copyable: true
            copyPayload: (page.st.ipv4 && page.st.ipv4 !== "--") ? page.st.ipv4 : NetworkService.wifiIp
            valueText: (page.st.ipv4Cidr && page.st.ipv4Cidr !== "--") ? page.st.ipv4Cidr : NetworkService.wifiIp
        }

        SettingsRow {
            title: "Router / Gateway"
            settingKey: "wifi-gateway"
            copyable: true
            valueText: (page.st.gateway && page.st.gateway !== "--") ? page.st.gateway : NetworkService.wifiGateway
        }

        SettingsRow {
            title: "DNS Servers"
            settingKey: "wifi-dns"
            copyable: true
            valueText: (page.st.dns && page.st.dns !== "--") ? page.st.dns : NetworkService.wifiDns
        }

        SettingsRow {
            title: "IPv6 Address"
            settingKey: "wifi-ipv6"
            copyable: true
            valueText: page.st.ipv6 || "--"
        }

        SettingsRow {
            title: "MAC Address"
            settingKey: "wifi-mac"
            copyable: true
            valueText: (page.st.mac && page.st.mac !== "--") ? page.st.mac : NetworkService.wifiMac
        }

        SettingsRow {
            title: "Frequency & Channel"
            settingKey: "wifi-band"
            valueText: (page.st.freqMhz > 0)
                ? (page.st.band + " · Ch " + page.st.channel + " (" + page.st.freqMhz + " MHz)")
                : "--"
        }

        SettingsRow {
            title: "Link Speed"
            settingKey: "wifi-rate"
            valueText: page.st.linkRate || "--"
        }

        SettingsRow {
            title: "Interface & BSSID"
            settingKey: "wifi-bssid"
            copyable: page.st.bssid && page.st.bssid !== "--"
            copyPayload: page.st.bssid || ""
            valueText: (page.st.interface || NetworkService.wifiInterface || "--")
                + ((page.st.bssid && page.st.bssid !== "--") ? (" · " + page.st.bssid) : "")
        }

        SettingsRow {
            title: "MTU & Metered"
            valueText: (page.st.mtu || "--") + " · Metered: " + (page.st.metered || "Unknown")
        }
    }

    // =========================================================================
    // 3. AVAILABLE NETWORKS (LIVE SCAN + INLINE PASSWORD ENTRY)
    // =========================================================================
    SettingsGroup {
        title: "Available Networks"
        visible: NetworkService.hasWifiDevice && page.isOn

        headerAction: [
            Rectangle {
                Layout.preferredWidth: scanBtnRow.implicitWidth + 18
                Layout.preferredHeight: 24
                radius: 7
                color: scanBtnArea.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.07)
                antialiasing: true

                RowLayout {
                    id: scanBtnRow
                    anchors.centerIn: parent
                    spacing: 5

                    IconGlyph {
                        glyph: "\uf021"
                        color: NetworkService.wifiScanning ? Theme.toggleActiveBlue : Qt.rgba(1, 1, 1, 0.72)
                        size: 10

                        RotationAnimator on rotation {
                            running: NetworkService.wifiScanning
                                && SettingsService.windowOpen
                                && SettingsService.activeCategoryId === "wifi"
                            from: 0
                            to: 360
                            duration: 1100
                            loops: Animation.Infinite
                        }
                    }

                    Text {
                        text: NetworkService.wifiScanning ? "Scanning" : "Scan"
                        color: NetworkService.wifiScanning ? Theme.toggleActiveBlue : Qt.rgba(1, 1, 1, 0.85)
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.weight: Font.Medium
                        textFormat: Text.PlainText
                    }
                }

                MouseArea {
                    id: scanBtnArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        NetworkService.stopWifiScan();
                        NetworkService.startWifiScan();
                    }
                }
            }
        ]

        // Quiet empty state while scanning
        SettingsRow {
            visible: NetworkService.availableWifiNetworks.length === 0
            title: NetworkService.wifiScanning ? "Scanning for nearby networks..." : "No networks found"
            subtitle: "Click Scan to search for wireless access points"
            showDivider: false
        }

        Repeater {
            model: NetworkService.availableWifiNetworks

            delegate: ColumnLayout {
                id: availDelegate

                required property var modelData
                required property int index

                readonly property string ssid: modelData.name || ""
                readonly property bool isConn: modelData.connected === true
                readonly property bool isKnown: modelData.known === true
                readonly property bool isChanging: modelData.stateChanging === true
                readonly property bool isSecured: NetworkService.isNetworkSecured(modelData)
                readonly property int sigPct: NetworkService.signalPercentFor(modelData)
                readonly property bool showPskRow: page.passwordSsid === ssid && ssid.length > 0
                readonly property bool isLast: index === NetworkService.availableWifiNetworks.length - 1

                Layout.fillWidth: true
                spacing: 0

                SettingsRow {
                    title: availDelegate.ssid
                    subtitle: {
                        const meta = [];
                        if (availDelegate.isConn) meta.push("Connected");
                        else if (availDelegate.isKnown) meta.push("Known");
                        meta.push(NetworkService.formatSecurity(availDelegate.modelData.security));
                        meta.push(availDelegate.sigPct + "%");
                        return meta.join(" · ");
                    }
                    showDivider: !availDelegate.showPskRow && !availDelegate.isLast
                    isLastInGroup: availDelegate.isLast && !availDelegate.showPskRow

                    leading: [
                        MiniWifiIcon {
                            iconSize: 16
                            signalPct: availDelegate.sigPct
                            activeColor: availDelegate.isConn ? Theme.toggleActiveBlue : Qt.rgba(1, 1, 1, 0.82)
                        }
                    ]

                    // Lock badge
                    IconGlyph {
                        visible: availDelegate.isSecured
                        glyph: "\uf023"
                        color: Qt.rgba(1, 1, 1, 0.42)
                        size: 10
                    }

                    // Connect / Disconnect button
                    Rectangle {
                        Layout.preferredWidth: Math.max(76, netActTxt.implicitWidth + 20)
                        Layout.preferredHeight: 26
                        radius: 7
                        color: availDelegate.isConn
                            ? Theme.accentSurface(Theme.toggleActiveBlue, 0.22)
                            : (netActArea.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.08))
                        antialiasing: true

                        Text {
                            id: netActTxt
                            anchors.centerIn: parent
                            text: availDelegate.isChanging
                                ? "Working..."
                                : (availDelegate.isConn ? "Disconnect" : "Connect")
                            color: availDelegate.isConn ? Theme.toggleActiveBlue : Qt.rgba(1, 1, 1, 0.90)
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            font.weight: Font.Medium
                            textFormat: Text.PlainText
                        }

                        MouseArea {
                            id: netActArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (availDelegate.isConn) {
                                    NetworkService.disconnectWifi(availDelegate.modelData);
                                } else if (availDelegate.isSecured && !availDelegate.isKnown) {
                                    page.openPasswordFor(availDelegate.modelData);
                                } else {
                                    NetworkService.connectWifi(availDelegate.modelData);
                                }
                            }
                        }
                    }
                }

                // Inline Password Entry Drawer (zero Wayland popups)
                Item {
                    visible: availDelegate.showPskRow
                    Layout.fillWidth: true
                    Layout.preferredHeight: pskBox.implicitHeight + 12

                    Rectangle {
                        id: pskBox
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        anchors.verticalCenter: parent.verticalCenter
                        implicitHeight: pskCol.implicitHeight + 16
                        radius: 10
                        color: Qt.rgba(1, 1, 1, 0.05)
                        border.width: 1
                        border.color: page.passwordError.length > 0
                            ? Theme.critical
                            : Theme.accentSurface(Theme.toggleActiveBlue, 0.50)
                        antialiasing: true

                        onVisibleChanged: {
                            if (visible) {
                                pskField.text = "";
                                Qt.callLater(() => {
                                    if (availDelegate.showPskRow) {
                                        pskField.forceActiveFocus();
                                    }
                                });
                            }
                        }

                        ColumnLayout {
                            id: pskCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 6

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 30
                                    radius: 7
                                    color: Qt.rgba(0, 0, 0, 0.32)
                                    border.width: 1
                                    border.color: pskField.activeFocus
                                        ? Theme.accentSurface(Theme.toggleActiveBlue, 0.72)
                                        : Qt.rgba(1, 1, 1, 0.10)

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 8
                                        spacing: 6

                                        Item {
                                            Layout.fillWidth: true
                                            Layout.fillHeight: true

                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                visible: pskField.text.length === 0
                                                text: "Enter password for " + availDelegate.ssid
                                                color: Qt.rgba(1, 1, 1, 0.38)
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 12
                                                elide: Text.ElideRight
                                                textFormat: Text.PlainText
                                            }

                                            TextInput {
                                                id: pskField
                                                anchors.fill: parent
                                                verticalAlignment: TextInput.AlignVCenter
                                                color: "#FFFFFF"
                                                selectionColor: Theme.accentSurface(Theme.toggleActiveBlue, 0.40)
                                                selectedTextColor: "#FFFFFF"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 12
                                                echoMode: page.showPskText ? TextInput.Normal : TextInput.Password
                                                passwordCharacter: "•"
                                                clip: true

                                                Keys.onEscapePressed: event => {
                                                    page.closePasswordPrompt();
                                                    event.accepted = true;
                                                }
                                                Keys.onReturnPressed: event => {
                                                    if (pskField.text.length > 0) {
                                                        NetworkService.connectWifiWithPassword(availDelegate.modelData, pskField.text);
                                                        page.closePasswordPrompt();
                                                    }
                                                    event.accepted = true;
                                                }
                                            }
                                        }

                                        // Show/Hide password toggle
                                        Text {
                                            text: page.showPskText ? "Hide" : "Show"
                                            color: eyeArea.containsMouse ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.55)
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 10
                                            font.weight: Font.Medium
                                            textFormat: Text.PlainText

                                            MouseArea {
                                                id: eyeArea
                                                anchors.fill: parent
                                                anchors.margins: -4
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: page.showPskText = !page.showPskText
                                            }
                                        }
                                    }
                                }

                                Rectangle {
                                    Layout.preferredWidth: 56
                                    Layout.preferredHeight: 30
                                    radius: 7
                                    color: Theme.toggleActiveBlue
                                    opacity: pskField.text.length > 0 ? 1.0 : 0.45
                                    antialiasing: true

                                    Text {
                                        anchors.centerIn: parent
                                        text: "Join"
                                        color: "#FFFFFF"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                        font.weight: Font.DemiBold
                                        textFormat: Text.PlainText
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        enabled: pskField.text.length > 0
                                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                        onClicked: {
                                            NetworkService.connectWifiWithPassword(availDelegate.modelData, pskField.text);
                                            page.closePasswordPrompt();
                                        }
                                    }
                                }

                                Rectangle {
                                    Layout.preferredWidth: 58
                                    Layout.preferredHeight: 30
                                    radius: 7
                                    color: cancelPskArea.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.08)
                                    antialiasing: true

                                    Text {
                                        anchors.centerIn: parent
                                        text: "Cancel"
                                        color: Qt.rgba(1, 1, 1, 0.80)
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                        textFormat: Text.PlainText
                                    }

                                    MouseArea {
                                        id: cancelPskArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: page.closePasswordPrompt()
                                    }
                                }
                            }

                            Text {
                                visible: page.passwordError.length > 0
                                text: page.passwordError
                                color: Theme.critical
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                textFormat: Text.PlainText
                            }
                        }
                    }

                    Rectangle {
                        visible: !availDelegate.isLast
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        anchors.bottom: parent.bottom
                        height: 1
                        color: Qt.rgba(1, 1, 1, 0.07)
                    }
                }
            }
        }
    }

    // =========================================================================
    // 4. OTHER / HIDDEN NETWORK
    // =========================================================================
    SettingsGroup {
        title: "Other Network"
        visible: NetworkService.hasWifiDevice && page.isOn

        SettingsRow {
            title: "Join Hidden Network"
            settingKey: "wifi-hidden"
            subtitle: "Connect manually to an SSID that does not broadcast"
            interactive: true
            showDivider: page.hiddenFormOpen
            onClicked: page.hiddenFormOpen = !page.hiddenFormOpen

            Text {
                text: page.hiddenFormOpen ? "Hide" : "Configure"
                color: Theme.toggleActiveBlue
                font.family: Theme.fontFamily
                font.pixelSize: 12
                font.weight: Font.Medium
                textFormat: Text.PlainText
            }
        }

        Item {
            visible: page.hiddenFormOpen
            Layout.fillWidth: true
            Layout.preferredHeight: hiddenCol.implicitHeight + 24

            ColumnLayout {
                id: hiddenCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 32
                        radius: 8
                        color: Qt.rgba(0, 0, 0, 0.30)
                        border.width: 1
                        border.color: hiddenSsidInput.activeFocus
                            ? Theme.accentSurface(Theme.toggleActiveBlue, 0.72)
                            : Qt.rgba(1, 1, 1, 0.10)

                        Item {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: hiddenSsidInput.text.length === 0
                                text: "Network SSID..."
                                color: Qt.rgba(1, 1, 1, 0.38)
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                textFormat: Text.PlainText
                            }

                            TextInput {
                                id: hiddenSsidInput
                                anchors.fill: parent
                                verticalAlignment: TextInput.AlignVCenter
                                color: "#FFFFFF"
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                clip: true
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 32
                        radius: 8
                        color: Qt.rgba(0, 0, 0, 0.30)
                        border.width: 1
                        border.color: hiddenPwInput.activeFocus
                            ? Theme.accentSurface(Theme.toggleActiveBlue, 0.72)
                            : Qt.rgba(1, 1, 1, 0.10)

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 8
                            spacing: 6

                            Item {
                                Layout.fillWidth: true
                                Layout.fillHeight: true

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: hiddenPwInput.text.length === 0
                                    text: "Password (optional)..."
                                    color: Qt.rgba(1, 1, 1, 0.38)
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 12
                                    textFormat: Text.PlainText
                                }

                                TextInput {
                                    id: hiddenPwInput
                                    anchors.fill: parent
                                    verticalAlignment: TextInput.AlignVCenter
                                    color: "#FFFFFF"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 12
                                    echoMode: page.showHiddenPskText ? TextInput.Normal : TextInput.Password
                                    passwordCharacter: "•"
                                    clip: true
                                }
                            }

                            Text {
                                text: page.showHiddenPskText ? "Hide" : "Show"
                                color: hiddenEyeArea.containsMouse ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.52)
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                font.weight: Font.Medium
                                textFormat: Text.PlainText

                                MouseArea {
                                    id: hiddenEyeArea
                                    anchors.fill: parent
                                    anchors.margins: -4
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: page.showHiddenPskText = !page.showHiddenPskText
                                }
                            }
                        }
                    }

                    Rectangle {
                        Layout.preferredWidth: 74
                        Layout.preferredHeight: 32
                        radius: 8
                        color: Theme.toggleActiveBlue
                        opacity: (hiddenSsidInput.text.trim().length > 0 && !SettingsService.wifiActionBusy) ? 1.0 : 0.45
                        antialiasing: true

                        Text {
                            anchors.centerIn: parent
                            text: SettingsService.wifiActionBusy ? "..." : "Connect"
                            color: "#FFFFFF"
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            textFormat: Text.PlainText
                        }

                        MouseArea {
                            anchors.fill: parent
                            enabled: hiddenSsidInput.text.trim().length > 0 && !SettingsService.wifiActionBusy
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: {
                                SettingsService.connectHiddenWifi(hiddenSsidInput.text.trim(), hiddenPwInput.text);
                            }
                        }
                    }
                }

                Text {
                    visible: SettingsService.wifiActionError.length > 0 || SettingsService.wifiActionStatus.length > 0
                    text: SettingsService.wifiActionError.length > 0
                        ? SettingsService.wifiActionError
                        : SettingsService.wifiActionStatus
                    color: SettingsService.wifiActionError.length > 0 ? Theme.critical : Theme.telemetry
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                    textFormat: Text.PlainText
                }
            }
        }
    }

    // =========================================================================
    // 5. SAVED NETWORKS MANAGER (AUTOCONNECT + FORGET)
    // =========================================================================
    SettingsGroup {
        title: "Saved Networks"

        SettingsRow {
            visible: SettingsService.savedWifiNetworks.length === 0
            title: SettingsService.wifiDetailsLoading ? "Loading saved profiles..." : "No saved Wi-Fi networks"
            showDivider: false
        }

        Repeater {
            model: SettingsService.savedWifiNetworks

            delegate: SettingsRow {
                required property var modelData
                required property int index

                title: modelData.name || "Unnamed Profile"
                settingKey: index === 0 ? "wifi-saved" : ""
                subtitle: modelData.active ? "Active connection" : ("Last used: " + (modelData.lastUsed || "Never"))
                isLastInGroup: index === SettingsService.savedWifiNetworks.length - 1

                Text {
                    text: "Auto-Connect"
                    color: Qt.rgba(1, 1, 1, 0.48)
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    textFormat: Text.PlainText
                }

                SettingsToggle {
                    checked: modelData.autoconnect === true
                    enabled: !SettingsService.wifiActionBusy
                    onToggled: next => SettingsService.setSavedWifiAutoconnect(modelData.uuid, next)
                }

                Rectangle {
                    Layout.preferredWidth: forgetLbl.implicitWidth + 18
                    Layout.preferredHeight: 26
                    radius: 7
                    color: forgetBtnArea.containsMouse ? Theme.accentSurface(Theme.critical, 0.24) : Qt.rgba(1, 1, 1, 0.07)
                    antialiasing: true

                    Behavior on color {
                        ColorAnimation { duration: Theme.scaledDuration(130); easing.type: Easing.OutCubic }
                    }

                    Text {
                        id: forgetLbl
                        anchors.centerIn: parent
                        text: "Forget"
                        color: forgetBtnArea.containsMouse ? Theme.critical : Qt.rgba(1, 1, 1, 0.78)
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        textFormat: Text.PlainText
                    }

                    MouseArea {
                        id: forgetBtnArea
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: !SettingsService.wifiActionBusy
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: SettingsService.forgetSavedWifi(modelData.uuid)
                    }
                }
            }
        }
    }
}
