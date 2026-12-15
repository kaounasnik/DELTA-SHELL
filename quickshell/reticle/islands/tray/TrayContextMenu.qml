import QtQuick
import Quickshell
import Quickshell.Widgets
import "../../core"
import "../../components"

FocusScope {
    id: menuRoot

    property var trayItem: null
    property var menuStack: []
    property bool open: false

    signal closeRequested()

    readonly property bool isSubmenu: menuStack.length > 0
    readonly property var currentHandle: isSubmenu
        ? menuStack[menuStack.length - 1].handle
        : (trayItem ? trayItem.menu : null)
    readonly property string headerTitle: isSubmenu
        ? menuStack[menuStack.length - 1].title
        : (trayItem ? String(trayItem.title || trayItem.id || "").trim() : "")

    readonly property int menuWidth: 224
    readonly property int pad: 6
    readonly property int maxBodyHeight: 360

    implicitWidth: menuWidth
    implicitHeight: Math.max(44, Math.min(maxBodyHeight, menuColumn.implicitHeight) + pad * 2)
    width: implicitWidth
    height: implicitHeight

    onTrayItemChanged: {
        menuStack = [];
    }

    onOpenChanged: {
        if (!open) {
            menuStack = [];
        } else {
            forceActiveFocus();
        }
    }

    Keys.onEscapePressed: event => {
        if (menuRoot.isSubmenu) {
            const next = menuRoot.menuStack.slice(0, menuRoot.menuStack.length - 1);
            menuRoot.menuStack = next;
        } else {
            menuRoot.closeRequested();
        }
        event.accepted = true;
    }

    function resolveEntryIcon(rawIcon) {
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

    QsMenuOpener {
        id: menuOpener
        menu: menuRoot.open ? menuRoot.currentHandle : null
    }

    // Pure #000000 OLED Apple context menu surface (concentric 16px outer / 10px inner with 6px padding)
    Rectangle {
        id: menuSurface
        anchors.fill: parent
        radius: 16
        color: Theme.bgPill
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.11)
        clip: true
        antialiasing: true

        // Absorb background clicks inside the menu card
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
        }

        Flickable {
            id: menuFlickable
            anchors.fill: parent
            anchors.margins: menuRoot.pad
            contentWidth: width
            contentHeight: menuColumn.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            interactive: contentHeight > height

            Column {
                id: menuColumn
                width: menuFlickable.width
                spacing: 2

                // Optional top app title or clickable submenu back row
                Item {
                    visible: menuRoot.isSubmenu || menuRoot.headerTitle.length > 0
                    width: menuColumn.width
                    height: visible ? 28 : 0

                    Rectangle {
                        anchors.fill: parent
                        radius: 10
                        color: (menuRoot.isSubmenu && backArea.containsMouse)
                            ? Qt.rgba(1, 1, 1, 0.12)
                            : "transparent"

                        Row {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            spacing: 6

                            Text {
                                visible: menuRoot.isSubmenu
                                anchors.verticalCenter: parent.verticalCenter
                                text: "‹"
                                color: Theme.textPrimary
                                font.family: Theme.fontFamily
                                font.pixelSize: 15
                                font.weight: Font.DemiBold
                                textFormat: Text.PlainText
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - (menuRoot.isSubmenu ? 16 : 0)
                                text: menuRoot.headerTitle
                                color: menuRoot.isSubmenu ? Theme.textPrimary : Theme.textMuted
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                            }
                        }

                        MouseArea {
                            id: backArea
                            anchors.fill: parent
                            enabled: menuRoot.isSubmenu
                            hoverEnabled: true
                            cursorShape: menuRoot.isSubmenu ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: {
                                menuRoot.menuStack = menuRoot.menuStack.slice(0, menuRoot.menuStack.length - 1);
                            }
                        }
                    }
                }

                // Hairline separator below title/back header
                Item {
                    visible: menuRoot.isSubmenu || menuRoot.headerTitle.length > 0
                    width: menuColumn.width
                    height: visible ? 7 : 0

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: 6
                        anchors.rightMargin: 6
                        height: 1
                        color: Qt.rgba(1, 1, 1, 0.08)
                    }
                }

                Repeater {
                    id: entryRepeater
                    model: menuOpener.children

                    delegate: Item {
                        id: entryItem

                        required property QsMenuEntry modelData

                        readonly property bool isSep: modelData && modelData.isSeparator === true
                        readonly property bool isEnabled: modelData && modelData.enabled !== false
                        readonly property bool hasSub: modelData && modelData.hasChildren === true
                        readonly property int btnType: modelData ? modelData.buttonType : QsMenuButtonType.None
                        readonly property bool isChecked: modelData && modelData.checkState === Qt.Checked
                        readonly property string entryIcon: (!isSep && modelData) ? menuRoot.resolveEntryIcon(modelData.icon) : ""
                        readonly property bool hasLeadingVisual: btnType !== QsMenuButtonType.None || entryIcon.length > 0

                        width: menuColumn.width
                        height: isSep ? 9 : 28

                        // Separator row
                        Rectangle {
                            visible: entryItem.isSep
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.leftMargin: 6
                            anchors.rightMargin: 6
                            height: 1
                            color: Qt.rgba(1, 1, 1, 0.08)
                        }

                        // Action / Submenu / Checkable row
                        Rectangle {
                            visible: !entryItem.isSep
                            anchors.fill: parent
                            radius: 10
                            color: {
                                if (!entryItem.isEnabled) return "transparent";
                                if (entryArea.pressed) return Qt.rgba(1, 1, 1, 0.18);
                                if (entryArea.containsMouse) return Qt.rgba(1, 1, 1, 0.12);
                                return "transparent";
                            }
                            antialiasing: true

                            Behavior on color {
                                ColorAnimation {
                                    duration: Theme.scaledDuration(110)
                                    easing.type: Easing.OutCubic
                                }
                            }

                            Item {
                                id: leadingSlot
                                visible: entryItem.hasLeadingVisual
                                anchors.left: parent.left
                                anchors.leftMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                width: 16
                                height: 16

                                // CheckBox checkmark
                                IconGlyph {
                                    visible: entryItem.btnType === QsMenuButtonType.CheckBox && entryItem.isChecked
                                    anchors.centerIn: parent
                                    glyph: "\uf00c"
                                    color: Theme.textPrimary
                                    size: 11
                                }

                                // RadioButton indicator dot
                                Rectangle {
                                    visible: entryItem.btnType === QsMenuButtonType.RadioButton && entryItem.isChecked
                                    anchors.centerIn: parent
                                    width: 6
                                    height: 6
                                    radius: 3
                                    color: Theme.textPrimary
                                }

                                // Optional menu item icon
                                IconImage {
                                    visible: entryItem.btnType === QsMenuButtonType.None
                                        && entryItem.entryIcon.length > 0
                                        && status !== Image.Error
                                    anchors.centerIn: parent
                                    implicitSize: 14
                                    source: entryItem.entryIcon
                                    mipmap: true
                                    asynchronous: true
                                    backer.smooth: true
                                }
                            }

                            Text {
                                id: labelText
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: entryItem.hasLeadingVisual ? leadingSlot.right : parent.left
                                anchors.leftMargin: entryItem.hasLeadingVisual ? 7 : 10
                                anchors.right: entryItem.hasSub ? chevronText.left : parent.right
                                anchors.rightMargin: entryItem.hasSub ? 6 : 10
                                text: entryItem.modelData ? entryItem.modelData.text : ""
                                color: entryItem.isEnabled
                                    ? Theme.textPrimary
                                    : Qt.rgba(1, 1, 1, 0.35)
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontXs
                                font.weight: Font.Medium
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                            }

                            Text {
                                id: chevronText
                                visible: entryItem.hasSub
                                anchors.right: parent.right
                                anchors.rightMargin: 9
                                anchors.verticalCenter: parent.verticalCenter
                                text: "›"
                                color: entryItem.isEnabled ? Theme.textMuted : Qt.rgba(1, 1, 1, 0.25)
                                font.family: Theme.fontFamily
                                font.pixelSize: 14
                                font.weight: Font.DemiBold
                                textFormat: Text.PlainText
                            }

                            MouseArea {
                                id: entryArea
                                anchors.fill: parent
                                enabled: entryItem.isEnabled
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton
                                cursorShape: entryItem.isEnabled ? Qt.PointingHandCursor : Qt.ArrowCursor

                                onClicked: {
                                    const entry = entryItem.modelData;
                                    if (!entry || !entryItem.isEnabled) {
                                        return;
                                    }
                                    if (entry.hasChildren) {
                                        const next = menuRoot.menuStack.slice();
                                        next.push({
                                            title: String(entry.text || "Submenu"),
                                            handle: entry
                                        });
                                        menuRoot.menuStack = next;
                                    } else {
                                        entry.triggered();
                                        menuRoot.closeRequested();
                                    }
                                }
                            }
                        }
                    }
                }

                // Quiet placeholder while DBusMenu layout hydrates
                Item {
                    visible: entryRepeater.count === 0
                    width: menuColumn.width
                    height: 28

                    Text {
                        anchors.centerIn: parent
                        text: "No menu actions"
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
