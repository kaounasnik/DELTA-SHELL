import QtQuick
import Quickshell
import "."
import "../components"
import "../services"

Item {
    id: slot

    required property string islandId
    property var hostWindowRef: null
    property Item stripContentRef: null
    property real targetSlotX: 0
    property bool animateX: true
    property bool stageHighlighted: false

    readonly property var meta: IslandRegistry.get(islandId)
    readonly property int preferredMinimalW: {
        if (islandId === "media") {
            return MediaService.isSpotify ? 72 : Theme.islandMinimalSize;
        }
        if (islandId === "timer") {
            return TimerService.swMinimalWidth;
        }
        if (islandId === "countdown") {
            return TimerService.cdMinimalWidth;
        }
        if (islandId === "flights") {
            return (islandLoader.active && islandLoader.item && typeof islandLoader.item.dockedMinimalWidth === "number")
                ? islandLoader.item.dockedMinimalWidth
                : FlightService.minimalWidth;
        }
        if (islandId === "crypto") {
            return (islandLoader.active && islandLoader.item && typeof islandLoader.item.dockedMinimalWidth === "number")
                ? islandLoader.item.dockedMinimalWidth
                : CryptoService.minimalWidth;
        }
        if (islandId === "stocks") {
            return (islandLoader.active && islandLoader.item && typeof islandLoader.item.dockedMinimalWidth === "number")
                ? islandLoader.item.dockedMinimalWidth
                : StockService.minimalWidth;
        }
        return IslandRegistry.minimalWidthFor(islandId);
    }
    readonly property bool supportsExtended: IslandRegistry.supportsStage(islandId, "extended")
    readonly property bool supportsExpanded: IslandRegistry.supportsStage(islandId, "expanded")

    property bool draggingSelf: false
    property real dragVisualX: 0
    property bool slotReady: false

    Component.onCompleted: Qt.callLater(() => { slotReady = true; })

    implicitWidth: preferredMinimalW
    implicitHeight: Theme.islandMinimalSize
    width: preferredMinimalW
    height: Theme.islandMinimalSize

    x: draggingSelf ? dragVisualX : targetSlotX
    z: draggingSelf ? 50 : (stageHighlighted ? 10 : 1)
    scale: draggingSelf ? 1.12 : (dragClickArea.pointerPressed ? 0.94 : 1.0)

    Behavior on width {
        NumberAnimation {
            duration: Theme.scaledDuration(180)
            easing.type: Easing.OutExpo
        }
    }

    Behavior on x {
        enabled: !slot.draggingSelf && slot.animateX && slot.slotReady
        NumberAnimation {
            duration: Theme.scaledDuration(200)
            easing.type: Easing.OutExpo
        }
    }

    Behavior on scale {
        NumberAnimation {
            duration: Theme.scaledDuration(160)
            easing.type: Easing.OutCubic
        }
    }

    function triggerPrimaryClick() {
        if (slot.supportsExpanded) {
            ShellState.setExpanded(slot.islandId);
            return;
        }
        if (slot.islandId === "dnd") {
            NotifService.toggleDnd();
            return;
        }
        if (slot.islandId === "kbdlayout") {
            HyprlandService.cycleKeyboardLayout();
            return;
        }
        if (slot.islandId === "airplane") {
            AirplaneService.toggle();
            return;
        }
        if (slot.islandId === "idle-inhibitor") {
            IdleInhibitorService.toggle();
            return;
        }
        if (slot.islandId === "bluetooth") {
            ShellState.setHovered("");
            BluetoothService.openManager();
            return;
        }
        if (islandLoader.active && islandLoader.item && typeof islandLoader.item.onMinimalClick === "function") {
            islandLoader.item.onMinimalClick();
        }
    }

    Component.onDestruction: {
        if (slot.hostWindowRef && slot.draggingSelf) {
            slot.hostWindowRef.endSlotReorder(slot.islandId);
        }
    }

    // Soft frosted Apple halo for active stage target, lifted during drag-to-reorder
    Rectangle {
        id: slotHalo
        anchors.fill: parent
        radius: height / 2
        antialiasing: true
        color: slot.draggingSelf
            ? Qt.rgba(1, 1, 1, 0.18)
            : (slot.stageHighlighted
                ? Qt.rgba(1, 1, 1, 0.12)
                : (!slot.supportsExtended && slotHover.hovered ? Qt.rgba(1, 1, 1, 0.10) : "transparent"))

        Behavior on color {
            ColorAnimation {
                duration: Theme.scaledDuration(150)
                easing.type: Easing.OutCubic
            }
        }
    }

    // Observe pointer hover without stealing clicks, middle-click, or wheel events
    HoverHandler {
        id: slotHover
        onHoveredChanged: {
            if (hovered && slot.hostWindowRef) {
                slot.hostWindowRef.notifySlotHoverEnter(slot.islandId);
            }
        }
    }

    // Asynchronous lazy loader strictly locked to Stage 1 ("minimal") inside the top capsule
    LazyLoader {
        id: islandLoader
        activeAsync: slot.meta !== null && slot.meta.componentUrl.length > 0
        source: slot.meta ? slot.meta.componentUrl : ""

        onActiveChanged: {
            if (active && item) {
                if (item["suppressLiveToast"] !== undefined) {
                    item.suppressLiveToast = true;
                }
                item.stage = "minimal";
                item.detached = false;
                item.windowRef = slot.hostWindowRef;
                item.parent = islandMount;
                item.anchors.fill = islandMount;
            }
        }
    }

    Binding {
        when: islandLoader.active
        target: islandLoader.active ? islandLoader.item : null
        property: "stage"
        value: "minimal"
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

    // Minimal visual mount (strictly 32px tall; never stretches top bar vertically)
    Item {
        id: islandMount
        anchors.fill: parent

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

    // Unified left-click & 10px drag-to-reorder surface.
    // Strictly accepts Qt.LeftButton only so MiddleButton (Audio mute) & Wheel (Audio volume) pass through unobstructed.
    MouseArea {
        id: dragClickArea
        anchors.fill: parent
        z: 10
        acceptedButtons: Qt.LeftButton
        preventStealing: slot.draggingSelf
        cursorShape: slot.draggingSelf ? Qt.ClosedHandCursor : Qt.PointingHandCursor

        property bool pointerPressed: false
        property real pressStripX: 0
        property real pressOffsetInSlot: 0

        onPressed: mouse => {
            pointerPressed = true;
            if (!slot.stripContentRef) {
                return;
            }
            const pt = dragClickArea.mapToItem(slot.stripContentRef, mouse.x, mouse.y);
            pressStripX = pt.x;
            pressOffsetInSlot = pt.x - slot.x;
        }

        onPositionChanged: mouse => {
            if (!pointerPressed || !slot.stripContentRef || !slot.hostWindowRef) {
                return;
            }
            const pt = dragClickArea.mapToItem(slot.stripContentRef, mouse.x, mouse.y);
            if (!slot.draggingSelf) {
                if (Math.abs(pt.x - pressStripX) >= 10) {
                    slot.draggingSelf = true;
                    slot.dragVisualX = slot.hostWindowRef.clampDragX(pt.x - pressOffsetInSlot, slot.width);
                    slot.hostWindowRef.beginSlotReorder(slot.islandId);
                    slot.hostWindowRef.updateSlotReorder(slot.islandId, slot.dragVisualX, slot.width);
                }
            } else {
                slot.dragVisualX = slot.hostWindowRef.clampDragX(pt.x - pressOffsetInSlot, slot.width);
                slot.hostWindowRef.updateSlotReorder(slot.islandId, slot.dragVisualX, slot.width);
            }
        }

        onReleased: mouse => {
            const wasDragging = slot.draggingSelf;
            pointerPressed = false;
            if (wasDragging) {
                slot.draggingSelf = false;
                if (slot.hostWindowRef) {
                    slot.hostWindowRef.endSlotReorder(slot.islandId);
                }
                return;
            }
            if (mouse.x >= -6 && mouse.x <= slot.width + 6 && mouse.y >= -6 && mouse.y <= slot.height + 6) {
                slot.triggerPrimaryClick();
            }
        }

        onCanceled: {
            pointerPressed = false;
            if (slot.draggingSelf) {
                slot.draggingSelf = false;
                if (slot.hostWindowRef) {
                    slot.hostWindowRef.endSlotReorder(slot.islandId);
                }
            }
        }
    }
}
