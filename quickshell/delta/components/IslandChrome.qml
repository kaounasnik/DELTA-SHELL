import QtQuick
import QtQuick.Layouts
import "../core"
import "../services"

Item {
    id: chrome

    required property string islandId
    property string title: ""
    property string icon: ""
    property color accentColor: Theme.neutral
    property bool detached: false
    property string stage: "expanded"
    property var windowRef: null

    signal collapseRequested()

    implicitHeight: 28
    implicitWidth: chromeRow.implicitWidth

    RowLayout {
        id: chromeRow
        anchors.fill: parent
        spacing: 6

        // Left identity & drag handle (drag active strictly when detached)
        Item {
            id: dragHandle
            Layout.fillWidth: true
            Layout.fillHeight: true
            implicitWidth: headerIdentity.implicitWidth + 8

            RowLayout {
                id: headerIdentity
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                spacing: 6

                Rectangle {
                    width: 20
                    height: 20
                    radius: 10
                    color: Theme.accentSurface(chrome.accentColor, 0.2)

                    TimerGaugeIcon {
                        visible: chrome.islandId === "timer" || chrome.islandId === "countdown"
                        anchors.centerIn: parent
                        iconSize: 13
                        strokeWidth: 1.7
                        iconColor: chrome.accentColor
                    }

                    VoiceRecIcon {
                        visible: chrome.islandId === "voicerec"
                        anchors.centerIn: parent
                        iconSize: 13
                        iconColor: chrome.accentColor
                    }

                    VideoCameraIcon {
                        visible: chrome.islandId === "videorec"
                        anchors.centerIn: parent
                        iconSize: 13
                        iconColor: chrome.accentColor
                    }

                    Rectangle {
                        visible: chrome.islandId === "prodgrid"
                        anchors.centerIn: parent
                        width: 10
                        height: 10
                        radius: 3
                        color: chrome.accentColor
                        antialiasing: true
                    }

                    SpiderWebIcon {
                        visible: chrome.islandId === "prodspider"
                        anchors.centerIn: parent
                        iconSize: 13
                        strokeWidth: 1.7
                        iconColor: chrome.accentColor
                    }

                    BluetoothDeviceIcon {
                        visible: chrome.islandId === "btdevices"
                        anchors.centerIn: parent
                        deviceType: BluetoothService.connectedCount > 0
                            ? BluetoothService.classifyDevice(BluetoothService.connectedDevices[0])
                            : "earbuds"
                        iconSize: 13
                        iconColor: chrome.accentColor
                    }

                    WeatherIcon {
                        visible: chrome.islandId === "weather"
                        anchors.centerIn: parent
                        wmoCode: WeatherService.hasData ? WeatherService.current.code : 2
                        isDay: WeatherService.hasData ? WeatherService.current.isDay : true
                        iconSize: 14
                    }

                    IssIcon {
                        visible: chrome.islandId === "iss"
                        anchors.centerIn: parent
                        mode: "glyph"
                        iconSize: 8
                        glyphColor: chrome.accentColor
                    }

                    AntigravityLogo {
                        visible: chrome.islandId === "antigravity"
                        anchors.centerIn: parent
                        iconSize: 13
                    }

                    PackageBoxIcon {
                        visible: chrome.islandId === "packages"
                        anchors.centerIn: parent
                        iconSize: 13
                        iconColor: chrome.accentColor
                    }

                    Canvas {
                        visible: chrome.islandId === "pacman"
                        anchors.centerIn: parent
                        width: 12
                        height: 12
                        renderStrategy: Canvas.Cooperative
                        onVisibleChanged: if (visible) requestPaint()
                        onPaint: {
                            const ctx = getContext("2d");
                            ctx.clearRect(0, 0, width, height);
                            ctx.fillStyle = chrome.accentColor;
                            ctx.beginPath();
                            ctx.moveTo(6, 6);
                            ctx.arc(6, 6, 5.2, 0.22 * Math.PI, 1.78 * Math.PI, false);
                            ctx.closePath();
                            ctx.fill();
                        }
                    }

                    Canvas {
                        visible: chrome.islandId === "dino"
                        anchors.centerIn: parent
                        width: 14
                        height: 14
                        renderStrategy: Canvas.Cooperative
                        onVisibleChanged: if (visible) requestPaint()
                        onPaint: {
                            const ctx = getContext("2d");
                            ctx.clearRect(0, 0, width, height);
                            ctx.imageSmoothingEnabled = false;
                            ctx.fillStyle = chrome.accentColor;
                            const rows = [
                                "     ##### ",
                                "    ###### ",
                                "    # #### ",
                                "    #####  ",
                                "    ###    ",
                                "#  #####   ",
                                "## ######  ",
                                "########   ",
                                " ######    ",
                                "  ####     ",
                                "  #  #     ",
                                "  #  #     "
                            ];
                            for (let r = 0; r < rows.length; ++r) {
                                for (let c = 0; c < rows[r].length; ++c) {
                                    if (rows[r].charAt(c) === "#") {
                                        ctx.fillRect(1 + c, 1 + r, 1, 1);
                                    }
                                }
                            }
                        }
                    }

                    Canvas {
                        visible: chrome.islandId === "tetris"
                        anchors.centerIn: parent
                        width: 14
                        height: 14
                        renderStrategy: Canvas.Cooperative
                        onVisibleChanged: if (visible) requestPaint()
                        onPaint: {
                            const ctx = getContext("2d");
                            ctx.clearRect(0, 0, width, height);
                            const cells = [[1, 0], [0, 1], [1, 1], [2, 1]];
                            const sz = 4;
                            const ox = 1;
                            const oy = 3;
                            for (let i = 0; i < cells.length; ++i) {
                                ctx.fillStyle = (i === 0) ? chrome.accentColor : "#BF5AF2";
                                ctx.fillRect(ox + cells[i][0] * sz + 0.4, oy + cells[i][1] * sz + 0.4, sz - 0.8, sz - 0.8);
                            }
                        }
                    }

                    IconGlyph {
                        visible: chrome.islandId !== "timer"
                            && chrome.islandId !== "countdown"
                            && chrome.islandId !== "voicerec"
                            && chrome.islandId !== "videorec"
                            && chrome.islandId !== "prodgrid"
                            && chrome.islandId !== "prodspider"
                            && chrome.islandId !== "btdevices"
                            && chrome.islandId !== "weather"
                            && chrome.islandId !== "iss"
                            && chrome.islandId !== "antigravity"
                            && chrome.islandId !== "packages"
                            && chrome.islandId !== "dino"
                            && chrome.islandId !== "pacman"
                            && chrome.islandId !== "tetris"
                        anchors.centerIn: parent
                        glyph: chrome.icon
                        color: chrome.accentColor
                        size: Theme.fontSm
                    }
                }

                Text {
                    text: chrome.title
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSm
                    font.weight: Font.Medium
                    textFormat: Text.PlainText
                }

                // Subtle grip hint when detached
                IconGlyph {
                    visible: chrome.detached
                    glyph: "\uf142"
                    color: Theme.textMuted
                    size: Theme.fontXs
                }
            }

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton
                cursorShape: chrome.detached ? Qt.SizeAllCursor : Qt.PointingHandCursor

                onPressed: mouse => {
                    if (chrome.detached && chrome.windowRef && chrome.windowRef.startSystemMove) {
                        // Invoked synchronously inside onPressed so Wayland gets a valid serial
                        chrome.windowRef.startSystemMove();
                    }
                }

                onClicked: {
                    if (!chrome.detached) {
                        chrome.collapseRequested();
                    }
                }
            }
        }

        // Action buttons
        RowLayout {
            id: actionRow
            spacing: 4

            // Docked: Pin Extended
            ChromeButton {
                visible: !chrome.detached && IslandRegistry.supportsStage(chrome.islandId, "extended")
                glyph: "\uf08d"
                badgeText: "E"
                hoverColor: Theme.connectivity
                onTriggered: ShellState.detachIsland(chrome.islandId, "extended")
            }

            // Docked: Pin Expanded
            ChromeButton {
                visible: !chrome.detached && IslandRegistry.supportsStage(chrome.islandId, "expanded")
                glyph: "\uf08d"
                badgeText: "X"
                hoverColor: Theme.focus
                onTriggered: ShellState.detachIsland(chrome.islandId, "expanded")
            }

            // Detached: Toggle Extended / Expanded
            ChromeButton {
                visible: chrome.detached
                    && IslandRegistry.supportsStage(chrome.islandId, "extended")
                    && IslandRegistry.supportsStage(chrome.islandId, "expanded")
                glyph: chrome.stage === "expanded" ? "\uf066" : "\uf065"
                hoverColor: Theme.telemetry
                onTriggered: ShellState.toggleDetachedMode(chrome.islandId)
            }

            // Detached: Re-dock into main top Dynamic Island
            ChromeButton {
                visible: chrome.detached
                glyph: "\uf0aa"
                hoverColor: Theme.positive
                onTriggered: ShellState.redockIsland(chrome.islandId)
            }

            // Always available: Close & unload island process
            ChromeButton {
                glyph: "\uf00d"
                hoverColor: Theme.critical
                onTriggered: ShellState.closeIsland(chrome.islandId)
            }
        }
    }

    component ChromeButton: Rectangle {
        id: btn

        property string glyph: ""
        property string badgeText: ""
        property color hoverColor: Theme.neutral
        signal triggered()

        implicitWidth: badgeText.length > 0 ? 32 : 24
        implicitHeight: 24
        radius: 12
        color: btnArea.containsMouse ? Theme.accentSurface(hoverColor, 0.24) : Theme.tileOffBg
        border.width: 1
        border.color: btnArea.containsMouse ? Theme.accentSurface(hoverColor, 0.55) : Theme.borderHairline

        Behavior on color {
            ColorAnimation { duration: Theme.animFast }
        }

        Row {
            anchors.centerIn: parent
            spacing: 2

            IconGlyph {
                anchors.verticalCenter: parent.verticalCenter
                glyph: btn.glyph
                color: btnArea.containsMouse ? btn.hoverColor : Theme.textMuted
                size: Theme.fontXs
            }

            Text {
                visible: btn.badgeText.length > 0
                anchors.verticalCenter: parent.verticalCenter
                text: btn.badgeText
                color: btnArea.containsMouse ? btn.hoverColor : Theme.textMuted
                font.family: Theme.fontFamily
                font.pixelSize: 9
                font.weight: Font.Bold
                textFormat: Text.PlainText
            }
        }

        MouseArea {
            id: btnArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: btn.triggered()
        }
    }
}
