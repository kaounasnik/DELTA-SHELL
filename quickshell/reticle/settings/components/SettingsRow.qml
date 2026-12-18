import QtQuick
import QtQuick.Layouts
import "../../core"
import "../../services"

Item {
    id: row

    property string title: ""
    property string subtitle: ""
    property bool wrapSubtitle: false
    property string valueText: ""
    property color valueColor: Qt.rgba(1, 1, 1, 0.86)
    property bool tabularValue: true
    property bool copyable: false
    property string copyPayload: ""
    property string settingKey: ""
    property bool showDivider: true
    property bool isLastInGroup: false
    property bool interactive: false
    property int minRowHeight: 44

    default property alias control: controlSlot.data
    property alias leading: leadingSlot.data

    signal clicked()

    readonly property bool isHighlighted: settingKey.length > 0
        && SettingsService.highlightedSettingKey === settingKey

    property real highlightAlpha: 0.0
    property bool justCopied: false

    Layout.fillWidth: true
    Layout.minimumHeight: minRowHeight
    implicitHeight: Math.max(minRowHeight, contentRow.implicitHeight + 20)

    onIsHighlightedChanged: {
        if (isHighlighted) {
            pulseAnim.restart();
        }
    }

    Component.onCompleted: {
        if (isHighlighted) {
            pulseAnim.restart();
        }
    }

    SequentialAnimation {
        id: pulseAnim
        NumberAnimation {
            target: row
            property: "highlightAlpha"
            from: 0.0
            to: 0.24
            duration: 200
            easing.type: Easing.OutCubic
        }
        PauseAnimation { duration: 480 }
        NumberAnimation {
            target: row
            property: "highlightAlpha"
            to: 0.08
            duration: 380
            easing.type: Easing.InOutQuad
        }
        NumberAnimation {
            target: row
            property: "highlightAlpha"
            to: 0.20
            duration: 260
            easing.type: Easing.OutCubic
        }
        PauseAnimation { duration: 360 }
        NumberAnimation {
            target: row
            property: "highlightAlpha"
            to: 0.0
            duration: 500
            easing.type: Easing.OutCubic
        }
    }

    Timer {
        id: copiedResetTimer
        interval: 1400
        repeat: false
        onTriggered: row.justCopied = false
    }

    // Subtle search-jump accent highlight overlay
    Rectangle {
        anchors.fill: parent
        anchors.margins: 2
        radius: 10
        visible: row.highlightAlpha > 0.002
        color: Theme.accentSurface(Theme.toggleActiveBlue, row.highlightAlpha)
        border.width: Theme.focusRingEnabled ? 1.5 : 0
        border.color: Theme.focusRingEnabled ? Theme.focusRingColor : "transparent"
        antialiasing: true
    }

    // Subtle hover wash for clickable rows (plus high-visibility keyboard focus ring when enabled)
    Rectangle {
        anchors.fill: parent
        anchors.margins: 2
        radius: 10
        visible: (row.interactive && rowClickArea.containsMouse) || (Theme.focusRingEnabled && row.activeFocus)
        color: (row.interactive && rowClickArea.containsMouse)
            ? Qt.rgba(1, 1, 1, rowClickArea.pressed ? 0.08 : 0.045)
            : "transparent"
        border.width: (Theme.focusRingEnabled && row.activeFocus) ? 1.5 : 0
        border.color: (Theme.focusRingEnabled && row.activeFocus) ? Theme.focusRingColor : "transparent"
        antialiasing: true
    }

    MouseArea {
        id: rowClickArea
        anchors.fill: parent
        enabled: row.interactive
        hoverEnabled: row.interactive
        cursorShape: row.interactive ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: row.clicked()
    }

    RowLayout {
        id: contentRow
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        spacing: 12

        // Optional leading icon slot
        RowLayout {
            id: leadingSlot
            visible: children.length > 0
            Layout.alignment: Qt.AlignVCenter
            spacing: 8
        }

        // Title + optional muted subtitle
        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 2
            opacity: row.enabled ? 1.0 : 0.45

            Behavior on opacity {
                NumberAnimation { duration: Theme.scaledDuration(160); easing.type: Easing.OutCubic }
            }

            Text {
                Layout.fillWidth: true
                text: row.title
                color: Qt.rgba(1, 1, 1, 0.94)
                font.family: Theme.fontFamily
                font.pixelSize: 13
                font.weight: Font.Medium
                elide: Text.ElideRight
                textFormat: Text.PlainText
            }

            Text {
                visible: row.subtitle.length > 0
                Layout.fillWidth: true
                text: row.subtitle
                color: Qt.rgba(1, 1, 1, 0.48)
                font.family: Theme.fontFamily
                font.pixelSize: 11
                font.weight: Font.Normal
                wrapMode: row.wrapSubtitle ? Text.WordWrap : Text.NoWrap
                elide: row.wrapSubtitle ? Text.ElideNone : Text.ElideRight
                lineHeight: row.wrapSubtitle ? 1.25 : 1.0
                textFormat: Text.PlainText
            }
        }

        // Optional read-only tabular readout value (+ 1-click copy chip when copyable)
        RowLayout {
            visible: row.valueText.length > 0
            Layout.alignment: Qt.AlignVCenter
            spacing: 8

            Text {
                text: row.valueText
                color: row.valueColor
                font.family: Theme.fontFamily
                font.pixelSize: 12
                font.weight: Font.Normal
                font.features: row.tabularValue ? ({ "tnum": 1 }) : ({})
                horizontalAlignment: Text.AlignRight
                elide: Text.ElideMiddle
                Layout.maximumWidth: 320
                textFormat: Text.PlainText
            }

            Rectangle {
                visible: row.copyable && (row.copyPayload.length > 0 || (row.valueText.length > 0 && row.valueText !== "--"))
                Layout.preferredWidth: copyLabel.implicitWidth + 14
                Layout.preferredHeight: 22
                radius: 6
                color: row.justCopied
                    ? Theme.accentSurface(Theme.positive, 0.22)
                    : (copyArea.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.07))
                antialiasing: true

                Behavior on color {
                    ColorAnimation { duration: Theme.scaledDuration(140); easing.type: Easing.OutCubic }
                }

                Text {
                    id: copyLabel
                    anchors.centerIn: parent
                    text: row.justCopied ? "Copied" : "Copy"
                    color: row.justCopied ? Theme.positive : Qt.rgba(1, 1, 1, 0.72)
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.weight: Font.Medium
                    textFormat: Text.PlainText
                }

                MouseArea {
                    id: copyArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        const txt = row.copyPayload.length > 0 ? row.copyPayload : row.valueText;
                        SettingsService.copyToClipboard(txt);
                        row.justCopied = true;
                        copiedResetTimer.restart();
                    }
                }
            }
        }

        // Right-side custom control slot
        RowLayout {
            id: controlSlot
            visible: children.length > 0
            Layout.alignment: Qt.AlignVCenter
            spacing: 8
        }
    }

    // Crisp macOS inset hairline divider (hidden on last row in group)
    Rectangle {
        visible: row.showDivider && !row.isLastInGroup
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        anchors.bottom: parent.bottom
        height: 1
        color: Qt.rgba(1, 1, 1, 0.07)
    }
}
