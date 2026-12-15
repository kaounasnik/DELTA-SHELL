import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Widgets
import "../../core"
import "../../components"

Item {
    id: strip

    property var activeMenuItem: null

    readonly property var trayItems: {
        const raw = (SystemTray.items && SystemTray.items.values)
            ? SystemTray.items.values
            : [];
        const filtered = [];
        for (let i = 0; i < raw.length; ++i) {
            const item = raw[i];
            if (!item) {
                continue;
            }
            const _id = item.id;
            const _title = item.title;
            const _icon = item.icon;
            if (!isIgnoredTrayItem(item)) {
                filtered.push(item);
            }
        }
        return filtered;
    }
    readonly property int itemCount: trayItems.length
    readonly property bool hasItems: itemCount > 0

    function isIgnoredTrayItem(item) {
        if (!item) {
            return true;
        }
        const id = String(item.id || "").toLowerCase();
        const title = String(item.title || "").toLowerCase();
        const icon = String(item.icon || "").toLowerCase();
        return id.indexOf("blueman") !== -1
            || title.indexOf("blueman") !== -1
            || icon.indexOf("blueman") !== -1;
    }

    signal menuRequested(var trayItem, Item anchorItem)
    signal menuCloseRequested()

    implicitWidth: trayRow.implicitWidth
    implicitHeight: Theme.islandMinimalSize
    width: implicitWidth
    height: Theme.islandMinimalSize

    function resolveTrayIcon(rawIcon) {
        const s = String(rawIcon || "").trim();
        if (s.length === 0) {
            return "";
        }
        if (s.indexOf("image://") === 0 || s.indexOf("file://") === 0 || s.indexOf("qrc:/") === 0) {
            return s;
        }
        if (s.indexOf("/") === 0) {
            return "file://" + s;
        }
        return Quickshell.iconPath(s, true);
    }

    function fallbackInitial(item) {
        if (!item) {
            return "•";
        }
        const raw = String(item.title || item.id || "").trim();
        return raw.length > 0 ? raw.charAt(0).toUpperCase() : "•";
    }

    Row {
        id: trayRow
        anchors.verticalCenter: parent.verticalCenter
        spacing: Theme.slotSpacing

        add: Transition {
            NumberAnimation {
                properties: "opacity"
                from: 0.0
                to: 1.0
                duration: Theme.scaledDuration(180)
                easing.type: Easing.OutExpo
            }
            NumberAnimation {
                properties: "scale"
                from: 0.72
                to: 1.0
                duration: Theme.scaledDuration(200)
                easing.type: Easing.OutExpo
            }
        }

        move: Transition {
            NumberAnimation {
                properties: "x"
                duration: Theme.scaledDuration(180)
                easing.type: Easing.OutExpo
            }
        }

        Repeater {
            id: trayRepeater
            model: ScriptModel {
                values: strip.trayItems
            }

            delegate: Item {
                id: traySlot

                required property SystemTrayItem modelData

                readonly property bool isMenuOpen: strip.activeMenuItem === modelData
                readonly property string resolvedIcon: strip.resolveTrayIcon(modelData ? modelData.icon : "")

                width: Theme.islandMinimalSize
                height: Theme.islandMinimalSize
                scale: slotArea.pressed ? 0.92 : 1.0

                Behavior on scale {
                    NumberAnimation {
                        duration: Theme.scaledDuration(140)
                        easing.type: Easing.OutCubic
                    }
                }

                // Subtle circular frosted hover / active halo (never opens an extended stage)
                Rectangle {
                    anchors.fill: parent
                    radius: height / 2
                    antialiasing: true
                    color: traySlot.isMenuOpen
                        ? Qt.rgba(1, 1, 1, 0.16)
                        : (slotArea.containsMouse ? Qt.rgba(1, 1, 1, 0.10) : "transparent")

                    Behavior on color {
                        ColorAnimation {
                            duration: Theme.scaledDuration(150)
                            easing.type: Easing.OutCubic
                        }
                    }
                }

                IconImage {
                    id: trayIconImg
                    anchors.centerIn: parent
                    implicitSize: 18
                    source: traySlot.resolvedIcon
                    mipmap: true
                    asynchronous: true
                    backer.smooth: true
                    visible: traySlot.resolvedIcon.length > 0 && status !== Image.Error
                }

                // Quiet monogram fallback if an app omits or breaks its tray icon
                Rectangle {
                    anchors.centerIn: parent
                    visible: !trayIconImg.visible
                    width: 20
                    height: 20
                    radius: 10
                    color: Qt.rgba(1, 1, 1, 0.12)

                    Text {
                        anchors.centerIn: parent
                        text: strip.fallbackInitial(traySlot.modelData)
                        color: Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        textFormat: Text.PlainText
                    }
                }

                MouseArea {
                    id: slotArea
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                    cursorShape: Qt.PointingHandCursor

                    onEntered: {
                        // Never trigger an extended stage; dismiss any neighbor hover card cleanly
                        if (ShellState.hoveredId !== "") {
                            ShellState.setHovered("");
                        }
                    }

                    onClicked: mouse => {
                        const item = traySlot.modelData;
                        if (!item) {
                            return;
                        }
                        if (mouse.button === Qt.LeftButton) {
                            if (item.onlyMenu && item.hasMenu) {
                                strip.menuRequested(item, traySlot);
                            } else {
                                strip.menuCloseRequested();
                                item.activate();
                            }
                        } else if (mouse.button === Qt.MiddleButton) {
                            strip.menuCloseRequested();
                            item.secondaryActivate();
                        } else if (mouse.button === Qt.RightButton) {
                            if (item.hasMenu) {
                                strip.menuRequested(item, traySlot);
                            }
                        }
                    }

                    onWheel: wheel => {
                        const item = traySlot.modelData;
                        if (!item) {
                            return;
                        }
                        if (wheel.angleDelta.y !== 0) {
                            item.scroll(wheel.angleDelta.y, false);
                            wheel.accepted = true;
                        } else if (wheel.angleDelta.x !== 0) {
                            item.scroll(wheel.angleDelta.x, true);
                            wheel.accepted = true;
                        }
                    }
                }
            }
        }
    }
}
