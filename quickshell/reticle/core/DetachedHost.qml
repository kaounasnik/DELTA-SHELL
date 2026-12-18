import QtQuick
import QtQuick.Layouts
import Quickshell
import "."
import "../components"
import "../services"

Scope {
    id: detachedHost

    Variants {
        model: ShellState.detachedIds

        FloatingWindow {
            id: floatingWin

            required property string modelData
            readonly property string islandId: modelData
            readonly property var meta: IslandRegistry.get(islandId)
            readonly property color accentColor: (detachedLoader.active
                && detachedLoader.item
                && detachedLoader.item["dynamicAccent"] !== undefined)
                ? detachedLoader.item.dynamicAccent
                : (islandId === "media"
                    ? MediaService.coverAccent
                    : (islandId === "weather"
                        ? WeatherService.current.accentColor
                        : IslandRegistry.accentColor(islandId)))
            readonly property string pinnedMode: ShellState.detachedMode(islandId)

            // Padding and pre-load mode fallbacks before LazyLoader finishes compiling
            readonly property int padH: 24
            readonly property int padV: 20
            readonly property int chromeSpacing: 8
            readonly property int fallbackIslandW: pinnedMode === "expanded" ? 256 : 196
            readonly property int fallbackIslandH: pinnedMode === "expanded" ? 112 : 44

            // Guard all .item reads strictly behind detachedLoader.active
            readonly property int islandW: detachedLoader.active
                ? Math.max(160, Math.ceil(detachedLoader.item.implicitWidth))
                : fallbackIslandW
            readonly property int islandH: detachedLoader.active
                ? Math.max(36, Math.ceil(detachedLoader.item.implicitHeight))
                : fallbackIslandH

            // Loop-free integer targets derived purely from chrome + island implicit sizes
            readonly property int targetW: Math.max(
                184,
                Math.max(Math.ceil(detachedChrome.implicitWidth), islandW) + padH
            )
            readonly property int targetH: Math.max(
                84,
                Math.ceil(detachedChrome.implicitHeight) + chromeSpacing + islandH + padV
            )

            // CRITICAL: Static title at declaration time so Hyprland's float rule matches on map
            title: "reticle-island:" + modelData
            color: "transparent"

            // Lock implicit + Wayland min/max size together so Hyprland resizes immediately
            // when LazyLoader completes or when pinnedMode toggles extended <-> expanded.
            implicitWidth: targetW
            implicitHeight: targetH
            minimumSize: Qt.size(targetW, targetH)
            maximumSize: Qt.size(targetW, targetH)

            // Sync state cleanly if closed via Hyprland killactive keybind
            onClosed: ShellState.closeIsland(islandId)

            LazyLoader {
                id: detachedLoader
                activeAsync: floatingWin.meta !== null
                source: floatingWin.meta ? floatingWin.meta.componentUrl : ""

                onActiveChanged: {
                    if (active && item) {
                        // Sync contract props before reparenting to avoid a 1-frame minimal flash
                        item.stage = floatingWin.pinnedMode;
                        item.detached = true;
                        item.windowRef = floatingWin;
                        item.parent = detachedMount;
                        item.anchors.fill = detachedMount;
                    }
                }
            }

            Binding {
                when: detachedLoader.active
                target: detachedLoader.active ? detachedLoader.item : null
                property: "stage"
                value: floatingWin.pinnedMode
            }

            Binding {
                when: detachedLoader.active
                target: detachedLoader.active ? detachedLoader.item : null
                property: "detached"
                value: true
            }

            Binding {
                when: detachedLoader.active
                target: detachedLoader.active ? detachedLoader.item : null
                property: "windowRef"
                value: floatingWin
            }

            PillSurface {
                id: detachedPill

                // Fill the exact FloatingWindow geometry so PillSurface animations never clip content
                anchors.fill: parent
                targetWidth: floatingWin.targetW
                targetHeight: floatingWin.targetH
                targetRadius: floatingWin.islandId === "iss"
                    ? (floatingWin.pinnedMode === "expanded" ? 28 : Math.round(floatingWin.targetH * 0.5))
                    : (floatingWin.pinnedMode === "expanded" ? Theme.radiusExpanded : 20)
                springMotion: false

                ColumnLayout {
                    id: detachedContent
                    anchors.fill: parent
                    anchors.leftMargin: floatingWin.padH / 2
                    anchors.rightMargin: floatingWin.padH / 2
                    anchors.topMargin: floatingWin.padV / 2
                    anchors.bottomMargin: floatingWin.padV / 2
                    spacing: floatingWin.chromeSpacing

                    IslandChrome {
                        id: detachedChrome
                        Layout.fillWidth: true
                        islandId: floatingWin.islandId
                        title: floatingWin.meta ? floatingWin.meta.name : floatingWin.islandId
                        icon: floatingWin.meta ? floatingWin.meta.icon : ""
                        accentColor: floatingWin.accentColor
                        detached: true
                        stage: floatingWin.pinnedMode
                        windowRef: floatingWin
                        opacity: (floatingWin.islandId === "iss" && !detachedChromeHover.hovered) ? 0.22 : 1.0

                        Behavior on opacity {
                            NumberAnimation {
                                duration: Theme.scaledDuration(180)
                                easing.type: Easing.OutCubic
                            }
                        }

                        HoverHandler {
                            id: detachedChromeHover
                            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad | PointerDevice.Stylus
                            acceptedPointerTypes: PointerDevice.Generic | PointerDevice.Finger | PointerDevice.Cursor | PointerDevice.Pen
                        }
                    }

                    Item {
                        id: detachedMount
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        implicitWidth: floatingWin.islandW
                        implicitHeight: floatingWin.islandH

                        Text {
                            anchors.centerIn: parent
                            visible: !detachedLoader.active
                            text: "Loading..."
                            color: Theme.textMuted
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontXs
                            textFormat: Text.PlainText
                        }
                    }
                }
            }
        }
    }
}
