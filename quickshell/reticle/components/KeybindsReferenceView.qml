import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import "../core"
import "../services"

// Reusable interactive Keybinds Reference view shared by Reticle Settings & Reticle Shell Center.
// Strictly follows Apple HIG: frosted search pill, pill filters, crisp macOS keycap badges,
// grouped translucent containers with whisper-thin hairlines, zero nested card stacks.
ColumnLayout {
    id: root

    property string searchQuery: ""
    property string selectedCategory: "all"
    property bool showOpenConfigButton: true
    property string highlightedKey: ""

    readonly property var filteredEntries: {
        const q = searchQuery.trim().toLowerCase();
        const cat = selectedCategory;
        const src = KeybindsData.entries || [];
        const tokens = q.length > 0 ? q.split(/\s+/).filter(t => t.length > 0) : [];
        const out = [];

        for (let i = 0; i < src.length; ++i) {
            const entry = src[i];
            if (!entry) {
                continue;
            }
            if (cat !== "all" && entry.category !== cat) {
                continue;
            }
            if (tokens.length > 0) {
                let comboText = "";
                const combos = entry.combos || [];
                for (let c = 0; c < combos.length; ++c) {
                    comboText += " " + combos[c].join(" ");
                }
                const hay = (
                    String(entry.title || "") + " " +
                    String(entry.description || "") + " " +
                    String(entry.keywords || "") + " " +
                    String(entry.category || "") + " " +
                    comboText
                ).toLowerCase();

                let allHit = true;
                for (let t = 0; t < tokens.length; ++t) {
                    if (hay.indexOf(tokens[t]) === -1) {
                        allHit = false;
                        break;
                    }
                }
                if (!allHit) {
                    continue;
                }
            }
            out.push(entry);
        }
        return out;
    }

    // Group filtered entries cleanly by category order
    readonly property var groupedSections: {
        const cats = KeybindsData.categories || [];
        const items = filteredEntries || [];
        const buckets = ({});
        for (let i = 0; i < items.length; ++i) {
            const e = items[i];
            if (!buckets[e.category]) {
                buckets[e.category] = [];
            }
            buckets[e.category].push(e);
        }
        const sections = [];
        for (let c = 0; c < cats.length; ++c) {
            const cid = cats[c].id;
            if (cid === "all") {
                continue;
            }
            if (buckets[cid] && buckets[cid].length > 0) {
                sections.push({
                    id: cid,
                    label: cats[c].label,
                    items: buckets[cid]
                });
            }
        }
        return sections;
    }

    function formatKeycap(raw) {
        const s = String(raw || "");
        if (s === "Super") return "⌘ Super";
        if (s === "Super (Tap)") return "⌘ Super";
        return s;
    }

    function isModifierKey(raw) {
        const s = String(raw || "");
        return s === "Super" || s === "Super (Tap)" || s === "Ctrl" || s === "Alt" || s === "Shift";
    }

    Layout.fillWidth: true
    spacing: 14

    // =========================================================================
    // 1. SEARCH BAR + OPEN CONFIG ACTION
    // =========================================================================
    RowLayout {
        Layout.fillWidth: true
        spacing: 10

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 36
            radius: 10
            color: kbSearchInput.activeFocus
                ? Qt.rgba(1, 1, 1, 0.11)
                : (kbSearchHover.containsMouse ? Qt.rgba(1, 1, 1, 0.085) : Qt.rgba(1, 1, 1, 0.065))
            border.width: 1
            border.color: kbSearchInput.activeFocus
                ? Theme.accentSurface(Theme.toggleActiveBlue, 0.72)
                : Qt.rgba(1, 1, 1, 0.09)
            antialiasing: true

            Behavior on color { ColorAnimation { duration: 130; easing.type: Easing.OutCubic } }
            Behavior on border.color { ColorAnimation { duration: 130; easing.type: Easing.OutCubic } }

            MouseArea {
                id: kbSearchHover
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.IBeamCursor
                onClicked: kbSearchInput.forceActiveFocus()
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 11
                anchors.rightMargin: 10
                spacing: 8

                Shape {
                    Layout.preferredWidth: 14
                    Layout.preferredHeight: 14
                    preferredRendererType: Shape.CurveRenderer
                    antialiasing: true

                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: kbSearchInput.activeFocus ? Theme.toggleActiveBlue : Qt.rgba(1, 1, 1, 0.50)
                        strokeWidth: 1.7
                        PathAngleArc {
                            centerX: 5.8; centerY: 5.8
                            radiusX: 4.4; radiusY: 4.4
                            startAngle: 0; sweepAngle: 360
                        }
                    }
                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: kbSearchInput.activeFocus ? Theme.toggleActiveBlue : Qt.rgba(1, 1, 1, 0.50)
                        strokeWidth: 1.8
                        capStyle: ShapePath.RoundCap
                        startX: 9.2; startY: 9.2
                        PathLine { x: 12.6; y: 12.6 }
                    }
                }

                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: kbSearchInput.text.length === 0
                        text: "Filter keybinds (e.g. PiP, split, emoji, workspace, Super)..."
                        color: Qt.rgba(1, 1, 1, 0.42)
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        elide: Text.ElideRight
                        width: parent.width
                        textFormat: Text.PlainText
                    }

                    TextInput {
                        id: kbSearchInput
                        anchors.fill: parent
                        verticalAlignment: TextInput.AlignVCenter
                        color: "#FFFFFF"
                        selectionColor: Theme.accentSurface(Theme.toggleActiveBlue, 0.42)
                        selectedTextColor: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        clip: true

                        onTextChanged: root.searchQuery = text

                        Keys.onEscapePressed: event => {
                            if (text.length > 0) {
                                text = "";
                                event.accepted = true;
                            }
                        }
                    }
                }

                Text {
                    text: root.filteredEntries.length + " binds"
                    color: Qt.rgba(1, 1, 1, 0.42)
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.features: ({ "tnum": 1 })
                    textFormat: Text.PlainText
                }

                Rectangle {
                    visible: kbSearchInput.text.length > 0
                    Layout.preferredWidth: 18
                    Layout.preferredHeight: 18
                    radius: 9
                    color: kbClearArea.containsMouse ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(1, 1, 1, 0.12)
                    antialiasing: true

                    Text {
                        anchors.centerIn: parent
                        text: "×"
                        color: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.weight: Font.Bold
                        textFormat: Text.PlainText
                    }

                    MouseArea {
                        id: kbClearArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: kbSearchInput.text = ""
                    }
                }
            }
        }

        // Open managed Hyprland keybinds config button
        Rectangle {
            visible: root.showOpenConfigButton
            Layout.preferredWidth: openCfgRow.implicitWidth + 22
            Layout.preferredHeight: 36
            radius: 10
            color: openCfgArea.pressed
                ? Qt.rgba(1, 1, 1, 0.18)
                : (openCfgArea.containsMouse ? Qt.rgba(1, 1, 1, 0.13) : Qt.rgba(1, 1, 1, 0.08))
            scale: openCfgArea.pressed ? 0.96 : 1.0
            antialiasing: true

            Behavior on color { ColorAnimation { duration: 130; easing.type: Easing.OutCubic } }
            Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }

            Row {
                id: openCfgRow
                anchors.centerIn: parent
                spacing: 6

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Open Config"
                    color: "#FFFFFF"
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    textFormat: Text.PlainText
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "↗"
                    color: Qt.rgba(1, 1, 1, 0.65)
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    textFormat: Text.PlainText
                }
            }

            MouseArea {
                id: openCfgArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: KeybindsData.openConfigFile()
            }
        }
    }

    // =========================================================================
    // 2. CATEGORY FILTER PILLS
    // =========================================================================
    Flow {
        Layout.fillWidth: true
        spacing: 6

        Repeater {
            model: KeybindsData.categories

            delegate: Rectangle {
                id: filterPill
                required property var modelData
                readonly property bool isActive: root.selectedCategory === modelData.id

                width: pillLbl.implicitWidth + 22
                height: 28
                radius: 14
                color: isActive
                    ? Theme.toggleActiveBlue
                    : (filterArea.containsMouse ? Qt.rgba(1, 1, 1, 0.13) : Qt.rgba(1, 1, 1, 0.07))
                scale: filterArea.pressed ? 0.95 : 1.0
                antialiasing: true

                Behavior on color { ColorAnimation { duration: 130; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }

                Text {
                    id: pillLbl
                    anchors.centerIn: parent
                    text: filterPill.modelData.label
                    color: filterPill.isActive ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.76)
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.weight: filterPill.isActive ? Font.DemiBold : Font.Medium
                    textFormat: Text.PlainText
                }

                MouseArea {
                    id: filterArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.selectedCategory = filterPill.modelData.id
                }
            }
        }
    }

    // =========================================================================
    // 3. GROUPED KEYBINDS LIST (ONE FROSTED CONTAINER PER SECTION)
    // =========================================================================
    Repeater {
        model: root.groupedSections

        delegate: ColumnLayout {
            id: sectionBlock
            required property var modelData

            Layout.fillWidth: true
            spacing: 7

            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 4
                Layout.rightMargin: 4
                spacing: 8

                Text {
                    text: sectionBlock.modelData.label
                    color: Qt.rgba(1, 1, 1, 0.62)
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    textFormat: Text.PlainText
                }

                Item { Layout.fillWidth: true }

                Text {
                    text: sectionBlock.modelData.items.length
                    color: Qt.rgba(1, 1, 1, 0.36)
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    font.features: ({ "tnum": 1 })
                    textFormat: Text.PlainText
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: sectionCol.implicitHeight
                radius: 13
                color: Qt.rgba(1, 1, 1, 0.05)
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.08)
                clip: true
                antialiasing: true

                ColumnLayout {
                    id: sectionCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    spacing: 0

                    Repeater {
                        model: sectionBlock.modelData.items

                        delegate: Rectangle {
                            id: bindRow
                            required property var modelData
                            required property int index

                            readonly property bool isHighlighted: root.highlightedKey.length > 0
                                && root.highlightedKey === modelData.id

                            Layout.fillWidth: true
                            Layout.preferredHeight: Math.max(54, rowContent.implicitHeight + 20)
                            color: isHighlighted
                                ? Theme.accentSurface(Theme.toggleActiveBlue, 0.18)
                                : (rowHover.containsMouse ? Qt.rgba(1, 1, 1, 0.035) : "transparent")

                            Behavior on color { ColorAnimation { duration: 140; easing.type: Easing.OutCubic } }

                            MouseArea {
                                id: rowHover
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.NoButton
                            }

                            // Whisper-thin top hairline between sibling rows
                            Rectangle {
                                visible: bindRow.index > 0
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.leftMargin: 14
                                anchors.rightMargin: 14
                                height: 1
                                color: Qt.rgba(1, 1, 1, 0.065)
                            }

                            RowLayout {
                                id: rowContent
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.leftMargin: 14
                                anchors.rightMargin: 14
                                spacing: 14

                                // Left: Action title + plain-English explanation
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Layout.alignment: Qt.AlignVCenter
                                    spacing: 2

                                    Text {
                                        Layout.fillWidth: true
                                        text: bindRow.modelData.title
                                        color: "#FFFFFF"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 13
                                        font.weight: Font.DemiBold
                                        elide: Text.ElideRight
                                        textFormat: Text.PlainText
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: bindRow.modelData.description
                                        color: Qt.rgba(1, 1, 1, 0.54)
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                        lineHeight: 1.3
                                        wrapMode: Text.WordWrap
                                        textFormat: Text.PlainText
                                    }
                                }

                                // Right: Crisp macOS-style dark keycap badges (stacked cleanly for multi-combo binds)
                                Column {
                                    Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                                    spacing: 5

                                    Repeater {
                                        model: bindRow.modelData.combos || []

                                        delegate: Row {
                                            id: comboLine
                                            required property var modelData
                                            anchors.right: parent ? parent.right : undefined
                                            spacing: 4

                                            Repeater {
                                                model: comboLine.modelData

                                                delegate: Row {
                                                    id: capUnit
                                                    required property string modelData
                                                    required property int index
                                                    spacing: 4

                                                    Text {
                                                        visible: capUnit.index > 0
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        text: "+"
                                                        color: Qt.rgba(1, 1, 1, 0.34)
                                                        font.family: Theme.fontFamily
                                                        font.pixelSize: 10
                                                        font.weight: Font.Medium
                                                        textFormat: Text.PlainText
                                                    }

                                                    Rectangle {
                                                        width: Math.max(24, capText.implicitWidth + 14)
                                                        height: 24
                                                        radius: 6
                                                        color: root.isModifierKey(capUnit.modelData)
                                                            ? Qt.rgba(1, 1, 1, 0.13)
                                                            : Qt.rgba(1, 1, 1, 0.085)
                                                        border.width: 1
                                                        border.color: root.isModifierKey(capUnit.modelData)
                                                            ? Qt.rgba(1, 1, 1, 0.18)
                                                            : Qt.rgba(1, 1, 1, 0.12)
                                                        antialiasing: true

                                                        // Subtle bottom keycap depth lip
                                                        Rectangle {
                                                            anchors.left: parent.left
                                                            anchors.right: parent.right
                                                            anchors.bottom: parent.bottom
                                                            anchors.leftMargin: 1
                                                            anchors.rightMargin: 1
                                                            height: 2
                                                            radius: 1
                                                            color: Qt.rgba(0, 0, 0, 0.35)
                                                        }

                                                        Text {
                                                            id: capText
                                                            anchors.centerIn: parent
                                                            anchors.verticalCenterOffset: -0.5
                                                            text: root.formatKeycap(capUnit.modelData)
                                                            color: root.isModifierKey(capUnit.modelData)
                                                                ? "#FFFFFF"
                                                                : "#F5F5F7"
                                                            font.family: Theme.fontFamily
                                                            font.pixelSize: 11
                                                            font.weight: Font.DemiBold
                                                            textFormat: Text.PlainText
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // Empty search fallback
    Rectangle {
        visible: root.filteredEntries.length === 0
        Layout.fillWidth: true
        Layout.preferredHeight: 84
        radius: 13
        color: Qt.rgba(1, 1, 1, 0.04)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.07)
        antialiasing: true

        Text {
            anchors.centerIn: parent
            text: "No shortcuts matching \"" + root.searchQuery.trim() + "\""
            color: Qt.rgba(1, 1, 1, 0.48)
            font.family: Theme.fontFamily
            font.pixelSize: 12
            textFormat: Text.PlainText
        }
    }
}
