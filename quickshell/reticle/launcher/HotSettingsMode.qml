import QtQuick
import QtQuick.Layouts
import Quickshell
import "../core"
import "../components"

Item {
    id: hotSettings

    property string subQuery: ""
    property int actionIndex: 0

    signal closeRequested()

    readonly property string normalizedQuery: subQuery.trim().toLowerCase()
    readonly property int rowHeight: 50
    readonly property int maxVisibleRows: 6

    // Extensible data-driven Hot Settings catalog
    readonly property var allActions: [
        {
            id: "wallpaper-carousel",
            title: "Wallpaper Carousel",
            subtitle: "Browse and live-apply desktop wallpapers",
            icon: "\uf03e",
            accentToken: "amber",
            keywords: "wall wallpaper wallpapers background bg carousel theme",
            run: function() {
                ShellState.openWallpaperCarousel();
            }
        },
        {
            id: "open-control-center",
            title: "Open Control Center",
            subtitle: "Pull down the Reticle island shade",
            icon: "\uf009",
            accentToken: "telemetry",
            keywords: "control center shade menu islands drawer",
            run: function() {
                ShellState.closeLauncher();
                ShellState.controlCenterOpen = true;
            }
        },
        {
            id: "cycle-glass-opacity",
            title: "Cycle Glass Opacity",
            subtitle: "Current: " + Math.round(Settings.shadeOpacity * 100) + "%  ·  Next: "
                + Math.round(Settings.nextShadeOpacity() * 100) + "%",
            icon: "\uf042",
            accentToken: "focus",
            keywords: "glass opacity alpha blur transparency shade theme settings",
            run: function() {
                Settings.cycleShadeOpacity();
            }
        },
        {
            id: "collapse-all-islands",
            title: "Collapse All Islands",
            subtitle: "Return all docked top pills to minimal state",
            icon: "\uf066",
            accentToken: "connectivity",
            keywords: "collapse minimize islands reset top bar",
            run: function() {
                ShellState.collapseAll();
                hotSettings.closeRequested();
            }
        },
        {
            id: "reload-reticle-shell",
            title: "Reload Reticle Shell",
            subtitle: "Hot-reload Quickshell QML and styles",
            icon: "\uf021",
            accentToken: "positive",
            keywords: "reload restart refresh quickshell reticle",
            run: function() {
                hotSettings.closeRequested();
                Quickshell.reload(false);
            }
        }
    ]

    readonly property var filteredActions: {
        const q = normalizedQuery;
        const result = [];
        for (let i = 0; i < allActions.length; ++i) {
            const act = allActions[i];
            if (q.length === 0
                || act.title.toLowerCase().indexOf(q) !== -1
                || act.subtitle.toLowerCase().indexOf(q) !== -1
                || act.keywords.toLowerCase().indexOf(q) !== -1) {
                result.push(act);
            }
        }
        return result;
    }

    readonly property int listHeight: filteredActions.length > 0
        ? Math.min(filteredActions.length, maxVisibleRows) * rowHeight
        : 48

    implicitWidth: 536
    implicitHeight: 16 + listHeight

    onNormalizedQueryChanged: {
        actionIndex = 0;
        if (filteredActions.length > 0) {
            actionListView.positionViewAtBeginning();
        }
    }

    function moveDown() {
        if (filteredActions.length === 0) {
            return;
        }
        actionIndex = (actionIndex + 1) % filteredActions.length;
        actionListView.positionViewAtIndex(actionIndex, ListView.Contain);
    }

    function moveUp() {
        if (filteredActions.length === 0) {
            return;
        }
        actionIndex = (actionIndex - 1 + filteredActions.length) % filteredActions.length;
        actionListView.positionViewAtIndex(actionIndex, ListView.Contain);
    }

    function activateSelected() {
        if (filteredActions.length > 0 && actionIndex >= 0 && actionIndex < filteredActions.length) {
            filteredActions[actionIndex].run();
            return true;
        }
        return false;
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        anchors.topMargin: 8
        anchors.bottomMargin: 8
        spacing: 6

        ListView {
            id: actionListView
            visible: hotSettings.filteredActions.length > 0
            Layout.fillWidth: true
            Layout.preferredHeight: hotSettings.listHeight
            implicitHeight: hotSettings.listHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: hotSettings.filteredActions

            delegate: Item {
                id: actRow
                required property var modelData
                required property int index

                readonly property bool selected: hotSettings.actionIndex === index
                readonly property color accent: Theme.accentByToken(modelData.accentToken)

                width: actionListView.width
                height: hotSettings.rowHeight

                Rectangle {
                    anchors.fill: parent
                    anchors.topMargin: 2
                    anchors.bottomMargin: 2
                    radius: 14
                    color: actRow.selected
                        ? Qt.rgba(1, 1, 1, 0.12)
                        : (actArea.containsMouse ? Qt.rgba(1, 1, 1, 0.06) : "transparent")
                    border.width: 0

                    Behavior on color {
                        ColorAnimation { duration: Theme.animFast }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 12
                        spacing: 12

                        Rectangle {
                            width: 32
                            height: 32
                            radius: width / 2
                            color: actRow.selected ? actRow.accent : Qt.rgba(1, 1, 1, 0.10)
                            border.width: 0

                            Behavior on color {
                                ColorAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic }
                            }

                            IconGlyph {
                                anchors.centerIn: parent
                                glyph: actRow.modelData.icon
                                color: actRow.selected ? "#FFFFFF" : Qt.rgba(0.96, 0.96, 0.97, 0.88)
                                size: Theme.fontSm
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1

                            Text {
                                Layout.fillWidth: true
                                text: actRow.modelData.title
                                color: "#FFFFFF"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSm
                                font.weight: actRow.selected ? Font.DemiBold : Font.Medium
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                            }

                            Text {
                                Layout.fillWidth: true
                                text: actRow.modelData.subtitle
                                color: Qt.rgba(1, 1, 1, 0.52)
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontXs
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                            }
                        }

                        IconGlyph {
                            visible: actRow.selected
                            glyph: "\uf061"
                            color: Qt.rgba(1, 1, 1, 0.55)
                            size: Theme.fontXs
                        }
                    }

                    MouseArea {
                        id: actArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onPositionChanged: hotSettings.actionIndex = actRow.index
                        onClicked: actRow.modelData.run()
                    }
                }
            }
        }

        Item {
            visible: hotSettings.filteredActions.length === 0
            Layout.fillWidth: true
            implicitHeight: 48

            Text {
                anchors.centerIn: parent
                text: "No Hot Settings matching \"" + hotSettings.subQuery.trim() + "\""
                color: Theme.textMuted
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontXs
                textFormat: Text.PlainText
            }
        }
    }
}
