import QtQuick
import QtQuick.Layouts
import Quickshell.Services.Notifications
import "../../core"
import "../../components"
import "../../services"

Item {
    id: notifIsland

    // Standard Reticle Island Contract
    property string stage: "minimal"
    property bool detached: false
    property var windowRef: null
    property bool suppressLiveToast: false

    readonly property bool isDnd: NotifService.dndEnabled
    readonly property int count: NotifService.unreadCount
    readonly property var toastNotif: NotifService.activeToast
    readonly property bool showLiveToast: !detached
        && toastNotif !== null
        && (stage === "toast"
            || (stage === "minimal" && !suppressLiveToast && NotifService.toastVisible))

    readonly property color badgeColor: NotifService.hasCritical ? Theme.critical : Theme.telemetry

    readonly property int expandedListH: {
        if (count === 0) {
            return 64;
        }
        return Math.min(220, count * 68 + 6);
    }

    // Header(30) + divider(1) + list + margins(20) + spacing(16)
    readonly property int expandedTargetH: 68 + expandedListH

    implicitWidth: {
        if (stage === "expanded") return Theme.islandExpandedWidth;
        if (stage === "extended") return Theme.islandExtendedWidth;
        return showLiveToast ? 260 : Theme.islandMinimalSize;
    }

    implicitHeight: {
        if (stage === "expanded") return expandedTargetH;
        if (stage === "extended") return Theme.islandExtendedHeight;
        return showLiveToast ? 44 : Theme.islandMinimalSize;
    }

    function notifAppName(n) {
        if (!n) return "Notification";
        const name = (typeof n.appName === "string") ? n.appName.trim() : "";
        return name.length > 0 ? name : "Notification";
    }

    // =========================================================================
    // STAGE 1: MINIMAL (32x32 Bell + Badge OR 4-Second Live Toast Preview)
    // =========================================================================
    Item {
        id: minimalBell
        visible: notifIsland.stage === "minimal" && !notifIsland.showLiveToast
        anchors.centerIn: parent
        width: Theme.islandMinimalSize
        height: Theme.islandMinimalSize

        IconGlyph {
            anchors.centerIn: parent
            glyph: notifIsland.isDnd ? "\uf1f6" : "\uf0f3"
            color: notifIsland.isDnd ? Theme.tileOffIcon : Theme.neutral
            size: 16
        }

        // Unread badge dot on top-right perimeter
        Rectangle {
            visible: notifIsland.count > 0
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.topMargin: 3
            anchors.rightMargin: 3
            width: 8
            height: 8
            radius: 4
            color: notifIsland.badgeColor
            border.width: 1.5
            border.color: Theme.bgPill
            antialiasing: true
        }
    }

    // Live 4s Toast Preview inside minimal pill
    Item {
        id: liveToastView
        visible: notifIsland.showLiveToast
        anchors.fill: parent

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton
            onClicked: {
                const n = notifIsland.toastNotif;
                if (n && n.actions && n.actions.length > 0 && n.actions[0].identifier === "default") {
                    NotifService.dismissToast();
                    NotifService.invokeAction(n.actions[0]);
                } else {
                    ShellState.setExpanded("notifications");
                    NotifService.dismissToast();
                }
            }
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 8
            spacing: 8

            Rectangle {
                Layout.preferredWidth: 26
                Layout.preferredHeight: 26
                radius: 13
                color: Theme.accentSurface(
                    (notifIsland.toastNotif && notifIsland.toastNotif.urgency === NotificationUrgency.Critical)
                        ? Theme.critical
                        : Theme.telemetry,
                    0.20
                )

                IconGlyph {
                    anchors.centerIn: parent
                    glyph: "\uf0f3"
                    color: (notifIsland.toastNotif && notifIsland.toastNotif.urgency === NotificationUrgency.Critical)
                        ? Theme.critical
                        : Theme.telemetry
                    size: 12
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 5

                    Text {
                        text: notifIsland.notifAppName(notifIsland.toastNotif)
                        color: Theme.telemetry
                        font.family: Theme.fontFamily
                        font.pixelSize: 9
                        font.weight: Font.Bold
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }

                    Text {
                        Layout.fillWidth: true
                        text: notifIsland.toastNotif ? (notifIsland.toastNotif.summary || "") : ""
                        color: Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontXs
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }
                }

                Text {
                    visible: text.length > 0
                    Layout.fillWidth: true
                    text: notifIsland.toastNotif ? (notifIsland.toastNotif.body || "").replace(/\s+/g, " ") : ""
                    color: Theme.textMuted
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }
            }

            Rectangle {
                Layout.preferredWidth: 20
                Layout.preferredHeight: 20
                radius: 10
                color: toastCloseArea.containsMouse
                    ? (Theme.isLight ? Qt.rgba(0, 0, 0, 0.10) : Qt.rgba(1, 1, 1, 0.12))
                    : "transparent"

                IconGlyph {
                    anchors.centerIn: parent
                    glyph: "\uf00d"
                    color: toastCloseArea.containsMouse ? Theme.textPrimary : Theme.textMuted
                    size: 9
                }

                MouseArea {
                    id: toastCloseArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: NotifService.dismissToast()
                }
            }
        }
    }

    // =========================================================================
    // STAGE 2: EXTENDED (Hover — 260x110, Latest 1-2 Notifications Preview)
    // =========================================================================
    Item {
        id: extendedView
        visible: notifIsland.stage === "extended"
        anchors.fill: parent

        ColumnLayout {
            visible: notifIsland.count > 0
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            anchors.topMargin: 12
            anchors.bottomMargin: 12
            spacing: 8

            Repeater {
                model: NotifService.notifications.slice(0, 2)

                delegate: ColumnLayout {
                    id: prevRow
                    required property var modelData

                    Layout.fillWidth: true
                    spacing: 1

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Rectangle {
                            Layout.preferredWidth: 5
                            Layout.preferredHeight: 5
                            radius: 2.5
                            color: prevRow.modelData.urgency === NotificationUrgency.Critical
                                ? Theme.critical
                                : Theme.telemetry
                        }

                        Text {
                            text: notifIsland.notifAppName(prevRow.modelData)
                            color: Theme.textMuted
                            font.family: Theme.fontFamily
                            font.pixelSize: 9
                            textFormat: Text.PlainText
                        }

                        Text {
                            Layout.fillWidth: true
                            text: prevRow.modelData.summary || ""
                            color: Theme.textPrimary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontXs
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                        }
                    }

                    Text {
                        visible: text.length > 0
                        Layout.fillWidth: true
                        Layout.leftMargin: 11
                        text: (prevRow.modelData.body || "").replace(/\s+/g, " ")
                        color: Theme.textMuted
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }
                }
            }
        }

        // Calm empty state
        ColumnLayout {
            visible: notifIsland.count === 0
            anchors.centerIn: parent
            spacing: 6

            IconGlyph {
                Layout.alignment: Qt.AlignHCenter
                glyph: notifIsland.isDnd ? "\uf186" : "\uf0f3"
                color: notifIsland.isDnd ? Theme.focus : Theme.textMuted
                size: 18
            }

            Text {
                Layout.alignment: Qt.AlignHCenter
                text: notifIsland.isDnd ? "Do Not Disturb active" : "All caught up"
                color: Theme.textMuted
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontXs
                textFormat: Text.PlainText
            }
        }
    }

    // =========================================================================
    // STAGE 3: EXPANDED / DETACHED (Header + Scrollable Feed + Actions)
    // =========================================================================
    ColumnLayout {
        id: expandedView
        visible: notifIsland.stage === "expanded"
        anchors.fill: parent
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        anchors.topMargin: 8
        anchors.bottomMargin: 10
        spacing: 8

        // Header bar: title + count badge + Clear All button
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 30
            spacing: 8

            Text {
                text: "Notifications"
                color: Theme.textPrimary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSm
                font.weight: Font.DemiBold
                textFormat: Text.PlainText
            }

            Rectangle {
                Layout.preferredWidth: countBadgeText.implicitWidth + 12
                Layout.preferredHeight: 18
                radius: 9
                color: notifIsland.count > 0
                    ? Theme.accentSurface(notifIsland.badgeColor, 0.22)
                    : Theme.tileOffBg
                border.width: 1
                border.color: notifIsland.count > 0
                    ? Theme.accentSurface(notifIsland.badgeColor, 0.55)
                    : Theme.borderHairline

                Text {
                    id: countBadgeText
                    anchors.centerIn: parent
                    text: String(notifIsland.count)
                    color: notifIsland.count > 0 ? notifIsland.badgeColor : Theme.textMuted
                    font.family: Theme.fontFamily
                    font.pixelSize: 9
                    font.weight: Font.Bold
                    textFormat: Text.PlainText
                }
            }

            Item { Layout.fillWidth: true }

            Rectangle {
                Layout.preferredWidth: 68
                Layout.preferredHeight: 24
                radius: 12
                opacity: notifIsland.count > 0 ? 1.0 : 0.35
                color: clearAllArea.containsMouse ? Theme.accentSurface(Theme.critical, 0.20) : Theme.tileOffBg
                border.width: 1
                border.color: clearAllArea.containsMouse ? Theme.accentSurface(Theme.critical, 0.55) : Theme.borderHairline

                Text {
                    anchors.centerIn: parent
                    text: "Clear All"
                    color: clearAllArea.containsMouse ? Theme.critical : Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: 9
                    font.weight: Font.Medium
                    textFormat: Text.PlainText
                }

                MouseArea {
                    id: clearAllArea
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: notifIsland.count > 0
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: NotifService.clearAll()
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Theme.borderHairline
        }

        // Scrollable notification feed
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: notifIsland.expandedListH
            clip: true

            ListView {
                id: feedListView
                visible: notifIsland.count > 0
                anchors.fill: parent
                anchors.rightMargin: contentHeight > height + 1 ? 6 : 0
                clip: true
                spacing: 6
                boundsBehavior: Flickable.StopAtBounds
                model: NotifService.notifications

                delegate: Rectangle {
                    id: notifRow
                    required property var modelData
                    readonly property bool isCrit: modelData.urgency === NotificationUrgency.Critical
                    readonly property var rowActions: modelData.actions || []

                    width: feedListView.width
                    height: Math.ceil(notifRowCol.implicitHeight + 14)
                    radius: 12
                    color: isCrit ? Theme.accentSurface(Theme.critical, 0.12) : Theme.tileOffBg
                    border.width: 1
                    border.color: isCrit ? Theme.accentSurface(Theme.critical, 0.45) : Theme.borderHairline
                    antialiasing: true

                    ColumnLayout {
                        id: notifRowCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.leftMargin: 10
                        anchors.rightMargin: 8
                        anchors.topMargin: 7
                        spacing: 4

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Text {
                                Layout.fillWidth: true
                                text: notifIsland.notifAppName(notifRow.modelData)
                                color: notifRow.isCrit ? Theme.critical : Theme.telemetry
                                font.family: Theme.fontFamily
                                font.pixelSize: 9
                                font.weight: Font.Bold
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                            }

                            Rectangle {
                                Layout.preferredWidth: 18
                                Layout.preferredHeight: 18
                                radius: 9
                                color: dismissItemArea.containsMouse
                                    ? (Theme.isLight ? Qt.rgba(0, 0, 0, 0.10) : Qt.rgba(1, 1, 1, 0.12))
                                    : "transparent"

                                IconGlyph {
                                    anchors.centerIn: parent
                                    glyph: "\uf00d"
                                    color: dismissItemArea.containsMouse ? Theme.textPrimary : Theme.textMuted
                                    size: 9
                                }

                                MouseArea {
                                    id: dismissItemArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: NotifService.dismissNotification(notifRow.modelData)
                                }
                            }
                        }

                        Text {
                            visible: text.length > 0
                            Layout.fillWidth: true
                            text: notifRow.modelData.summary || ""
                            color: Theme.textPrimary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontXs
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                        }

                        Text {
                            visible: text.length > 0
                            Layout.fillWidth: true
                            text: notifRow.modelData.body || ""
                            color: Theme.textMuted
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            wrapMode: Text.WordWrap
                            maximumLineCount: 3
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                        }

                        // Compact notification action pills
                        Flow {
                            visible: notifRow.rowActions.length > 0
                            Layout.fillWidth: true
                            Layout.topMargin: 2
                            spacing: 6

                            Repeater {
                                model: notifRow.rowActions

                                delegate: Rectangle {
                                    required property var modelData
                                    width: actBtnLabel.implicitWidth + 14
                                    height: 20
                                    radius: 10
                                    color: actBtnArea.containsMouse
                                        ? Theme.accentSurface(Theme.telemetry, 0.24)
                                        : Qt.rgba(1, 1, 1, 0.08)
                                    border.width: 1
                                    border.color: Theme.borderHairline

                                    Text {
                                        id: actBtnLabel
                                        anchors.centerIn: parent
                                        text: modelData.text || "Open"
                                        color: Theme.textPrimary
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 9
                                        textFormat: Text.PlainText
                                    }

                                    MouseArea {
                                        id: actBtnArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: NotifService.invokeAction(modelData)
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Pure-QML scroll thumb
            Rectangle {
                visible: feedListView.visible && feedListView.contentHeight > feedListView.height + 1
                anchors.right: parent.right
                width: 2
                radius: 1
                y: Math.round(feedListView.visibleArea.yPosition * parent.height)
                height: Math.max(20, Math.round(feedListView.visibleArea.heightRatio * parent.height))
                color: Qt.rgba(1, 1, 1, 0.26)
            }

            Text {
                anchors.centerIn: parent
                visible: notifIsland.count === 0
                text: notifIsland.isDnd ? "Do Not Disturb active" : "All caught up"
                color: Theme.textMuted
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontXs
                textFormat: Text.PlainText
            }
        }
    }
}
