import QtQuick
import QtQuick.Layouts
import Quickshell
import "."
import "../components"

Item {
    id: slot

    required property string islandId
    property var hostWindowRef: null
    property bool transientSlot: false

    readonly property var meta: IslandRegistry.get(islandId)
    readonly property color accentColor: IslandRegistry.accentColor(islandId)
    readonly property int preferredMinimalW: IslandRegistry.minimalWidthFor(islandId)
    readonly property bool supportsExpanded: IslandRegistry.supportsStage(islandId, "expanded")
    readonly property bool isExpanded: supportsExpanded && ShellState.expandedId === islandId
    readonly property bool anotherExpanded: ShellState.expandedId !== "" && !isExpanded
    readonly property bool isHovered: !transientSlot && ShellState.hoveredId === islandId
    readonly property bool isHot: ShellState.hotIslandId === islandId
    readonly property bool childDragging: (islandLoader.active
        && islandLoader.item
        && islandLoader.item["dragging"] === true) ? true : false

    readonly property string pauseSourceKey: "slot:"
        + (hostWindowRef && hostWindowRef.screenName ? hostWindowRef.screenName : "default")
        + ":" + islandId
        + (transientSlot ? ":transient" : ":docked")
    readonly property bool hotInteracting: isHot && (slotHover.hovered || childDragging)

    readonly property string stage: {
        if (isExpanded) {
            return "expanded";
        }
        if (isHot) {
            if (islandId === "notifications") {
                return "minimal";
            }
            if (!anotherExpanded && IslandRegistry.supportsStage(islandId, "extended")) {
                return "extended";
            }
        }
        if (isHovered && !anotherExpanded && IslandRegistry.supportsStage(islandId, "extended")) {
            return "extended";
        }
        return "minimal";
    }

    implicitWidth: slotLayout.implicitWidth
    implicitHeight: slotLayout.implicitHeight

    Layout.alignment: Qt.AlignVCenter

    onHotInteractingChanged: {
        ShellState.setHotPauseSource(pauseSourceKey, hotInteracting);
    }

    Component.onDestruction: {
        ShellState.setHotPauseSource(pauseSourceKey, false);
    }

    // Observe pointer hover across the entire slot without stealing clicks from children
    HoverHandler {
        id: slotHover
        onHoveredChanged: {
            if (hovered) {
                hoverExitGrace.stop();
                if (!slot.transientSlot && !slot.anotherExpanded && !(slot.isHot && slot.islandId === "notifications")) {
                    ShellState.setHovered(slot.islandId);
                }
            } else if (!slot.isExpanded && !slot.transientSlot) {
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
            if (!slotHover.hovered && !slot.isExpanded && !slot.transientSlot && ShellState.hoveredId === slot.islandId) {
                ShellState.setHovered("");
            }
        }
    }

    // Asynchronous lazy loader for the island QML component.
    LazyLoader {
        id: islandLoader
        activeAsync: slot.meta !== null && slot.meta.componentUrl.length > 0
        source: slot.meta ? slot.meta.componentUrl : ""

        onActiveChanged: {
            if (active && item) {
                item.stage = slot.stage;
                item.detached = false;
                item.windowRef = slot.hostWindowRef;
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

    // Active strictly for islands that support Stage 3 (expanded), so 2-stage islands
    // like Do Not Disturb receive left-click toggles unobstructed.
    MouseArea {
        id: slotClickArea
        anchors.fill: parent
        enabled: slot.supportsExpanded && slot.stage !== "expanded"
        acceptedButtons: Qt.LeftButton
        cursorShape: Qt.PointingHandCursor
        onClicked: ShellState.setExpanded(slot.islandId)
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
                ? Math.max(slot.stage === "minimal" ? slot.preferredMinimalW : Theme.islandMinimalSize,
                           islandLoader.item.implicitWidth)
                : slot.preferredMinimalW
            implicitHeight: islandLoader.active
                ? Math.max(Theme.islandMinimalSize, islandLoader.item.implicitHeight)
                : Theme.islandMinimalSize

            // Lightweight placeholder strictly while async compilation finishes
            Rectangle {
                anchors.centerIn: parent
                visible: !islandLoader.active
                width: slot.preferredMinimalW
                height: Theme.islandMinimalSize
                radius: Theme.islandMinimalSize / 2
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
}
