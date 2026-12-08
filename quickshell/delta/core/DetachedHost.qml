import QtQuick
import QtQuick.Layouts
import Quickshell
import "."
import "../components"

Scope {
    id: detachedHost

    Variants {
        model: ShellState.detachedIds

        FloatingWindow {
            id: floatingWin

            required property string modelData
            readonly property string islandId: modelData
            readonly property var meta: IslandRegistry.get(islandId)
            readonly property color accentColor: IslandRegistry.accentColor(islandId)
            readonly property string pinnedMode: ShellState.detachedMode(islandId)

            // CRITICAL: Static title declared directly at creation time so Hyprland's
            // static float/chrome rule matches on initial map.
            title: "delta-island:" + modelData
            color: "transparent"

            implicitWidth: Math.ceil(detachedPill.width)
            implicitHeight: Math.ceil(detachedPill.height)

            // Sync state cleanly if closed via Hyprland killactive keybind
            onClosed: ShellState.closeIsland(islandId)

            LazyLoader {
                id: detachedLoader
                activeAsync: floatingWin.meta !== null
                source: floatingWin.meta ? floatingWin.meta.componentUrl : ""

                onActiveChanged: {
                    if (active && item) {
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

                anchors.top: parent.top
                anchors.left: parent.left

                targetWidth: detachedContent.implicitWidth + 20
                targetHeight: detachedContent.implicitHeight + 16
                targetRadius: floatingWin.pinnedMode === "expanded" ? Theme.radiusExpanded : 20
                springMotion: false

                ColumnLayout {
                    id: detachedContent
                    anchors.centerIn: parent
                    spacing: 8

                    IslandChrome {
                        Layout.fillWidth: true
                        islandId: floatingWin.islandId
                        title: floatingWin.meta ? floatingWin.meta.name : floatingWin.islandId
                        icon: floatingWin.meta ? floatingWin.meta.icon : ""
                        accentColor: floatingWin.accentColor
                        detached: true
                        stage: floatingWin.pinnedMode
                        windowRef: floatingWin
                    }

                    Item {
                        id: detachedMount
                        Layout.alignment: Qt.AlignHCenter | Qt.AlignVCenter
                        implicitWidth: detachedLoader.active
                            ? Math.max(160, detachedLoader.item.implicitWidth)
                            : 180
                        implicitHeight: detachedLoader.active
                            ? Math.max(36, detachedLoader.item.implicitHeight)
                            : 44

                        Text {
                            anchors.centerIn: parent
                            visible: !detachedLoader.active
                            text: "Loading..."
                            color: Theme.textMuted
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontXs
                        }
                    }
                }
            }
        }
    }
}
