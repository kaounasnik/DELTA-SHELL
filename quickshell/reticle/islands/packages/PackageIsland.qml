import QtQuick
import QtQuick.Layouts
import "../../core"
import "../../components"
import "../../services"

Item {
    id: pkgIsland

    // Standard Reticle Island Contract (3-stage: minimal, extended, expanded)
    property string stage: "minimal"
    property bool detached: false
    property var windowRef: null

    readonly property color accent: Theme.packagePurple
    readonly property color accentLight: "#D69EFE"
    readonly property color minimalFillTop: "#C77DFF"
    readonly property color minimalFillBottom: "#BF5AF2"
    readonly property color dynamicAccent: accent

    readonly property var activePkg: PackageService.selectedPackage
    readonly property bool hasPackages: PackageService.count > 0
    readonly property int activeStep: activePkg ? activePkg.step : 0
    readonly property bool isRefreshingActive: activePkg !== null && PackageService.refreshingPackageId === activePkg.id
    readonly property bool hasToast: PackageService.toastMessage.length > 0

    readonly property bool anyInputFocused: stage === "expanded"
        && (nameInput.activeFocus || trackingInput.activeFocus || urlInput.activeFocus)

    // Explicit deterministic dimensions per stage for IslandHost & DetachedHost
    implicitWidth: {
        if (stage === "expanded") return 380;
        if (stage === "extended") return 336;
        return Theme.islandMinimalSize;
    }

    implicitHeight: {
        if (stage === "expanded") return 334;
        if (stage === "extended") return 122;
        return Theme.islandMinimalSize;
    }

    // Wayland LayerShell keyboard focus lifecycle (never block typing!)
    onAnyInputFocusedChanged: {
        if (detached) {
            return;
        }
        if (anyInputFocused) {
            ShellState.islandNeedsKeyboard = true;
        } else {
            Qt.callLater(() => {
                if (!pkgIsland.detached && !pkgIsland.anyInputFocused) {
                    ShellState.islandNeedsKeyboard = false;
                }
            });
        }
    }

    onStageChanged: {
        if (stage !== "expanded") {
            blurAllInputs();
            if (!detached) {
                ShellState.islandNeedsKeyboard = false;
            }
        }
    }

    Component.onDestruction: {
        if (!detached) {
            ShellState.islandNeedsKeyboard = false;
        }
    }

    function focusInputField(field) {
        if (!field || stage !== "expanded") {
            return;
        }
        if (!detached) {
            ShellState.islandNeedsKeyboard = true;
        }
        field.forceActiveFocus();
        Qt.callLater(() => {
            if (pkgIsland.stage === "expanded") {
                field.forceActiveFocus();
            }
        });
    }

    function blurAllInputs() {
        nameInput.focus = false;
        trackingInput.focus = false;
        urlInput.focus = false;
    }

    function submitForm() {
        const num = trackingInput.text.trim();
        if (num.length === 0) {
            focusInputField(trackingInput);
            return;
        }
        PackageService.addPackage(nameInput.text.trim(), num, urlInput.text.trim());
        nameInput.text = "";
        trackingInput.text = "";
        urlInput.text = "";
        blurAllInputs();
        if (!detached) {
            ShellState.islandNeedsKeyboard = false;
        }
    }

    function subtitleFor(pkg) {
        if (!pkg) {
            return "";
        }
        if (pkgIsland.hasToast) {
            return PackageService.toastMessage;
        }
        if (pkg.statusDetail && pkg.statusDetail.length > 0) {
            return pkg.statusDetail;
        }
        return pkg.trackingNumber || "";
    }

    // =========================================================================
    // STAGE 1: MINIMAL (32x32 — Radiant Light Purple Circle + White 3D Parcel)
    // =========================================================================
    Item {
        id: minimalView
        visible: pkgIsland.stage === "minimal"
        anchors.centerIn: parent
        width: Theme.islandMinimalSize
        height: Theme.islandMinimalSize

        Rectangle {
            anchors.fill: parent
            radius: width / 2
            antialiasing: true
            gradient: Gradient {
                GradientStop { position: 0.0; color: pkgIsland.minimalFillTop }
                GradientStop { position: 1.0; color: pkgIsland.minimalFillBottom }
            }

            PackageBoxIcon {
                anchors.centerIn: parent
                iconSize: 18
                iconColor: "#FFFFFF"
            }
        }
    }

    // =========================================================================
    // STAGE 2: EXTENDED (Hover — 336x122, Header + 3-Step Roadmap + Subtitle)
    // =========================================================================
    Item {
        id: extendedView
        visible: pkgIsland.stage === "extended"
        anchors.fill: parent

        // Populated state: 3-checkpoint horizontal roadmap
        ColumnLayout {
            visible: pkgIsland.hasPackages
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            anchors.topMargin: 10
            anchors.bottomMargin: 10
            spacing: 8

            // Top header: Package label + switcher (< 1/3 >) + Open Link pill
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    Layout.fillWidth: true
                    text: PackageService.displayNameFor(pkgIsland.activePkg)
                    color: "#F5F5F7"
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }

                // Multi-package switcher (< 1/3 >)
                RowLayout {
                    visible: PackageService.count > 1
                    spacing: 2

                    Rectangle {
                        Layout.preferredWidth: 18
                        Layout.preferredHeight: 18
                        radius: 9
                        color: prevArea.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : "transparent"

                        IconGlyph {
                            anchors.centerIn: parent
                            glyph: "\uf053"
                            color: prevArea.containsMouse ? "#FFFFFF" : "#8E8E93"
                            size: 8
                        }

                        MouseArea {
                            id: prevArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: PackageService.selectPrev()
                        }
                    }

                    Text {
                        text: (PackageService.selectedIndex + 1) + "/" + PackageService.count
                        color: "#8E8E93"
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.weight: Font.Medium
                        font.features: ({ "tnum": 1 })
                        textFormat: Text.PlainText
                    }

                    Rectangle {
                        Layout.preferredWidth: 18
                        Layout.preferredHeight: 18
                        radius: 9
                        color: nextArea.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : "transparent"

                        IconGlyph {
                            anchors.centerIn: parent
                            glyph: "\uf054"
                            color: nextArea.containsMouse ? "#FFFFFF" : "#8E8E93"
                            size: 8
                        }

                        MouseArea {
                            id: nextArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: PackageService.selectNext()
                        }
                    }
                }

                // Compact "Open Link" pill button (copies tracking # + opens URL)
                Rectangle {
                    Layout.preferredWidth: openPillLabel.implicitWidth + 16
                    Layout.preferredHeight: 22
                    radius: 11
                    color: {
                        if (pkgIsland.hasToast) return Theme.accentSurface(pkgIsland.accent, 0.34);
                        if (openExtArea.pressed) return Qt.darker(pkgIsland.accent, 1.08);
                        return openExtArea.containsMouse ? pkgIsland.accent : Qt.rgba(1, 1, 1, 0.10);
                    }
                    scale: openExtArea.pressed ? 0.94 : 1.0
                    antialiasing: true

                    Behavior on color {
                        ColorAnimation { duration: Theme.scaledDuration(140); easing.type: Easing.OutCubic }
                    }
                    Behavior on scale {
                        NumberAnimation { duration: Theme.scaledDuration(90); easing.type: Easing.OutCubic }
                    }

                    Text {
                        id: openPillLabel
                        anchors.centerIn: parent
                        text: pkgIsland.hasToast ? "Copied" : "Open Link"
                        color: (openExtArea.containsMouse || pkgIsland.hasToast) ? "#FFFFFF" : "#F5F5F7"
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.weight: Font.Medium
                        textFormat: Text.PlainText
                    }

                    MouseArea {
                        id: openExtArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: PackageService.openTrackingLink(pkgIsland.activePkg)
                    }
                }
            }

            // 3-Checkpoint Horizontal Roadmap Line
            RoadmapTrack {
                Layout.fillWidth: true
                Layout.preferredHeight: 46
                currentStep: pkgIsland.activeStep
                interactive: false
                accentColor: pkgIsland.accent
                accentLightColor: pkgIsland.accentLight
            }

            // Quiet 1-line status subtitle underneath
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Text {
                    Layout.fillWidth: true
                    text: pkgIsland.subtitleFor(pkgIsland.activePkg)
                    color: pkgIsland.hasToast ? pkgIsland.accentLight : "#8E8E93"
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.weight: pkgIsland.hasToast ? Font.Medium : Font.Normal
                    font.features: ({ "tnum": 1 })
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }

                Text {
                    visible: pkgIsland.activePkg !== null && !pkgIsland.hasToast
                    text: pkgIsland.activePkg ? pkgIsland.activePkg.trackingNumber : ""
                    color: Qt.rgba(1, 1, 1, 0.36)
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.features: ({ "tnum": 1 })
                    elide: Text.ElideMiddle
                    Layout.maximumWidth: 112
                    textFormat: Text.PlainText
                }
            }
        }

        // Empty state: calm prompt to click & add
        RowLayout {
            visible: !pkgIsland.hasPackages
            anchors.centerIn: parent
            spacing: 12

            Rectangle {
                Layout.preferredWidth: 40
                Layout.preferredHeight: 40
                radius: 20
                color: Theme.accentSurface(pkgIsland.accent, 0.22)
                antialiasing: true

                PackageBoxIcon {
                    anchors.centerIn: parent
                    iconSize: 20
                    iconColor: pkgIsland.accentLight
                }
            }

            ColumnLayout {
                spacing: 2

                Text {
                    text: "No Packages Tracked"
                    color: "#F5F5F7"
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    textFormat: Text.PlainText
                }

                Text {
                    text: "Click to Add"
                    color: "#8E8E93"
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    textFormat: Text.PlainText
                }
            }
        }
    }

    // =========================================================================
    // STAGE 3: EXPANDED / DETACHED (380x334 — Package Manager & Add Form)
    // =========================================================================
    ColumnLayout {
        id: expandedView
        visible: pkgIsland.stage === "expanded"
        anchors.fill: parent
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        anchors.topMargin: 6
        anchors.bottomMargin: 10
        spacing: 8

        // 1. Saved Packages Horizontal Strip
        Item {
            visible: pkgIsland.hasPackages
            Layout.fillWidth: true
            Layout.preferredHeight: 28

            ListView {
                id: pkgStrip
                anchors.fill: parent
                orientation: ListView.Horizontal
                spacing: 6
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: PackageService.packages

                delegate: Rectangle {
                    required property var modelData
                    readonly property bool selected: pkgIsland.activePkg !== null && pkgIsland.activePkg.id === modelData.id

                    height: 28
                    width: Math.min(168, pillContent.implicitWidth + 16)
                    radius: 14
                    color: selected
                        ? pkgIsland.accent
                        : (pillArea.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.08))
                    antialiasing: true

                    Behavior on color {
                        ColorAnimation { duration: Theme.scaledDuration(140); easing.type: Easing.OutCubic }
                    }

                    MouseArea {
                        id: pillArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: PackageService.selectPackage(modelData.id)
                    }

                    RowLayout {
                        id: pillContent
                        anchors.centerIn: parent
                        width: Math.min(implicitWidth, parent.width - 14)
                        spacing: 5

                        Text {
                            Layout.fillWidth: true
                            text: PackageService.displayNameFor(modelData)
                            color: selected ? "#FFFFFF" : "#D1D1D6"
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            font.weight: selected ? Font.DemiBold : Font.Medium
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                        }

                        Text {
                            text: modelData.step + "/3"
                            color: selected ? Qt.rgba(1, 1, 1, 0.85) : "#8E8E93"
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.weight: Font.Medium
                            font.features: ({ "tnum": 1 })
                            textFormat: Text.PlainText
                        }
                    }
                }
            }
        }

        // 2. Active Package Interactive Roadmap & Quick Actions (Open Link / Refresh / Delete)
        ColumnLayout {
            visible: pkgIsland.hasPackages
            Layout.fillWidth: true
            spacing: 6

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        Layout.fillWidth: true
                        text: PackageService.displayNameFor(pkgIsland.activePkg)
                        color: "#F5F5F7"
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }

                    Text {
                        Layout.fillWidth: true
                        text: pkgIsland.hasToast
                            ? PackageService.toastMessage
                            : (pkgIsland.activePkg
                                ? (pkgIsland.activePkg.trackingNumber
                                    + (pkgIsland.activePkg.statusDetail ? (" · " + pkgIsland.activePkg.statusDetail) : ""))
                                : "")
                        color: pkgIsland.hasToast ? pkgIsland.accentLight : "#8E8E93"
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.features: ({ "tnum": 1 })
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }
                }

                // Open Link (copies tracking # + opens URL)
                Rectangle {
                    Layout.preferredWidth: openExpText.implicitWidth + 14
                    Layout.preferredHeight: 24
                    radius: 12
                    color: openExpArea.pressed
                        ? Qt.darker(pkgIsland.accent, 1.08)
                        : (openExpArea.containsMouse ? pkgIsland.accent : Qt.rgba(1, 1, 1, 0.10))
                    scale: openExpArea.pressed ? 0.94 : 1.0
                    antialiasing: true

                    Behavior on color {
                        ColorAnimation { duration: Theme.scaledDuration(140); easing.type: Easing.OutCubic }
                    }

                    Text {
                        id: openExpText
                        anchors.centerIn: parent
                        text: pkgIsland.hasToast ? "Copied" : "Open Link"
                        color: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.weight: Font.Medium
                        textFormat: Text.PlainText
                    }

                    MouseArea {
                        id: openExpArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: PackageService.openTrackingLink(pkgIsland.activePkg)
                    }
                }

                // Refresh status
                Rectangle {
                    Layout.preferredWidth: 24
                    Layout.preferredHeight: 24
                    radius: 12
                    color: refreshPkgArea.containsMouse ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.10)
                    scale: refreshPkgArea.pressed ? 0.94 : 1.0
                    antialiasing: true

                    IconGlyph {
                        anchors.centerIn: parent
                        glyph: "\uf021"
                        color: pkgIsland.isRefreshingActive ? pkgIsland.accentLight : "#F5F5F7"
                        size: 10

                        RotationAnimator on rotation {
                            running: pkgIsland.isRefreshingActive && pkgIsland.stage === "expanded"
                            from: 0
                            to: 360
                            duration: 950
                            loops: Animation.Infinite
                        }
                    }

                    MouseArea {
                        id: refreshPkgArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (pkgIsland.activePkg) {
                                PackageService.refreshPackage(pkgIsland.activePkg.id, true);
                            }
                        }
                    }
                }

                // Delete package (×)
                Rectangle {
                    Layout.preferredWidth: 24
                    Layout.preferredHeight: 24
                    radius: 12
                    color: delPkgArea.containsMouse
                        ? Theme.accentSurface(Theme.critical, 0.28)
                        : Qt.rgba(1, 1, 1, 0.10)
                    scale: delPkgArea.pressed ? 0.94 : 1.0
                    antialiasing: true

                    IconGlyph {
                        anchors.centerIn: parent
                        glyph: "\uf00d"
                        color: delPkgArea.containsMouse ? Theme.critical : "#8E8E93"
                        size: 10
                    }

                    MouseArea {
                        id: delPkgArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (pkgIsland.activePkg) {
                                PackageService.removePackage(pkgIsland.activePkg.id);
                            }
                        }
                    }
                }
            }

            // Interactive 3-step roadmap: click any checkpoint to manually override step
            RoadmapTrack {
                Layout.fillWidth: true
                Layout.preferredHeight: 46
                currentStep: pkgIsland.activeStep
                interactive: true
                accentColor: pkgIsland.accent
                accentLightColor: pkgIsland.accentLight
                onStepClicked: stepNum => {
                    if (pkgIsland.activePkg) {
                        PackageService.setManualStep(pkgIsland.activePkg.id, stepNum);
                    }
                }
            }
        }

        // Empty header when no packages saved yet
        RowLayout {
            visible: !pkgIsland.hasPackages
            Layout.fillWidth: true
            Layout.preferredHeight: 44
            spacing: 10

            Rectangle {
                Layout.preferredWidth: 34
                Layout.preferredHeight: 34
                radius: 17
                color: Theme.accentSurface(pkgIsland.accent, 0.22)
                antialiasing: true

                PackageBoxIcon {
                    anchors.centerIn: parent
                    iconSize: 17
                    iconColor: pkgIsland.accentLight
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                Text {
                    text: "Track a Package"
                    color: "#F5F5F7"
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    textFormat: Text.PlainText
                }

                Text {
                    text: "Save a tracking number and carrier link below."
                    color: "#8E8E93"
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }
            }
        }

        // Whisper-thin hairline divider above Add Form (zero nested cards)
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Qt.rgba(1, 1, 1, 0.08)
        }

        // 3. Add Package Form (clean dark frosted inputs + prominent light purple Save pill)
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 7

            // Row 1: Package Name (optional)
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 30
                radius: 10
                color: Qt.rgba(1, 1, 1, 0.06)
                border.width: nameInput.activeFocus ? 1 : 0
                border.color: pkgIsland.accent
                antialiasing: true

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.IBeamCursor
                    onPressed: mouse => {
                        pkgIsland.focusInputField(nameInput);
                        mouse.accepted = false;
                    }
                }

                Text {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    visible: nameInput.text.length === 0
                    text: "Package name (optional, e.g. Order #1)"
                    color: Qt.rgba(1, 1, 1, 0.36)
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }

                TextInput {
                    id: nameInput
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    verticalAlignment: TextInput.AlignVCenter
                    color: "#F5F5F7"
                    selectionColor: Theme.accentSurface(pkgIsland.accent, 0.42)
                    selectedTextColor: "#FFFFFF"
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    clip: true
                    selectByMouse: true

                    Keys.onTabPressed: event => {
                        pkgIsland.focusInputField(trackingInput);
                        event.accepted = true;
                    }
                    Keys.onReturnPressed: event => {
                        pkgIsland.focusInputField(trackingInput);
                        event.accepted = true;
                    }
                    Keys.onEscapePressed: event => {
                        pkgIsland.blurAllInputs();
                        event.accepted = true;
                    }
                }
            }

            // Row 2: Tracking Number (required, tabular font)
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 30
                radius: 10
                color: Qt.rgba(1, 1, 1, 0.06)
                border.width: trackingInput.activeFocus ? 1 : 0
                border.color: pkgIsland.accent
                antialiasing: true

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.IBeamCursor
                    onPressed: mouse => {
                        pkgIsland.focusInputField(trackingInput);
                        mouse.accepted = false;
                    }
                }

                Text {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    visible: trackingInput.text.length === 0
                    text: "Tracking number"
                    color: Qt.rgba(1, 1, 1, 0.36)
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }

                TextInput {
                    id: trackingInput
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    verticalAlignment: TextInput.AlignVCenter
                    color: "#F5F5F7"
                    selectionColor: Theme.accentSurface(pkgIsland.accent, 0.42)
                    selectedTextColor: "#FFFFFF"
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.features: ({ "tnum": 1 })
                    clip: true
                    selectByMouse: true

                    Keys.onTabPressed: event => {
                        pkgIsland.focusInputField(urlInput);
                        event.accepted = true;
                    }
                    Keys.onReturnPressed: event => {
                        pkgIsland.focusInputField(urlInput);
                        event.accepted = true;
                    }
                    Keys.onEscapePressed: event => {
                        pkgIsland.blurAllInputs();
                        event.accepted = true;
                    }
                }
            }

            // Row 3: Tracking Web Link (full Ctrl+V paste supported)
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 30
                radius: 10
                color: Qt.rgba(1, 1, 1, 0.06)
                border.width: urlInput.activeFocus ? 1 : 0
                border.color: pkgIsland.accent
                antialiasing: true

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.IBeamCursor
                    onPressed: mouse => {
                        pkgIsland.focusInputField(urlInput);
                        mouse.accepted = false;
                    }
                }

                Text {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    visible: urlInput.text.length === 0
                    text: "https://www.acscourier.net/el/myacs/anafores-apostolwn/anazitisi-apostolwn/"
                    color: Qt.rgba(1, 1, 1, 0.32)
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }

                TextInput {
                    id: urlInput
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    verticalAlignment: TextInput.AlignVCenter
                    color: "#F5F5F7"
                    selectionColor: Theme.accentSurface(pkgIsland.accent, 0.42)
                    selectedTextColor: "#FFFFFF"
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    clip: true
                    selectByMouse: true

                    Keys.onReturnPressed: event => {
                        pkgIsland.submitForm();
                        event.accepted = true;
                    }
                    Keys.onEnterPressed: event => {
                        pkgIsland.submitForm();
                        event.accepted = true;
                    }
                    Keys.onEscapePressed: event => {
                        pkgIsland.blurAllInputs();
                        event.accepted = true;
                    }
                }
            }

            // Prominent full-width light purple Save pill button
            Rectangle {
                readonly property bool canSave: trackingInput.text.trim().length > 0

                Layout.fillWidth: true
                Layout.topMargin: 2
                Layout.preferredHeight: 32
                radius: 16
                color: {
                    if (!canSave) return Qt.rgba(1, 1, 1, 0.08);
                    if (saveArea.pressed) return Qt.darker(pkgIsland.accent, 1.08);
                    return saveArea.containsMouse ? Qt.lighter(pkgIsland.accent, 1.08) : pkgIsland.accent;
                }
                scale: (canSave && saveArea.pressed) ? 0.97 : 1.0
                antialiasing: true

                Behavior on color {
                    ColorAnimation { duration: Theme.scaledDuration(140); easing.type: Easing.OutCubic }
                }
                Behavior on scale {
                    NumberAnimation { duration: Theme.scaledDuration(90); easing.type: Easing.OutCubic }
                }

                Text {
                    anchors.centerIn: parent
                    text: "Save"
                    color: parent.canSave ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.36)
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    textFormat: Text.PlainText
                }

                MouseArea {
                    id: saveArea
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: parent.canSave
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: pkgIsland.submitForm()
                }
            }
        }

        Item {
            Layout.fillHeight: true
        }
    }

    // =========================================================================
    // REUSABLE 3-CHECKPOINT HORIZONTAL ROADMAP GRAPHIC
    //   1. Left Origin   2. In Country   3. Courier
    // =========================================================================
    component RoadmapTrack: Item {
        id: trackRoot

        property int currentStep: 0 // 0..3
        property bool interactive: false
        property color accentColor: "#BF5AF2"
        property color accentLightColor: "#D69EFE"
        signal stepClicked(int stepNumber)

        readonly property real nodeY: 14
        readonly property real leftX: 34
        readonly property real midX: width * 0.5
        readonly property real rightX: Math.max(leftX + 40, width - 34)

        // Segment 1->2 base dimmed line
        Rectangle {
            x: trackRoot.leftX
            y: trackRoot.nodeY - 1.5
            width: Math.max(0, trackRoot.midX - trackRoot.leftX)
            height: 3
            radius: 1.5
            color: Qt.rgba(1, 1, 1, 0.16)
            antialiasing: true
        }

        // Segment 1->2 lit progress line (filled when step >= 2)
        Rectangle {
            x: trackRoot.leftX
            y: trackRoot.nodeY - 1.5
            width: trackRoot.currentStep >= 2 ? Math.max(0, trackRoot.midX - trackRoot.leftX) : 0
            height: 3
            radius: 1.5
            antialiasing: true
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: trackRoot.accentColor }
                GradientStop { position: 1.0; color: trackRoot.accentLightColor }
            }

            Behavior on width {
                NumberAnimation {
                    duration: Theme.scaledDuration(260)
                    easing.type: Easing.OutExpo
                }
            }
        }

        // Segment 2->3 base dimmed line
        Rectangle {
            x: trackRoot.midX
            y: trackRoot.nodeY - 1.5
            width: Math.max(0, trackRoot.rightX - trackRoot.midX)
            height: 3
            radius: 1.5
            color: Qt.rgba(1, 1, 1, 0.16)
            antialiasing: true
        }

        // Segment 2->3 lit progress line (filled when step >= 3)
        Rectangle {
            x: trackRoot.midX
            y: trackRoot.nodeY - 1.5
            width: trackRoot.currentStep >= 3 ? Math.max(0, trackRoot.rightX - trackRoot.midX) : 0
            height: 3
            radius: 1.5
            antialiasing: true
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: trackRoot.accentColor }
                GradientStop { position: 1.0; color: trackRoot.accentLightColor }
            }

            Behavior on width {
                NumberAnimation {
                    duration: Theme.scaledDuration(260)
                    easing.type: Easing.OutExpo
                }
            }
        }

        // Checkpoint 1: Left Origin
        RoadmapNode {
            centerX: trackRoot.leftX
            centerY: trackRoot.nodeY
            stepIndex: 1
            label: "Left Origin"
            reached: trackRoot.currentStep >= 1
            activeCurrent: trackRoot.currentStep === 1
            interactive: trackRoot.interactive
            accentColor: trackRoot.accentColor
            accentLightColor: trackRoot.accentLightColor
            onTriggered: trackRoot.stepClicked(1)
        }

        // Checkpoint 2: In Country
        RoadmapNode {
            centerX: trackRoot.midX
            centerY: trackRoot.nodeY
            stepIndex: 2
            label: "In Country"
            reached: trackRoot.currentStep >= 2
            activeCurrent: trackRoot.currentStep === 2
            interactive: trackRoot.interactive
            accentColor: trackRoot.accentColor
            accentLightColor: trackRoot.accentLightColor
            onTriggered: trackRoot.stepClicked(2)
        }

        // Checkpoint 3: Courier
        RoadmapNode {
            centerX: trackRoot.rightX
            centerY: trackRoot.nodeY
            stepIndex: 3
            label: "Courier"
            reached: trackRoot.currentStep >= 3
            activeCurrent: trackRoot.currentStep === 3
            interactive: trackRoot.interactive
            accentColor: trackRoot.accentColor
            accentLightColor: trackRoot.accentLightColor
            onTriggered: trackRoot.stepClicked(3)
        }
    }

    component RoadmapNode: Item {
        id: node

        property real centerX: 0
        property real centerY: 14
        property int stepIndex: 1
        property string label: ""
        property bool reached: false
        property bool activeCurrent: false
        property bool interactive: false
        property color accentColor: "#BF5AF2"
        property color accentLightColor: "#D69EFE"
        signal triggered()

        x: Math.round(centerX - width * 0.5)
        y: 0
        width: 78
        height: 46

        // Soft radiant halo on the active current checkpoint
        Rectangle {
            visible: node.activeCurrent
            x: Math.round((parent.width - width) * 0.5)
            y: Math.round(node.centerY - height * 0.5)
            width: 24
            height: 24
            radius: 12
            color: Theme.accentSurface(node.accentLightColor, 0.24)
            antialiasing: true
        }

        // Checkpoint circle
        Rectangle {
            id: nodeCircle
            x: Math.round((parent.width - width) * 0.5)
            y: Math.round(node.centerY - height * 0.5)
            width: 16
            height: 16
            radius: 8
            color: node.reached ? node.accentColor : "#000000"
            border.width: node.reached ? 0 : 1.5
            border.color: nodeArea.containsMouse && node.interactive
                ? node.accentLightColor
                : Qt.rgba(1, 1, 1, 0.28)
            scale: (node.interactive && nodeArea.pressed) ? 0.90 : ((node.interactive && nodeArea.containsMouse) ? 1.08 : 1.0)
            antialiasing: true

            Behavior on color {
                ColorAnimation { duration: Theme.scaledDuration(180); easing.type: Easing.OutCubic }
            }
            Behavior on scale {
                NumberAnimation { duration: Theme.scaledDuration(120); easing.type: Easing.OutCubic }
            }

            // Crisp pure white core dot / check indicator inside reached circles
            IconGlyph {
                visible: node.reached && !node.activeCurrent
                anchors.centerIn: parent
                glyph: "\uf00c"
                color: "#FFFFFF"
                size: 8
            }

            Rectangle {
                visible: node.reached && node.activeCurrent
                anchors.centerIn: parent
                width: 6
                height: 6
                radius: 3
                color: "#FFFFFF"
                antialiasing: true
            }
        }

        // Checkpoint label underneath
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            y: node.centerY + 13
            text: node.label
            color: node.reached
                ? (node.activeCurrent ? "#FFFFFF" : "#D1D1D6")
                : "#8E8E93"
            font.family: Theme.fontFamily
            font.pixelSize: 10
            font.weight: node.activeCurrent ? Font.DemiBold : Font.Medium
            textFormat: Text.PlainText
        }

        MouseArea {
            id: nodeArea
            anchors.fill: parent
            enabled: node.interactive
            hoverEnabled: node.interactive
            cursorShape: node.interactive ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: node.triggered()
        }
    }
}
