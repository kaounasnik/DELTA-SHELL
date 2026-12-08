import QtQuick
import QtQuick.Layouts
import Quickshell
import "."
import "../components"

Item {
    id: slot

    required property string islandId
    property var hostWindowRef: null

    readonly property var meta: IslandRegistry.get(islandId)
    readonly property color accentColor: IslandRegistry.accentColor(islandId)
    readonly property bool isExpanded: ShellState.expandedId === islandId
    readonly property bool anotherExpanded: ShellState.expandedId !== "" && !isExpanded
    readonly property bool isHovered: ShellState.hoveredId === islandId

    readonly property string stage: {
        if (isExpanded && IslandRegistry.supportsStage(islandId, "expanded")) {
            return "expanded";
        }
        if (isHovered && !anotherExpanded && IslandRegistry.supportsStage(islandId, "extended")) {
            return "extended";
        }
        return "minimal";
    }

    implicitWidth: slotLayout.implicitWidth
    implicitHeight: slotLayout.implicitHeight

    Layout.alignment: Qt.AlignVCenter

    // Observe pointer hover across the entire slot without stealing clicks from children
    HoverHandler {
        id: slotHover
        onHoveredChanged: {
            if (hovered) {
                hoverExitGrace.stop();
                if (!slot.anotherExpanded) {
                    ShellState.setHovered(slot.islandId);
                }
            } else if (!slot.isExpanded) {
                hoverExitGrace.restart();
            }
        }
    }

    // 180ms hover-exit grace prevents edge jitter from snapping the pill shut
    Timer {
        id: hoverExitGrace
        interval: 180
        repeat: false
        onTriggered: {
            if (!slotHover.hovered && !slot.isExpanded && ShellState.hoveredId === slot.islandId) {
                ShellState.setHovered("");
            }
        }
    }

    // Asynchronous lazy loader for the island QML component.
    // LazyLoader inherits Reloadable (not Item), so the loaded visual Item is
    // reparented into islandMount strictly inside onActiveChanged.
    LazyLoader {
        id: islandLoader
        activeAsync: slot.meta !== null
        source: slot.meta ? slot.meta.componentUrl : ""

        onActiveChanged: {
            if (active && item) {
                item.parent = islandMount;
                item.anchors.fill = islandMount;
            }
        }
    }

    // Safe reactive bindings: islandLoader.item is never evaluated while active === false
    Binding {
        when: islandLoader.active
        target: islandLoader.active ? islandLoader.item : null
        property: "stage"
        value: slot.stage
    }

    Binding {
        when: islandLoader.active
        target: islandLoader.active ? islandLoader.item : null
        property: "detached"
        value: false
    }

    Binding {
        when: islandLoader.active
        target: islandLoader.active ? islandLoader.item : null
        property: "windowRef"
        value: slot.hostWindowRef
    }

    ColumnLayout {
        id: slotLayout
        anchors.centerIn: parent
        spacing: slot.stage === "expanded" ? 8 : 0

        // Shared IslandChrome header injected strictly in Stage 3 (expanded)
        IslandChrome {
            id: expandedChrome
            visible: slot.stage === "expanded"
            Layout.fillWidth: true
            Layout.leftMargin: 6
            Layout.rightMargin: 6
            Layout.topMargin: 4
            islandId: slot.islandId
            title: slot.meta ? slot.meta.name : slot.islandId
            icon: slot.meta ? slot.meta.icon : ""
            accentColor: slot.accentColor
            detached: false
            stage: slot.stage
            windowRef: slot.hostWindowRef
            onCollapseRequested: ShellState.setExpanded("")
        }

        // Visual mount host for the lazy-loaded island Item
        Item {
            id: islandMount
            Layout.alignment: Qt.AlignHCenter | Qt.AlignVCenter
            Layout.leftMargin: slot.stage === "expanded" ? 6 : 0
            Layout.rightMargin: slot.stage === "expanded" ? 6 : 0
            Layout.bottomMargin: slot.stage === "expanded" ? 6 : 0

            implicitWidth: islandLoader.active
                ? Math.max(Theme.minimalSize, islandLoader.item.implicitWidth)
                : Theme.minimalSize
            implicitHeight: islandLoader.active
                ? Math.max(Theme.minimalSize, islandLoader.item.implicitHeight)
                : Theme.minimalSize

            // Lightweight placeholder icon strictly while async compilation finishes
            Rectangle {
                anchors.centerIn: parent
                visible: !islandLoader.active
                width: Theme.minimalSize
                height: Theme.minimalSize
                radius: Theme.minimalSize / 2
                color: Theme.tileOffBg

                IconGlyph {
                    anchors.centerIn: parent
                    glyph: slot.meta ? slot.meta.icon : ""
                    color: Theme.tileOffIcon
                    size: Theme.fontMd
                }
            }
        }
    }

    // Left-click overlay active only in minimal/extended stages so expanded
    // interactive controls receive pointer events unobstructed.
    MouseArea {
        anchors.fill: parent
        enabled: slot.stage !== "expanded"
        acceptedButtons: Qt.LeftButton
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            if (IslandRegistry.supportsStage(slot.islandId, "expanded")) {
                ShellState.setExpanded(slot.islandId);
            }
        }
    }
}
