import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import "../../core"

Item {
    id: dropdown

    // Array of { value: string, label: string, sublabel?: string }
    property var options: []
    property string currentValue: ""
    property string placeholder: "Select..."
    property int buttonWidth: 210
    property int maxMenuHeight: 240

    // Optional overlay parent (ReticleSettingsWindow root) so menu floats cleanly above siblings
    property Item overlayHost: null

    signal activated(string value)

    property bool open: false
    property int hoveredIndex: -1

    readonly property string currentLabel: {
        for (let i = 0; i < options.length; ++i) {
            if (String(options[i].value) === String(currentValue)) {
                return String(options[i].label || options[i].value);
            }
        }
        return placeholder;
    }

    implicitWidth: buttonWidth
    implicitHeight: 30
    width: buttonWidth
    height: 30
    opacity: enabled ? 1.0 : 0.45

    function openMenu() {
        if (!enabled || options.length === 0) {
            return;
        }
        open = true;
        hoveredIndex = -1;
        for (let i = 0; i < options.length; ++i) {
            if (String(options[i].value) === String(currentValue)) {
                hoveredIndex = i;
                break;
            }
        }
        if (overlayHost) {
            menuLayer.parent = overlayHost;
            menuLayer.anchors.fill = overlayHost;
            const pos = dropdown.mapToItem(overlayHost, 0, dropdown.height + 6);
            const menuW = Math.max(dropdown.width, 220);
            const menuH = Math.min(dropdown.maxMenuHeight, options.length * 32 + 12);
            const clampedX = Math.max(12, Math.min(overlayHost.width - menuW - 12, pos.x + dropdown.width - menuW));
            const openUp = (pos.y + menuH > overlayHost.height - 14) && (pos.y - dropdown.height - 12 - menuH > 12);
            menuCard.x = clampedX;
            menuCard.y = openUp ? (pos.y - dropdown.height - 12 - menuH) : pos.y;
            menuCard.width = menuW;
            menuCard.height = menuH;
        } else {
            menuLayer.parent = dropdown;
            menuLayer.anchors.fill = undefined;
            menuLayer.x = 0;
            menuLayer.y = dropdown.height + 6;
            menuLayer.width = dropdown.width;
            menuLayer.height = Math.min(dropdown.maxMenuHeight, options.length * 32 + 12);
            menuCard.x = 0;
            menuCard.y = 0;
            menuCard.width = menuLayer.width;
            menuCard.height = menuLayer.height;
        }
        menuLayer.visible = true;
        menuKeyScope.forceActiveFocus();
    }

    function closeMenu() {
        open = false;
        menuLayer.visible = false;
    }

    function selectIndex(idx) {
        if (idx < 0 || idx >= options.length) {
            return;
        }
        const val = String(options[idx].value);
        closeMenu();
        if (val !== String(currentValue)) {
            activated(val);
        }
    }

    Component.onDestruction: {
        closeMenu();
    }

    // Trigger pill (macOS Sequoia frosted pop-up button)
    Rectangle {
        id: triggerRect
        anchors.fill: parent
        radius: 8
        color: dropdown.open
            ? Qt.rgba(1, 1, 1, 0.14)
            : (triggerArea.containsMouse ? Qt.rgba(1, 1, 1, 0.11) : Qt.rgba(1, 1, 1, 0.07))
        border.width: 1
        border.color: dropdown.open
            ? Theme.accentSurface(Theme.toggleActiveBlue, 0.65)
            : Qt.rgba(1, 1, 1, 0.10)
        antialiasing: true

        Behavior on color {
            ColorAnimation { duration: Theme.scaledDuration(130); easing.type: Easing.OutCubic }
        }
        Behavior on border.color {
            ColorAnimation { duration: Theme.scaledDuration(130); easing.type: Easing.OutCubic }
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 8
            spacing: 6

            Text {
                Layout.fillWidth: true
                text: dropdown.currentLabel
                color: dropdown.options.length > 0 ? Qt.rgba(1, 1, 1, 0.92) : Qt.rgba(1, 1, 1, 0.45)
                font.family: Theme.fontFamily
                font.pixelSize: 12
                font.weight: Font.Medium
                elide: Text.ElideRight
                textFormat: Text.PlainText
            }

            // macOS double-chevron indicator in subtle accent badge
            Rectangle {
                Layout.preferredWidth: 16
                Layout.preferredHeight: 16
                radius: 4
                color: dropdown.open
                    ? Theme.toggleActiveBlue
                    : Qt.rgba(1, 1, 1, 0.10)
                antialiasing: true

                Shape {
                    anchors.centerIn: parent
                    width: 10
                    height: 12
                    preferredRendererType: Shape.CurveRenderer
                    antialiasing: true

                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: "#FFFFFF"
                        strokeWidth: 1.5
                        capStyle: ShapePath.RoundCap
                        joinStyle: ShapePath.RoundJoin
                        startX: 2.2; startY: 4.4
                        PathLine { x: 5.0; y: 1.8 }
                        PathLine { x: 7.8; y: 4.4 }
                    }

                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: "#FFFFFF"
                        strokeWidth: 1.5
                        capStyle: ShapePath.RoundCap
                        joinStyle: ShapePath.RoundJoin
                        startX: 2.2; startY: 7.6
                        PathLine { x: 5.0; y: 10.2 }
                        PathLine { x: 7.8; y: 7.6 }
                    }
                }
            }
        }

        MouseArea {
            id: triggerArea
            anchors.fill: parent
            enabled: dropdown.enabled && dropdown.options.length > 0
            hoverEnabled: true
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: {
                if (dropdown.open) {
                    dropdown.closeMenu();
                } else {
                    dropdown.openMenu();
                }
            }
        }
    }

    // In-window frosted popover layer (zero Wayland popups, zero Qt Fusion chrome)
    Item {
        id: menuLayer
        visible: false
        z: 999

        // Click-outside scrim inside the settings window
        MouseArea {
            anchors.fill: parent
            visible: dropdown.overlayHost !== null
            onClicked: dropdown.closeMenu()
        }

        FocusScope {
            id: menuKeyScope
            anchors.fill: parent

            Keys.onEscapePressed: event => {
                dropdown.closeMenu();
                event.accepted = true;
            }
            Keys.onDownPressed: event => {
                if (dropdown.options.length > 0) {
                    dropdown.hoveredIndex = (dropdown.hoveredIndex + 1) % dropdown.options.length;
                }
                event.accepted = true;
            }
            Keys.onUpPressed: event => {
                if (dropdown.options.length > 0) {
                    dropdown.hoveredIndex = (dropdown.hoveredIndex - 1 + dropdown.options.length) % dropdown.options.length;
                }
                event.accepted = true;
            }
            Keys.onReturnPressed: event => {
                if (dropdown.hoveredIndex >= 0) {
                    dropdown.selectIndex(dropdown.hoveredIndex);
                }
                event.accepted = true;
            }
            Keys.onEnterPressed: event => {
                if (dropdown.hoveredIndex >= 0) {
                    dropdown.selectIndex(dropdown.hoveredIndex);
                }
                event.accepted = true;
            }
        }

        Rectangle {
            id: menuCard
            radius: 10
            color: Qt.rgba(0.11, 0.11, 0.14, 0.97)
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.14)
            clip: true
            antialiasing: true

            ListView {
                id: optionList
                anchors.fill: parent
                anchors.margins: 5
                clip: true
                spacing: 2
                boundsBehavior: Flickable.StopAtBounds
                model: dropdown.options

                delegate: Rectangle {
                    id: optItem

                    required property var modelData
                    required property int index
                    readonly property bool isSelected: String(modelData.value) === String(dropdown.currentValue)
                    readonly property bool isHovered: dropdown.hoveredIndex === index || optMouse.containsMouse

                    width: optionList.width
                    height: 30
                    radius: 6
                    color: isHovered ? Theme.toggleActiveBlue : "transparent"
                    antialiasing: true

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 10
                        spacing: 8

                        // Crisp vector checkmark for selected option
                        Item {
                            Layout.preferredWidth: 12
                            Layout.preferredHeight: 12

                            Shape {
                                visible: optItem.isSelected
                                anchors.centerIn: parent
                                width: 11
                                height: 11
                                preferredRendererType: Shape.CurveRenderer
                                antialiasing: true

                                ShapePath {
                                    fillColor: "transparent"
                                    strokeColor: "#FFFFFF"
                                    strokeWidth: 1.8
                                    capStyle: ShapePath.RoundCap
                                    joinStyle: ShapePath.RoundJoin
                                    startX: 1.8; startY: 5.8
                                    PathLine { x: 4.5; y: 8.6 }
                                    PathLine { x: 9.4; y: 2.6 }
                                }
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: String(optItem.modelData.label || optItem.modelData.value)
                            color: optItem.isHovered
                                ? "#FFFFFF"
                                : (optItem.isSelected ? Qt.rgba(1, 1, 1, 0.96) : Qt.rgba(1, 1, 1, 0.84))
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.weight: optItem.isSelected ? Font.DemiBold : Font.Normal
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                        }
                    }

                    MouseArea {
                        id: optMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: dropdown.hoveredIndex = optItem.index
                        onClicked: dropdown.selectIndex(optItem.index)
                    }
                }
            }
        }
    }
}
