import QtQuick
import QtQuick.Layouts
import "../../core"
import "../../components"
import "../../services"

Item {
    id: ethIsland

    // Standard Reticle Island Contract
    property string stage: "minimal"
    property bool detached: false
    property var windowRef: null

    readonly property color accent: Theme.positive
    readonly property bool hasLink: NetworkService.ethernetHasLink
    readonly property bool isConnected: NetworkService.ethernetConnected
    readonly property string speedText: NetworkService.ethernetLinkSpeed > 0
        ? (NetworkService.ethernetLinkSpeed + " Mbps")
        : "--"
    readonly property string displayProfile: {
        if (NetworkService.ethernetProfileName.length > 0) {
            return NetworkService.ethernetProfileName;
        }
        if (NetworkService.ethNmProfile.length > 0) {
            return NetworkService.ethNmProfile;
        }
        return hasLink ? "Wired" : "No Cable";
    }

    implicitWidth: {
        if (stage === "expanded") return Theme.islandExpandedWidth;
        if (stage === "extended") return Theme.islandExtendedWidth;
        return Theme.islandMinimalSize;
    }

    implicitHeight: {
        if (stage === "expanded") return 194;
        if (stage === "extended") return Theme.islandExtendedHeight;
        return Theme.islandMinimalSize;
    }

    function maybeRefreshStats() {
        if (stage === "extended" || stage === "expanded") {
            NetworkService.refreshEthernetStats();
        }
    }

    Component.onCompleted: maybeRefreshStats()
    onStageChanged: maybeRefreshStats()

    // =========================================================================
    // STAGE 1: MINIMAL (32x32 Crisp 16px Positive Green Ethernet Symbol)
    // =========================================================================
    Item {
        id: minimalView
        visible: ethIsland.stage === "minimal"
        anchors.centerIn: parent
        width: Theme.islandMinimalSize
        height: Theme.islandMinimalSize

        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: ethIsland.hasLink
                ? Theme.accentSurface(ethIsland.accent, 0.16)
                : "transparent"
            border.width: ethIsland.hasLink ? 1.5 : 0
            border.color: Theme.accentSurface(ethIsland.accent, 0.60)
            antialiasing: true
        }

        IconGlyph {
            anchors.centerIn: parent
            glyph: "\udb80\ude00"
            color: (ethIsland.hasLink || ethIsland.isConnected)
                ? ethIsland.accent
                : Theme.tileOffIcon
            size: 16
        }
    }

    // =========================================================================
    // STAGE 2: EXTENDED (Hover — 260x110, Interface/Profile + Speed + IPv4)
    // =========================================================================
    ColumnLayout {
        id: extendedView
        visible: ethIsland.stage === "extended"
        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        anchors.topMargin: 12
        anchors.bottomMargin: 12
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            IconGlyph {
                Layout.preferredWidth: 18
                Layout.alignment: Qt.AlignVCenter
                glyph: "\udb80\ude00"
                color: ethIsland.hasLink ? ethIsland.accent : Theme.textMuted
                size: 16
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                Text {
                    Layout.fillWidth: true
                    text: ethIsland.displayProfile
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSm
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }

                Text {
                    Layout.fillWidth: true
                    text: NetworkService.ethernetInterface.length > 0
                        ? NetworkService.ethernetInterface
                        : "eth0"
                    color: Theme.textMuted
                    font.family: Theme.fontFamily
                    font.pixelSize: 9
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }
            }

            Text {
                text: ethIsland.speedText
                color: ethIsland.hasLink ? ethIsland.accent : Theme.textMuted
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontXs
                font.weight: Font.Bold
                textFormat: Text.PlainText
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 10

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
                    text: NetworkService.ethIp
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontXs
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }
            }

            ColumnLayout {
                Layout.preferredWidth: 86
                spacing: 2

                Text {
                    text: "STATUS"
                    color: Theme.textMuted
                    font.family: Theme.fontFamily
                    font.pixelSize: 9
                    textFormat: Text.PlainText
                }

                Text {
                    text: ethIsland.isConnected
                        ? "Connected"
                        : (ethIsland.hasLink ? "Link Up" : "Unplugged")
                    color: ethIsland.isConnected ? ethIsland.accent : Theme.textMuted
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontXs
                    font.weight: Font.Medium
                    textFormat: Text.PlainText
                }
            }
        }
    }

    // =========================================================================
    // STAGE 3: EXPANDED / DETACHED (2-Column Stats Grid + Wired Action Row)
    // =========================================================================
    ColumnLayout {
        id: expandedView
        visible: ethIsland.stage === "expanded"
        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        anchors.topMargin: 10
        anchors.bottomMargin: 10
        spacing: 10

        // 2-column stats grid: IPv4, Gateway, DNS, MAC, Link Speed, Interface
        GridLayout {
            Layout.fillWidth: true
            columns: 2
            columnSpacing: 12
            rowSpacing: 8

            // 1. IPv4
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                Text { text: "IPv4"; color: Theme.textMuted; font.family: Theme.fontFamily; font.pixelSize: 9; textFormat: Text.PlainText }
                Text { Layout.fillWidth: true; text: NetworkService.ethIp; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: Theme.fontXs; font.weight: Font.Medium; elide: Text.ElideRight; textFormat: Text.PlainText }
            }

            // 2. Gateway
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                Text { text: "GATEWAY"; color: Theme.textMuted; font.family: Theme.fontFamily; font.pixelSize: 9; textFormat: Text.PlainText }
                Text { Layout.fillWidth: true; text: NetworkService.ethGateway; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: Theme.fontXs; elide: Text.ElideRight; textFormat: Text.PlainText }
            }

            // 3. DNS
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                Text { text: "DNS"; color: Theme.textMuted; font.family: Theme.fontFamily; font.pixelSize: 9; textFormat: Text.PlainText }
                Text { Layout.fillWidth: true; text: NetworkService.ethDns; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: Theme.fontXs; elide: Text.ElideRight; textFormat: Text.PlainText }
            }

            // 4. MAC Address
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                Text { text: "MAC"; color: Theme.textMuted; font.family: Theme.fontFamily; font.pixelSize: 9; textFormat: Text.PlainText }
                Text { Layout.fillWidth: true; text: NetworkService.ethMac; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: Theme.fontXs; elide: Text.ElideRight; textFormat: Text.PlainText }
            }

            // 5. Link Speed
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                Text { text: "LINK SPEED"; color: Theme.textMuted; font.family: Theme.fontFamily; font.pixelSize: 9; textFormat: Text.PlainText }
                Text { Layout.fillWidth: true; text: ethIsland.speedText; color: ethIsland.accent; font.family: Theme.fontFamily; font.pixelSize: Theme.fontXs; font.weight: Font.Bold; elide: Text.ElideRight; textFormat: Text.PlainText }
            }

            // 6. Interface
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                Text { text: "INTERFACE"; color: Theme.textMuted; font.family: Theme.fontFamily; font.pixelSize: 9; textFormat: Text.PlainText }
                Text { Layout.fillWidth: true; text: NetworkService.ethernetInterface || "--"; color: Theme.textPrimary; font.family: Theme.fontFamily; font.pixelSize: Theme.fontXs; elide: Text.ElideRight; textFormat: Text.PlainText }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Theme.borderHairline
        }

        // Bottom settings & action row: Connect/Disconnect + Renew DHCP + NM Editor
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 32
            spacing: 6

            // Connect / Disconnect toggle pill
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 30
                radius: 15
                opacity: ethIsland.hasLink ? 1.0 : 0.45
                color: ethIsland.isConnected
                    ? Theme.accentSurface(ethIsland.accent, 0.22)
                    : Theme.tileOffBg
                border.width: 1
                border.color: ethIsland.isConnected
                    ? Theme.accentSurface(ethIsland.accent, 0.65)
                    : Theme.borderHairline
                antialiasing: true

                Text {
                    anchors.centerIn: parent
                    text: ethIsland.isConnected ? "Disconnect" : "Connect"
                    color: ethIsland.isConnected ? ethIsland.accent : Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontXs
                    font.weight: Font.Medium
                    textFormat: Text.PlainText
                }

                MouseArea {
                    anchors.fill: parent
                    enabled: ethIsland.hasLink && !NetworkService.ethActionBusy
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: {
                        if (ethIsland.isConnected) {
                            NetworkService.disconnectEthernet();
                        } else {
                            NetworkService.connectEthernet();
                        }
                    }
                }
            }

            // Renew DHCP button
            Rectangle {
                Layout.preferredWidth: 92
                Layout.preferredHeight: 30
                radius: 15
                opacity: ethIsland.hasLink ? 1.0 : 0.45
                color: dhcpArea.containsMouse ? Qt.rgba(1, 1, 1, 0.11) : Theme.tileOffBg
                border.width: 1
                border.color: Theme.borderHairline
                antialiasing: true

                Text {
                    anchors.centerIn: parent
                    text: NetworkService.ethActionBusy ? "..." : "Renew DHCP"
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    textFormat: Text.PlainText
                }

                MouseArea {
                    id: dhcpArea
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: ethIsland.hasLink && !NetworkService.ethActionBusy
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: NetworkService.renewEthernetDhcp()
                }
            }

            // NM Editor button (deep static-IP / VLAN config)
            Rectangle {
                Layout.preferredWidth: 74
                Layout.preferredHeight: 30
                radius: 15
                color: nmArea.containsMouse ? Qt.rgba(1, 1, 1, 0.11) : Theme.tileOffBg
                border.width: 1
                border.color: Theme.borderHairline
                antialiasing: true

                Text {
                    anchors.centerIn: parent
                    text: "NM Edit"
                    color: Theme.textMuted
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    textFormat: Text.PlainText
                }

                MouseArea {
                    id: nmArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: NetworkService.openNmConnectionEditor()
                }
            }
        }
    }
}
