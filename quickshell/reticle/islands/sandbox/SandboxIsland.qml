import QtQuick
import QtQuick.Layouts
import "../../core"
import "../../components"

Item {
    id: sandbox

    // Standard Reticle Island Contract
    property string stage: "minimal"
    property bool detached: false
    property var windowRef: null

    // Local test state
    property int counter: 0
    readonly property var cycleTokens: [
        "telemetry",
        "connectivity",
        "positive",
        "amber",
        "critical",
        "focus",
        "security",
        "neutral"
    ]
    readonly property string activeToken: cycleTokens[counter % cycleTokens.length]
    readonly property color activeAccent: Theme.accentByToken(activeToken)

    implicitWidth: {
        if (stage === "expanded") return expandedView.implicitWidth;
        if (stage === "extended") return extendedView.implicitWidth;
        return Theme.minimalSize;
    }

    implicitHeight: {
        if (stage === "expanded") return expandedView.implicitHeight;
        if (stage === "extended") return extendedView.implicitHeight;
        return Theme.minimalSize;
    }

    Component.onCompleted: {
        console.info("[Reticle:Sandbox] Mounted (detached=" + detached + ", stage=" + stage + ")");
    }

    Component.onDestruction: {
        console.info("[Reticle:Sandbox] Destroyed cleanly (zero CPU/RAM)");
    }

    // Stage 1: Minimal (32x32 circular icon)
    Rectangle {
        id: minimalView
        visible: sandbox.stage === "minimal"
        anchors.centerIn: parent
        width: Theme.minimalSize
        height: Theme.minimalSize
        radius: Theme.minimalSize / 2
        color: Theme.accentSurface(sandbox.activeAccent, 0.18)

        Behavior on color {
            ColorAnimation { duration: Theme.animFast }
        }

        IconGlyph {
            anchors.centerIn: parent
            glyph: "\uf0c3"
            color: sandbox.activeAccent
            size: Theme.fontMd
        }
    }

    // Stage 2: Extended (live hover telemetry strip)
    RowLayout {
        id: extendedView
        visible: sandbox.stage === "extended"
        anchors.centerIn: parent
        spacing: 8

        Rectangle {
            width: Theme.minimalSize
            height: Theme.minimalSize
            radius: Theme.minimalSize / 2
            color: Theme.accentSurface(sandbox.activeAccent, 0.22)

            IconGlyph {
                anchors.centerIn: parent
                glyph: "\uf0c3"
                color: sandbox.activeAccent
                size: Theme.fontMd
            }
        }

        ColumnLayout {
            spacing: 1
            Layout.rightMargin: 8

            Text {
                text: "SANDBOX"
                color: Theme.textPrimary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontXs
                font.weight: Font.Bold
                textFormat: Text.PlainText
            }

            RowLayout {
                spacing: 5

                Rectangle {
                    width: 6
                    height: 6
                    radius: 3
                    color: sandbox.activeAccent
                }

                Text {
                    text: sandbox.activeToken + " · #" + sandbox.counter
                    color: Theme.textMuted
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontXs
                    textFormat: Text.PlainText
                }
            }
        }
    }

    // Stage 3: Expanded (interactive controls)
    ColumnLayout {
        id: expandedView
        visible: sandbox.stage === "expanded"
        anchors.centerIn: parent
        spacing: 10

        Rectangle {
            Layout.fillWidth: true
            implicitWidth: 236
            implicitHeight: 52
            radius: 14
            color: Theme.accentSurface(sandbox.activeAccent, 0.14)
            border.width: 1
            border.color: Theme.accentSurface(sandbox.activeAccent, 0.4)

            Behavior on color {
                ColorAnimation { duration: Theme.animFast }
            }

            RowLayout {
                anchors.fill: parent
                anchors.margins: 10
                spacing: 8

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        text: "Token: " + sandbox.activeToken
                        color: sandbox.activeAccent
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSm
                        font.weight: Font.Bold
                        textFormat: Text.PlainText
                    }

                    Text {
                        text: (sandbox.detached ? "Detached Floating" : "Docked Top Pill") + " · Count " + sandbox.counter
                        color: Theme.textMuted
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontXs
                        textFormat: Text.PlainText
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            // Color-shifting increment button
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 34
                radius: 12
                color: incArea.containsMouse
                    ? Theme.accentSurface(sandbox.activeAccent, 0.34)
                    : Theme.accentSurface(sandbox.activeAccent, 0.22)
                border.width: 1
                border.color: Theme.accentSurface(sandbox.activeAccent, 0.6)

                Behavior on color {
                    ColorAnimation { duration: Theme.animFast }
                }

                Text {
                    anchors.centerIn: parent
                    text: "+1 Shift Accent"
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSm
                    font.weight: Font.Medium
                    textFormat: Text.PlainText
                }

                MouseArea {
                    id: incArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: sandbox.counter += 1
                }
            }

            // Reset button
            Rectangle {
                implicitWidth: 64
                implicitHeight: 34
                radius: 12
                color: resetArea.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Theme.tileOffBg
                border.width: 1
                border.color: Theme.borderHairline

                Text {
                    anchors.centerIn: parent
                    text: "Reset"
                    color: Theme.textMuted
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSm
                    textFormat: Text.PlainText
                }

                MouseArea {
                    id: resetArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: sandbox.counter = 0
                }
            }
        }
    }
}
