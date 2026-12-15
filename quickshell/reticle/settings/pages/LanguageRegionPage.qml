import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import "../../core"
import "../../services"
import "../components"

ColumnLayout {
    id: page

    property Item overlayHost: null

    // Inline Edit Drawer state
    property int editingIndex: -1
    property string editLayoutCode: ""
    property string editVariantCode: ""

    // Inline Add Layout Picker Sheet state
    property bool addSheetOpen: false
    property string addSearchQuery: ""
    property string addSelectedLayoutCode: ""
    property string addSelectedVariantCode: ""

    readonly property var filteredCatalogLayouts: {
        const list = Array.isArray(KeyboardLayoutService.catalogLayouts)
            ? KeyboardLayoutService.catalogLayouts
            : [];
        const q = addSearchQuery.trim().toLowerCase();
        if (q.length === 0) {
            return list;
        }
        const out = [];
        for (let i = 0; i < list.length; ++i) {
            const item = list[i];
            if (!item) continue;
            const code = String(item.code || "").toLowerCase();
            const name = String(item.name || "").toLowerCase();
            if (name.indexOf(q) !== -1 || code.indexOf(q) !== -1) {
                out.push(item);
            }
        }
        return out;
    }

    readonly property var catalogDropdownOptions: {
        const list = Array.isArray(KeyboardLayoutService.catalogLayouts)
            ? KeyboardLayoutService.catalogLayouts
            : [];
        const out = [];
        for (let i = 0; i < list.length; ++i) {
            const item = list[i];
            if (!item || !item.code) continue;
            out.push({
                value: String(item.code),
                label: String(item.name || item.code) + " (" + String(item.code).toUpperCase() + ")"
            });
        }
        return out;
    }

    readonly property string addSelectedLayoutName: {
        const list = Array.isArray(KeyboardLayoutService.catalogLayouts)
            ? KeyboardLayoutService.catalogLayouts
            : [];
        for (let i = 0; i < list.length; ++i) {
            if (list[i] && String(list[i].code) === addSelectedLayoutCode) {
                return String(list[i].name || list[i].code);
            }
        }
        return "";
    }

    readonly property string addSelectedVariantLabel: {
        if (addSelectedVariantCode.length === 0) {
            return "Default";
        }
        const opts = KeyboardLayoutService.variantsForLayout(addSelectedLayoutCode);
        for (let i = 0; i < opts.length; ++i) {
            if (String(opts[i].value) === addSelectedVariantCode) {
                return String(opts[i].label || addSelectedVariantCode);
            }
        }
        return addSelectedVariantCode;
    }

    Layout.fillWidth: true
    spacing: 20

    Component.onCompleted: {
        KeyboardLayoutService.refresh();
    }

    function openEditFor(idx, item) {
        if (!item) return;
        addSheetOpen = false;
        if (editingIndex === idx) {
            closeEdit();
            return;
        }
        editingIndex = idx;
        editLayoutCode = String(item.layout || "");
        editVariantCode = String(item.variant || "");
    }

    function closeEdit() {
        editingIndex = -1;
        editLayoutCode = "";
        editVariantCode = "";
    }

    function openAddSheet() {
        closeEdit();
        addSheetOpen = true;
        addSearchQuery = "";
        addSelectedVariantCode = "";
        if (addSelectedLayoutCode.length === 0) {
            const list = KeyboardLayoutService.catalogLayouts;
            if (Array.isArray(list) && list.length > 0) {
                // Default to Greek if not configured yet, otherwise first unconfigured layout
                let fallback = String(list[0].code || "us");
                const existing = {};
                for (let i = 0; i < KeyboardLayoutService.configuredLayouts.length; ++i) {
                    existing[String(KeyboardLayoutService.configuredLayouts[i].layout || "")] = true;
                }
                for (let j = 0; j < list.length; ++j) {
                    if (list[j] && !existing[String(list[j].code || "")]) {
                        fallback = String(list[j].code);
                        break;
                    }
                }
                addSelectedLayoutCode = fallback;
            }
        }
        Qt.callLater(() => {
            if (page.addSheetOpen) {
                addSearchInput.forceActiveFocus();
            }
        });
    }

    function closeAddSheet() {
        addSheetOpen = false;
        addSearchQuery = "";
    }

    // =========================================================================
    // LIVE FORMAT PREVIEW CARD (UPDATES IMMEDIATELY ON EVERY CHANGE)
    // =========================================================================
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: previewRow.implicitHeight + 32
        radius: 14
        color: Qt.rgba(1, 1, 1, 0.045)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.08)
        antialiasing: true

        RowLayout {
            id: previewRow
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: 20
            anchors.rightMargin: 20
            spacing: 16

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 3

                Text {
                    text: SystemService.timeMinimal
                    color: "#FFFFFF"
                    font.family: Theme.fontFamily
                    font.pixelSize: 28
                    font.weight: Font.Bold
                    font.features: ({ "tnum": 1 })
                    textFormat: Text.PlainText
                }

                Text {
                    text: SystemService.dateLong + "  ·  " + SystemService.dateShort
                    color: Qt.rgba(1, 1, 1, 0.58)
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    font.features: ({ "tnum": 1 })
                    textFormat: Text.PlainText
                }
            }

            // Live sample measurement chips
            ColumnLayout {
                Layout.alignment: Qt.AlignVCenter
                spacing: 6

                Rectangle {
                    Layout.alignment: Qt.AlignRight
                    implicitWidth: sampleTempTxt.implicitWidth + 18
                    implicitHeight: 24
                    radius: 12
                    color: Qt.rgba(1, 1, 1, 0.07)
                    antialiasing: true

                    Text {
                        id: sampleTempTxt
                        anchors.centerIn: parent
                        text: "Sample: " + SettingsService.formatTemp(21, true) + " · " + SettingsService.formatWind(18)
                        color: Qt.rgba(1, 1, 1, 0.84)
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        font.features: ({ "tnum": 1 })
                        textFormat: Text.PlainText
                    }
                }

                Text {
                    Layout.alignment: Qt.AlignRight
                    text: SettingsService.unitSystem === "imperial" ? "Imperial Units" : "Metric Units"
                    color: Qt.rgba(1, 1, 1, 0.44)
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    textFormat: Text.PlainText
                }
            }
        }
    }

    // =========================================================================
    // KEYBOARD LAYOUTS GROUP (LIVE HYPRLAND XKB + PERSISTENT DROP-IN)
    // =========================================================================
    SettingsGroup {
        title: "Keyboard Layouts"
        footerText: "The first layout is used as the primary layout for Hyprland keybinds."

        headerAction: [
            Rectangle {
                visible: KeyboardLayoutService.applying
                Layout.preferredWidth: applyingTxt.implicitWidth + 16
                Layout.preferredHeight: 22
                radius: 11
                color: Theme.accentSurface(Theme.toggleActiveBlue, 0.18)
                antialiasing: true

                Text {
                    id: applyingTxt
                    anchors.centerIn: parent
                    text: "Applying..."
                    color: Theme.toggleActiveBlue
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.weight: Font.DemiBold
                    textFormat: Text.PlainText
                }
            }
        ]

        // Loading fallback row before first status hydration
        SettingsRow {
            visible: KeyboardLayoutService.configuredLayouts.length === 0
            settingKey: "region-kbd-layouts"
            title: KeyboardLayoutService.loading ? "Loading keyboard layouts..." : "No keyboard layouts detected"
            subtitle: KeyboardLayoutService.loading
                ? "Reading live Hyprland input configuration"
                : "Click Add Layout below to configure a keyboard layout"
        }

        // Ordered active configured layouts list
        Repeater {
            model: KeyboardLayoutService.configuredLayouts

            delegate: ColumnLayout {
                id: layoutDelegate

                required property var modelData
                required property int index

                readonly property string code: String(modelData.layout || "us")
                readonly property string codeUpper: code.toUpperCase()
                readonly property string label: String(modelData.label || codeUpper)
                readonly property string variantCode: String(modelData.variant || "")
                readonly property string variantLabel: String(modelData.variantLabel || "Default")
                readonly property bool isPrimary: index === 0
                readonly property bool isActive: index === KeyboardLayoutService.activeLayoutIndex
                readonly property bool isEditing: page.editingIndex === index
                readonly property int totalCount: KeyboardLayoutService.configuredLayouts.length

                Layout.fillWidth: true
                spacing: 0

                SettingsRow {
                    minRowHeight: 52
                    settingKey: layoutDelegate.index === 0 ? "region-kbd-layouts" : ""
                    title: layoutDelegate.label
                    subtitle: layoutDelegate.variantLabel
                    showDivider: !layoutDelegate.isEditing

                    leading: [
                        // Clickable uppercase code badge — Apple Blue when active
                        Rectangle {
                            id: codeBadge
                            Layout.preferredWidth: Math.max(36, codeBadgeTxt.implicitWidth + 14)
                            Layout.preferredHeight: 26
                            radius: 7
                            scale: codeBadgeMouse.pressed ? 0.94 : 1.0
                            color: layoutDelegate.isActive
                                ? Theme.toggleActiveBlue
                                : (codeBadgeMouse.containsMouse
                                    ? Qt.rgba(1, 1, 1, 0.18)
                                    : Qt.rgba(1, 1, 1, 0.10))
                            antialiasing: true

                            Behavior on color {
                                ColorAnimation { duration: Theme.scaledDuration(140); easing.type: Easing.OutCubic }
                            }
                            Behavior on scale {
                                NumberAnimation { duration: Theme.scaledDuration(90); easing.type: Easing.OutCubic }
                            }

                            Text {
                                id: codeBadgeTxt
                                anchors.centerIn: parent
                                text: layoutDelegate.codeUpper
                                color: layoutDelegate.isActive ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.88)
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                                font.letterSpacing: 0.4
                                font.features: ({ "tnum": 1 })
                                textFormat: Text.PlainText
                            }

                            MouseArea {
                                id: codeBadgeMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: KeyboardLayoutService.switchActiveLayout(layoutDelegate.index)
                            }
                        }
                    ]

                    // Subtle "Primary" pill on index 0
                    Rectangle {
                        visible: layoutDelegate.isPrimary
                        Layout.preferredWidth: primaryPillTxt.implicitWidth + 14
                        Layout.preferredHeight: 20
                        radius: 10
                        color: Qt.rgba(1, 1, 1, 0.08)
                        antialiasing: true

                        Text {
                            id: primaryPillTxt
                            anchors.centerIn: parent
                            text: "Primary"
                            color: Qt.rgba(1, 1, 1, 0.66)
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.weight: Font.Medium
                            textFormat: Text.PlainText
                        }
                    }

                    // Compact action controls: Move Up, Move Down, Edit, Remove
                    SettingsIconButton {
                        kind: "up"
                        enabled: layoutDelegate.index > 0 && !KeyboardLayoutService.applying
                        onTriggered: {
                            page.closeEdit();
                            KeyboardLayoutService.moveLayout(layoutDelegate.index, layoutDelegate.index - 1);
                        }
                    }

                    SettingsIconButton {
                        kind: "down"
                        enabled: layoutDelegate.index < (layoutDelegate.totalCount - 1) && !KeyboardLayoutService.applying
                        onTriggered: {
                            page.closeEdit();
                            KeyboardLayoutService.moveLayout(layoutDelegate.index, layoutDelegate.index + 1);
                        }
                    }

                    SettingsIconButton {
                        kind: "edit"
                        active: layoutDelegate.isEditing
                        enabled: !KeyboardLayoutService.applying
                        onTriggered: page.openEditFor(layoutDelegate.index, layoutDelegate.modelData)
                    }

                    SettingsIconButton {
                        kind: "remove"
                        destructive: true
                        enabled: layoutDelegate.totalCount > 1 && !KeyboardLayoutService.applying
                        onTriggered: {
                            page.closeEdit();
                            KeyboardLayoutService.removeLayout(layoutDelegate.index);
                        }
                    }
                }

                // Inline Editor Drawer (layout + variant picker, zero Wayland popups)
                Item {
                    visible: layoutDelegate.isEditing
                    Layout.fillWidth: true
                    Layout.preferredHeight: visible ? (editCard.implicitHeight + 16) : 0

                    Rectangle {
                        id: editCard
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        anchors.verticalCenter: parent.verticalCenter
                        implicitHeight: editCol.implicitHeight + 24
                        radius: 10
                        color: Qt.rgba(1, 1, 1, 0.05)
                        border.width: 1
                        border.color: Qt.rgba(1, 1, 1, 0.10)
                        antialiasing: true

                        ColumnLayout {
                            id: editCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 10

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 12

                                Text {
                                    Layout.fillWidth: true
                                    text: "Layout"
                                    color: Qt.rgba(1, 1, 1, 0.78)
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                    textFormat: Text.PlainText
                                }

                                SettingsDropdown {
                                    overlayHost: page.overlayHost
                                    buttonWidth: 240
                                    currentValue: page.editLayoutCode
                                    placeholder: "Select layout..."
                                    options: page.catalogDropdownOptions
                                    onActivated: val => {
                                        page.editLayoutCode = val;
                                        page.editVariantCode = "";
                                    }
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 12

                                Text {
                                    Layout.fillWidth: true
                                    text: "Variant"
                                    color: Qt.rgba(1, 1, 1, 0.78)
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                    textFormat: Text.PlainText
                                }

                                SettingsDropdown {
                                    overlayHost: page.overlayHost
                                    buttonWidth: 240
                                    currentValue: page.editVariantCode
                                    placeholder: "Default"
                                    options: KeyboardLayoutService.variantsForLayout(page.editLayoutCode)
                                    onActivated: val => page.editVariantCode = val
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                Item { Layout.fillWidth: true }

                                SettingsPillButton {
                                    label: "Cancel"
                                    onTriggered: page.closeEdit()
                                }

                                SettingsPillButton {
                                    label: "Save"
                                    primary: true
                                    onTriggered: {
                                        if (KeyboardLayoutService.updateLayout(
                                                layoutDelegate.index,
                                                page.editLayoutCode,
                                                page.editVariantCode
                                            )) {
                                            page.closeEdit();
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Bottom hairline separating open edit drawer from next row
                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        anchors.bottom: parent.bottom
                        height: 1
                        color: Qt.rgba(1, 1, 1, 0.07)
                    }
                }
            }
        }

        // Inline Error Banner (only visible on validation/apply failure)
        Item {
            visible: KeyboardLayoutService.lastError.length > 0
            Layout.fillWidth: true
            Layout.preferredHeight: visible ? (kbdErrBox.implicitHeight + 12) : 0

            Rectangle {
                id: kbdErrBox
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                implicitHeight: kbdErrTxt.implicitHeight + 14
                radius: 8
                color: Theme.accentSurface(Theme.critical, 0.16)
                antialiasing: true

                Text {
                    id: kbdErrTxt
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    text: KeyboardLayoutService.lastError
                    color: Theme.critical
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    wrapMode: Text.WordWrap
                    textFormat: Text.PlainText
                }
            }
        }

        // "+ Add Layout" trigger row + expandable frosted picker sheet
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0

            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 46

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    spacing: 10

                    Rectangle {
                        id: addToggleBtn
                        Layout.preferredWidth: addBtnRow.implicitWidth + 18
                        Layout.preferredHeight: 28
                        radius: 14
                        scale: addBtnMouse.pressed ? 0.95 : 1.0
                        color: page.addSheetOpen
                            ? Qt.rgba(1, 1, 1, 0.14)
                            : (addBtnMouse.containsMouse
                                ? Theme.accentSurface(Theme.toggleActiveBlue, 0.24)
                                : Theme.accentSurface(Theme.toggleActiveBlue, 0.16))
                        antialiasing: true

                        Behavior on color {
                            ColorAnimation { duration: Theme.scaledDuration(130); easing.type: Easing.OutCubic }
                        }
                        Behavior on scale {
                            NumberAnimation { duration: Theme.scaledDuration(90); easing.type: Easing.OutCubic }
                        }

                        RowLayout {
                            id: addBtnRow
                            anchors.centerIn: parent
                            spacing: 6

                            Shape {
                                Layout.preferredWidth: 11
                                Layout.preferredHeight: 11
                                preferredRendererType: Shape.CurveRenderer
                                antialiasing: true

                                ShapePath {
                                    strokeColor: page.addSheetOpen ? "#FFFFFF" : Theme.toggleActiveBlue
                                    fillColor: "transparent"
                                    strokeWidth: 1.8
                                    capStyle: ShapePath.RoundCap
                                    startX: 5.5; startY: 1.5
                                    PathLine { x: 5.5; y: 9.5 }
                                }
                                ShapePath {
                                    strokeColor: page.addSheetOpen ? "#FFFFFF" : Theme.toggleActiveBlue
                                    fillColor: "transparent"
                                    strokeWidth: 1.8
                                    capStyle: ShapePath.RoundCap
                                    startX: 1.5; startY: 5.5
                                    PathLine { x: 9.5; y: 5.5 }
                                }
                            }

                            Text {
                                text: page.addSheetOpen ? "Close Picker" : "Add Layout"
                                color: page.addSheetOpen ? "#FFFFFF" : Theme.toggleActiveBlue
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                                textFormat: Text.PlainText
                            }
                        }

                        MouseArea {
                            id: addBtnMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (page.addSheetOpen) {
                                    page.closeAddSheet();
                                } else {
                                    page.openAddSheet();
                                }
                            }
                        }
                    }

                    Item { Layout.fillWidth: true }

                    Text {
                        text: KeyboardLayoutService.configuredLayouts.length
                            + (KeyboardLayoutService.configuredLayouts.length === 1 ? " layout" : " layouts")
                        color: Qt.rgba(1, 1, 1, 0.42)
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.features: ({ "tnum": 1 })
                        textFormat: Text.PlainText
                    }
                }

                Rectangle {
                    visible: !page.addSheetOpen
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    anchors.bottom: parent.bottom
                    height: 1
                    color: Qt.rgba(1, 1, 1, 0.07)
                }
            }

            // Frosted macOS-style inline Add Layout Picker Sheet
            Item {
                visible: page.addSheetOpen
                Layout.fillWidth: true
                Layout.preferredHeight: visible ? (addSheetCard.implicitHeight + 16) : 0

                Rectangle {
                    id: addSheetCard
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    anchors.top: parent.top
                    anchors.topMargin: 2
                    implicitHeight: addSheetCol.implicitHeight + 24
                    radius: 10
                    color: Qt.rgba(1, 1, 1, 0.05)
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.10)
                    antialiasing: true

                    ColumnLayout {
                        id: addSheetCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        spacing: 10

                        // Live search bar (filters by language name OR layout code)
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 32
                            radius: 7
                            color: Qt.rgba(0, 0, 0, 0.34)
                            border.width: 1
                            border.color: addSearchInput.activeFocus
                                ? Theme.accentSurface(Theme.toggleActiveBlue, 0.72)
                                : Qt.rgba(1, 1, 1, 0.10)
                            antialiasing: true

                            Behavior on border.color {
                                ColorAnimation { duration: Theme.scaledDuration(130); easing.type: Easing.OutCubic }
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 8
                                spacing: 8

                                // Crisp SF-style search magnifier
                                Shape {
                                    Layout.preferredWidth: 13
                                    Layout.preferredHeight: 13
                                    preferredRendererType: Shape.CurveRenderer
                                    antialiasing: true

                                    ShapePath {
                                        fillColor: "transparent"
                                        strokeColor: Qt.rgba(1, 1, 1, 0.48)
                                        strokeWidth: 1.6
                                        PathAngleArc {
                                            centerX: 5.6; centerY: 5.6
                                            radiusX: 4.1; radiusY: 4.1
                                            startAngle: 0; sweepAngle: 360
                                        }
                                    }
                                    ShapePath {
                                        fillColor: "transparent"
                                        strokeColor: Qt.rgba(1, 1, 1, 0.48)
                                        strokeWidth: 1.6
                                        capStyle: ShapePath.RoundCap
                                        startX: 8.8; startY: 8.8
                                        PathLine { x: 11.8; y: 11.8 }
                                    }
                                }

                                Item {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: addSearchInput.text.length === 0
                                        text: "Search language or code (e.g. greek, gr, german, de)..."
                                        color: Qt.rgba(1, 1, 1, 0.38)
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 12
                                        elide: Text.ElideRight
                                        textFormat: Text.PlainText
                                    }

                                    TextInput {
                                        id: addSearchInput
                                        anchors.fill: parent
                                        verticalAlignment: TextInput.AlignVCenter
                                        color: "#FFFFFF"
                                        selectionColor: Theme.accentSurface(Theme.toggleActiveBlue, 0.40)
                                        selectedTextColor: "#FFFFFF"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 12
                                        clip: true
                                        text: page.addSearchQuery
                                        onTextEdited: {
                                            page.addSearchQuery = text;
                                            const matches = page.filteredCatalogLayouts;
                                            if (matches.length > 0) {
                                                let stillVisible = false;
                                                for (let i = 0; i < matches.length; ++i) {
                                                    if (String(matches[i].code) === page.addSelectedLayoutCode) {
                                                        stillVisible = true;
                                                        break;
                                                    }
                                                }
                                                if (!stillVisible) {
                                                    page.addSelectedLayoutCode = String(matches[0].code);
                                                    page.addSelectedVariantCode = "";
                                                }
                                            }
                                        }

                                        Keys.onEscapePressed: event => {
                                            page.closeAddSheet();
                                            event.accepted = true;
                                        }
                                    }
                                }

                                // Clear search pill
                                Rectangle {
                                    visible: page.addSearchQuery.length > 0
                                    Layout.preferredWidth: 18
                                    Layout.preferredHeight: 18
                                    radius: 9
                                    color: clearSearchMouse.containsMouse
                                        ? Qt.rgba(1, 1, 1, 0.22)
                                        : Qt.rgba(1, 1, 1, 0.12)
                                    antialiasing: true

                                    Shape {
                                        anchors.centerIn: parent
                                        width: 8
                                        height: 8
                                        preferredRendererType: Shape.CurveRenderer
                                        antialiasing: true

                                        ShapePath {
                                            fillColor: "transparent"
                                            strokeColor: "#FFFFFF"
                                            strokeWidth: 1.5
                                            capStyle: ShapePath.RoundCap
                                            startX: 1.5; startY: 1.5
                                            PathLine { x: 6.5; y: 6.5 }
                                        }
                                        ShapePath {
                                            fillColor: "transparent"
                                            strokeColor: "#FFFFFF"
                                            strokeWidth: 1.5
                                            capStyle: ShapePath.RoundCap
                                            startX: 6.5; startY: 1.5
                                            PathLine { x: 1.5; y: 6.5 }
                                        }
                                    }

                                    MouseArea {
                                        id: clearSearchMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            page.addSearchQuery = "";
                                            addSearchInput.text = "";
                                            addSearchInput.forceActiveFocus();
                                        }
                                    }
                                }
                            }
                        }

                        // Scrollable catalog list
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 176
                            radius: 8
                            color: Qt.rgba(0, 0, 0, 0.24)
                            border.width: 1
                            border.color: Qt.rgba(1, 1, 1, 0.08)
                            clip: true
                            antialiasing: true

                            Text {
                                anchors.centerIn: parent
                                visible: page.filteredCatalogLayouts.length === 0
                                text: KeyboardLayoutService.loading
                                    ? "Loading system XKB layouts..."
                                    : "No matching keyboard layouts"
                                color: Qt.rgba(1, 1, 1, 0.44)
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                textFormat: Text.PlainText
                            }

                            ListView {
                                id: catalogListView
                                anchors.fill: parent
                                anchors.margins: 4
                                clip: true
                                spacing: 2
                                boundsBehavior: Flickable.StopAtBounds
                                model: page.filteredCatalogLayouts

                                delegate: Rectangle {
                                    id: catRow

                                    required property var modelData
                                    readonly property string itemCode: String(modelData.code || "")
                                    readonly property string itemName: String(modelData.name || itemCode)
                                    readonly property bool isSelected: itemCode === page.addSelectedLayoutCode

                                    width: catalogListView.width
                                    height: 30
                                    radius: 6
                                    color: isSelected
                                        ? Theme.toggleActiveBlue
                                        : (catRowMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.09) : "transparent")
                                    antialiasing: true

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 10
                                        spacing: 8

                                        Text {
                                            Layout.fillWidth: true
                                            text: catRow.itemName
                                            color: catRow.isSelected ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.88)
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 12
                                            font.weight: catRow.isSelected ? Font.DemiBold : Font.Normal
                                            elide: Text.ElideRight
                                            textFormat: Text.PlainText
                                        }

                                        Rectangle {
                                            Layout.preferredWidth: Math.max(30, catCodeTxt.implicitWidth + 10)
                                            Layout.preferredHeight: 19
                                            radius: 5
                                            color: catRow.isSelected
                                                ? Qt.rgba(1, 1, 1, 0.22)
                                                : Qt.rgba(1, 1, 1, 0.08)
                                            antialiasing: true

                                            Text {
                                                id: catCodeTxt
                                                anchors.centerIn: parent
                                                text: catRow.itemCode.toUpperCase()
                                                color: catRow.isSelected ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.68)
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 10
                                                font.weight: Font.DemiBold
                                                font.features: ({ "tnum": 1 })
                                                textFormat: Text.PlainText
                                            }
                                        }
                                    }

                                    MouseArea {
                                        id: catRowMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            page.addSelectedLayoutCode = catRow.itemCode;
                                            page.addSelectedVariantCode = "";
                                        }
                                    }
                                }
                            }
                        }

                        // Variant picker for the selected layout
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 12

                            Text {
                                Layout.fillWidth: true
                                text: "Variant"
                                color: Qt.rgba(1, 1, 1, 0.78)
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                font.weight: Font.Medium
                                textFormat: Text.PlainText
                            }

                            SettingsDropdown {
                                overlayHost: page.overlayHost
                                buttonWidth: 240
                                enabled: page.addSelectedLayoutCode.length > 0
                                currentValue: page.addSelectedVariantCode
                                placeholder: "Default"
                                options: KeyboardLayoutService.variantsForLayout(page.addSelectedLayoutCode)
                                onActivated: val => page.addSelectedVariantCode = val
                            }
                        }

                        // Sheet footer: selected summary + Cancel / Add Layout
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                Layout.fillWidth: true
                                text: page.addSelectedLayoutName.length > 0
                                    ? (page.addSelectedLayoutName + " · " + page.addSelectedVariantLabel)
                                    : "Select a layout above"
                                color: Qt.rgba(1, 1, 1, 0.56)
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                            }

                            SettingsPillButton {
                                label: "Cancel"
                                onTriggered: page.closeAddSheet()
                            }

                            SettingsPillButton {
                                label: "Add Layout"
                                primary: true
                                enabled: page.addSelectedLayoutCode.length > 0 && !KeyboardLayoutService.applying
                                opacity: enabled ? 1.0 : 0.45
                                onTriggered: {
                                    if (KeyboardLayoutService.addLayout(
                                            page.addSelectedLayoutCode,
                                            page.addSelectedVariantCode
                                        )) {
                                        page.closeAddSheet();
                                    }
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    anchors.bottom: parent.bottom
                    height: 1
                    color: Qt.rgba(1, 1, 1, 0.07)
                }
            }
        }

        // Switch Layout Shortcut Row
        SettingsRow {
            title: "Switch Layout Shortcut"
            settingKey: "region-kbd-shortcut"
            subtitle: "XKB key combination to cycle languages"

            SettingsDropdown {
                overlayHost: page.overlayHost
                buttonWidth: 196
                enabled: !KeyboardLayoutService.applying
                currentValue: KeyboardLayoutService.toggleOption
                placeholder: "None (Custom Bind)"
                options: KeyboardLayoutService.toggleDropdownOptions()
                onActivated: val => KeyboardLayoutService.setToggleOption(val)
            }
        }

        // Compact Live Quick-Test Input Field + live active layout pill
        Item {
            property bool isLastInGroup: true

            Layout.fillWidth: true
            Layout.preferredHeight: 54

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 10

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 32
                    radius: 8
                    color: Qt.rgba(0, 0, 0, 0.28)
                    border.width: 1
                    border.color: quickTestInput.activeFocus
                        ? Theme.accentSurface(Theme.toggleActiveBlue, 0.72)
                        : Qt.rgba(1, 1, 1, 0.09)
                    antialiasing: true

                    Behavior on border.color {
                        ColorAnimation { duration: Theme.scaledDuration(130); easing.type: Easing.OutCubic }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 8
                        spacing: 8

                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: quickTestInput.text.length === 0
                                text: "Test typing here..."
                                color: Qt.rgba(1, 1, 1, 0.36)
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                            }

                            TextInput {
                                id: quickTestInput
                                anchors.fill: parent
                                verticalAlignment: TextInput.AlignVCenter
                                color: "#FFFFFF"
                                selectionColor: Theme.accentSurface(Theme.toggleActiveBlue, 0.40)
                                selectedTextColor: "#FFFFFF"
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                clip: true
                            }
                        }

                        // Clear text button when user typed test text
                        Rectangle {
                            visible: quickTestInput.text.length > 0
                            Layout.preferredWidth: 18
                            Layout.preferredHeight: 18
                            radius: 9
                            color: clearTestMouse.containsMouse
                                ? Qt.rgba(1, 1, 1, 0.22)
                                : Qt.rgba(1, 1, 1, 0.12)
                            antialiasing: true

                            Shape {
                                anchors.centerIn: parent
                                width: 8
                                height: 8
                                preferredRendererType: Shape.CurveRenderer
                                antialiasing: true

                                ShapePath {
                                    fillColor: "transparent"
                                    strokeColor: "#FFFFFF"
                                    strokeWidth: 1.5
                                    capStyle: ShapePath.RoundCap
                                    startX: 1.5; startY: 1.5
                                    PathLine { x: 6.5; y: 6.5 }
                                }
                                ShapePath {
                                    fillColor: "transparent"
                                    strokeColor: "#FFFFFF"
                                    strokeWidth: 1.5
                                    capStyle: ShapePath.RoundCap
                                    startX: 6.5; startY: 1.5
                                    PathLine { x: 1.5; y: 6.5 }
                                }
                            }

                            MouseArea {
                                id: clearTestMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: quickTestInput.text = ""
                            }
                        }
                    }
                }

                // Live active layout pill on the right (updates instantly on shortcut switch)
                Rectangle {
                    Layout.preferredWidth: Math.min(180, activeKeymapPillTxt.implicitWidth + 18)
                    Layout.preferredHeight: 26
                    radius: 13
                    color: Theme.accentSurface(Theme.toggleActiveBlue, 0.20)
                    antialiasing: true

                    Text {
                        id: activeKeymapPillTxt
                        anchors.centerIn: parent
                        width: Math.min(implicitWidth, parent.width - 14)
                        horizontalAlignment: Text.AlignHCenter
                        text: KeyboardLayoutService.activeKeymapName.length > 0
                            ? KeyboardLayoutService.activeKeymapName
                            : HyprlandService.activeKeymap
                        color: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }
                }
            }
        }
    }

    // =========================================================================
    // TIME & DATE GROUP
    // =========================================================================
    SettingsGroup {
        title: "Time & Date"
        footerText: "Changes apply immediately to the Dynamic Island Clock and Weather forecast."

        SettingsRow {
            title: "24-Hour Time"
            settingKey: "region-24h"
            subtitle: "Display clock in 24-hour format (e.g. 17:45 instead of 5:45 PM)"

            SettingsToggle {
                checked: SettingsService.use24HourClock
                onToggled: next => SettingsService.setUse24HourClock(next)
            }
        }

        SettingsRow {
            title: "Show Seconds"
            settingKey: "region-seconds"
            subtitle: "Include live seconds in the minimal Dynamic Island clock pill"

            SettingsToggle {
                checked: SettingsService.showClockSeconds
                onToggled: next => SettingsService.setShowClockSeconds(next)
            }
        }

        SettingsRow {
            title: "Date Format"
            settingKey: "region-date-format"
            subtitle: "Short numeric date order"

            SettingsDropdown {
                overlayHost: page.overlayHost
                buttonWidth: 196
                currentValue: SettingsService.dateFormat
                options: [
                    { value: "dmy", label: "DD/MM/YYYY" },
                    { value: "mdy", label: "MM/DD/YYYY" },
                    { value: "iso", label: "YYYY-MM-DD (ISO)" }
                ]
                onActivated: val => SettingsService.setDateFormat(val)
            }
        }

        SettingsRow {
            title: "Timezone"
            settingKey: "region-timezone"
            subtitle: SettingsService.timezone.length > 0 ? SettingsService.timezone : "Detecting timezone..."

            Rectangle {
                implicitWidth: ntpBadgeTxt.implicitWidth + 16
                implicitHeight: 22
                radius: 11
                color: SettingsService.ntpSynchronized
                    ? Theme.accentSurface(Theme.positive, 0.18)
                    : Qt.rgba(1, 1, 1, 0.08)
                antialiasing: true

                Text {
                    id: ntpBadgeTxt
                    anchors.centerIn: parent
                    text: SettingsService.ntpSynchronized ? "NTP Synced" : "Local Clock"
                    color: SettingsService.ntpSynchronized ? Theme.positive : Qt.rgba(1, 1, 1, 0.62)
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.weight: Font.DemiBold
                    textFormat: Text.PlainText
                }
            }
        }
    }

    // =========================================================================
    // MEASUREMENT UNITS GROUP
    // =========================================================================
    SettingsGroup {
        title: "Measurement Units"

        SettingsRow {
            title: "Unit System"
            settingKey: "region-unit-system"
            subtitle: "Switches default temperature and wind speed presets together"

            SettingsSegmentedControl {
                options: [
                    { value: "metric", label: "Metric" },
                    { value: "imperial", label: "Imperial" }
                ]
                currentValue: SettingsService.unitSystem
                segmentMinWidth: 82
                onSelected: val => SettingsService.setUnitSystem(val)
            }
        }

        SettingsRow {
            title: "Temperature"
            settingKey: "region-temp-unit"
            subtitle: "Used by Weather island and system forecasts"

            SettingsSegmentedControl {
                options: [
                    { value: "C", label: "°C" },
                    { value: "F", label: "°F" }
                ]
                currentValue: SettingsService.tempUnit
                segmentMinWidth: 64
                onSelected: val => SettingsService.setTempUnit(val)
            }
        }

        SettingsRow {
            title: "Wind Speed"
            settingKey: "region-wind-unit"
            subtitle: "Override wind speed unit independently"

            SettingsSegmentedControl {
                options: [
                    { value: "km/h", label: "km/h" },
                    { value: "m/s", label: "m/s" },
                    { value: "mph", label: "mph" }
                ]
                currentValue: SettingsService.windUnit
                segmentMinWidth: 56
                onSelected: val => SettingsService.setWindUnit(val)
            }
        }
    }
}
