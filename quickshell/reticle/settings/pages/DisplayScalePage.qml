import QtQuick
import QtQuick.Layouts
import "../../core"
import "../../components"
import "../../services"
import "../components"

ColumnLayout {
    id: page

    property Item overlayHost: null
    property var hostWindowRef: null

    // Staged target scale (independent of active QT_SCALE_FACTOR until user clicks Apply & Reload Shell)
    property real stagedScale: SettingsService.activeUiScale

    readonly property var presetScales: [1.0, 1.15, 1.25, 1.35, 1.5]
    readonly property bool isOneXMonitor: SettingsService.monitorInfoLoaded && SettingsService.monitorScale <= 1.05
    readonly property bool hasStagedChange: Math.abs(stagedScale - SettingsService.activeUiScale) >= 0.005
    readonly property bool isAtDefaultScale: Math.abs(stagedScale - 1.0) < 0.005
    readonly property bool activeIsNonDefault: Math.abs(SettingsService.activeUiScale - 1.0) >= 0.005

    function formatMonitorScale(sc) {
        const n = Number(sc);
        if (isNaN(n) || !isFinite(n) || n <= 0) {
            return "1.0×";
        }
        const fixed = n.toFixed(2);
        if (fixed.endsWith("00")) {
            return n.toFixed(1) + "×";
        }
        if (fixed.endsWith("0")) {
            return fixed.slice(0, -1) + "×";
        }
        return fixed + "×";
    }

    function setStagedScale(rawVal) {
        stagedScale = Settings.snapUiScale(rawVal, 1.0);
    }

    Layout.fillWidth: true
    spacing: 20

    Component.onCompleted: {
        stagedScale = SettingsService.activeUiScale;
        SettingsService.refreshMonitorInfo();
    }

    // =========================================================================
    // 1. DISPLAY & SCALE (NATIVE QT_SCALE_FACTOR PROCESS SCALING)
    // =========================================================================
    SettingsGroup {
        title: "Display & Scale"
        footerText: "Scales the entire Reticle Shell (top bar, islands, Control Center, and Settings) uniformly via native Qt 6 QT_SCALE_FACTOR. Persisted to ~/.config/reticle/scale.env."

        headerAction: Rectangle {
            Layout.preferredWidth: activeBadgeTxt.implicitWidth + 14
            Layout.preferredHeight: 20
            radius: 10
            color: Qt.rgba(1, 1, 1, 0.08)
            antialiasing: true

            Text {
                id: activeBadgeTxt
                anchors.centerIn: parent
                text: "Active: " + Math.round(SettingsService.activeUiScale * 100) + "%"
                color: Qt.rgba(1, 1, 1, 0.68)
                font.family: Theme.fontFamily
                font.pixelSize: 10
                font.weight: Font.DemiBold
                font.features: ({ "tnum": 1 })
                textFormat: Text.PlainText
            }
        }

        // Row 1: Quick Scale Presets (full-width macOS Sequoia segmented well — never clips when tiled)
        Item {
            id: presetsRowItem
            property bool isLastInGroup: false
            readonly property bool highlighted: SettingsService.highlightedSettingKey === "display-scale-presets"
            Layout.fillWidth: true
            implicitHeight: presetsCol.implicitHeight + 24

            Rectangle {
                anchors.fill: parent
                anchors.margins: 2
                radius: 10
                visible: presetsRowItem.highlighted
                color: Theme.accentSurface(Theme.toggleActiveBlue, 0.16)
                antialiasing: true
            }

            ColumnLayout {
                id: presetsCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 10

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        Layout.fillWidth: true
                        text: "Quick Scale Presets"
                        color: Qt.rgba(1, 1, 1, 0.94)
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }

                    Text {
                        Layout.fillWidth: true
                        text: page.isOneXMonitor
                            ? "135% and 150% are recommended for 1.0× monitors"
                            : "Select a preset scale for crisp vector & typography sizing"
                        color: Qt.rgba(1, 1, 1, 0.48)
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }
                }

                // Concentric frosted segmented pill container (outer radius 10 = inner radius 7 + pad 3)
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 36
                    radius: 10
                    color: Qt.rgba(1, 1, 1, 0.065)
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.07)
                    antialiasing: true

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 3
                        spacing: 3

                        Repeater {
                            model: page.presetScales

                            delegate: Rectangle {
                                id: presetPill
                                required property real modelData
                                readonly property int pct: Math.round(modelData * 100)
                                readonly property bool selected: Math.abs(page.stagedScale - modelData) < 0.005
                                readonly property bool isRecommended: page.isOneXMonitor && (pct === 135 || pct === 150)

                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                radius: 7
                                scale: presetArea.pressed ? 0.96 : 1.0
                                color: {
                                    if (selected) {
                                        return presetArea.pressed
                                            ? Qt.darker(Theme.toggleActiveBlue, 1.08)
                                            : Theme.toggleActiveBlue;
                                    }
                                    if (presetArea.pressed) return Qt.rgba(1, 1, 1, 0.16);
                                    if (presetArea.containsMouse) return Qt.rgba(1, 1, 1, 0.12);
                                    if (isRecommended) return Theme.accentSurface(Theme.toggleActiveBlue, 0.16);
                                    return "transparent";
                                }
                                antialiasing: true

                                Behavior on color {
                                    ColorAnimation { duration: Theme.scaledDuration(130); easing.type: Easing.OutCubic }
                                }
                                Behavior on scale {
                                    NumberAnimation { duration: Theme.scaledDuration(90); easing.type: Easing.OutCubic }
                                }

                                Row {
                                    anchors.centerIn: parent
                                    spacing: 4

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: presetPill.pct + "%"
                                        color: presetPill.selected
                                            ? "#FFFFFF"
                                            : (presetPill.isRecommended
                                                ? Qt.rgba(1, 1, 1, 0.94)
                                                : (presetArea.containsMouse ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.68)))
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                        font.weight: (presetPill.selected || presetPill.isRecommended) ? Font.DemiBold : Font.Medium
                                        font.features: ({ "tnum": 1 })
                                        textFormat: Text.PlainText
                                    }

                                    // Subtle Apple-quiet recommended indicator dot on 1.0x monitors
                                    Rectangle {
                                        visible: presetPill.isRecommended
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 4
                                        height: 4
                                        radius: 2
                                        color: presetPill.selected ? Qt.rgba(1, 1, 1, 0.92) : Theme.toggleActiveBlue
                                        antialiasing: true
                                    }
                                }

                                MouseArea {
                                    id: presetArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: page.setStagedScale(presetPill.modelData)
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

        // Row 2: Fine-Tune Slider (85% -> 160%, 5% steps) + Live Monitor Scale Readout
        Item {
            id: sliderRowItem
            readonly property bool showBottomDivider: page.hasStagedChange
                || (page.activeIsNonDefault && !SettingsService.scaleConfirmPending)
            property bool isLastInGroup: !showBottomDivider
            readonly property bool highlighted: SettingsService.highlightedSettingKey === "display-scale-slider"

            Layout.fillWidth: true
            implicitHeight: sliderCol.implicitHeight + 24

            Rectangle {
                anchors.fill: parent
                anchors.margins: 2
                radius: 10
                visible: sliderRowItem.highlighted
                color: Theme.accentSurface(Theme.toggleActiveBlue, 0.16)
                antialiasing: true
            }

            ColumnLayout {
                id: sliderCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        Layout.fillWidth: true
                        text: "Shell UI Scale"
                        color: Qt.rgba(1, 1, 1, 0.94)
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }

                    Text {
                        text: Math.round(page.stagedScale * 100) + "%"
                        color: page.hasStagedChange ? Theme.toggleActiveBlue : Qt.rgba(1, 1, 1, 0.90)
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        font.features: ({ "tnum": 1 })
                        textFormat: Text.PlainText
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Text {
                        text: "85%"
                        color: Qt.rgba(1, 1, 1, 0.40)
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.weight: Font.Medium
                        font.features: ({ "tnum": 1 })
                        textFormat: Text.PlainText
                    }

                    ReticleSlider {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 22
                        accentColor: Theme.toggleActiveBlue
                        stepSize: 0.05 / 0.75
                        value: Math.max(0.0, Math.min(1.0, (page.stagedScale - 0.85) / 0.75))
                        onMoved: v => {
                            page.setStagedScale(0.85 + v * 0.75);
                        }
                    }

                    Text {
                        text: "160%"
                        color: Qt.rgba(1, 1, 1, 0.40)
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.weight: Font.Medium
                        font.features: ({ "tnum": 1 })
                        textFormat: Text.PlainText
                    }
                }

                Text {
                    Layout.fillWidth: true
                    text: {
                        const monPart = SettingsService.monitorInfoLoaded
                            ? ("Monitor Scale: " + page.formatMonitorScale(SettingsService.monitorScale)
                                + (SettingsService.monitorName.length > 0 ? (" (" + SettingsService.monitorName + ")") : ""))
                            : "Monitor Scale: --";
                        return monPart + " · Shell UI Scale: " + Math.round(page.stagedScale * 100) + "%";
                    }
                    color: Qt.rgba(1, 1, 1, 0.48)
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.features: ({ "tnum": 1 })
                    wrapMode: Text.WordWrap
                    textFormat: Text.PlainText
                }
            }

            Rectangle {
                visible: sliderRowItem.showBottomDivider
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                anchors.bottom: parent.bottom
                height: 1
                color: Qt.rgba(1, 1, 1, 0.07)
            }
        }

        // Row 3: Action Bar (appears cleanly whenever staged scale differs from active QT_SCALE_FACTOR)
        Item {
            id: actionBarRow
            property bool isLastInGroup: true
            visible: page.hasStagedChange
            Layout.fillWidth: true
            implicitHeight: visible ? (actionFlow.implicitHeight + 24) : 0
            clip: true

            Flow {
                id: actionFlow
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 8

                Row {
                    height: 28
                    spacing: 8

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 7
                        height: 7
                        radius: 3.5
                        color: Theme.toggleActiveBlue
                        antialiasing: true
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: SettingsService.scaleReloadInProgress
                            ? "Reloading Reticle Shell..."
                            : (Math.round(SettingsService.activeUiScale * 100) + "% → "
                                + Math.round(page.stagedScale * 100) + "%")
                        color: Qt.rgba(1, 1, 1, 0.82)
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        font.features: ({ "tnum": 1 })
                        textFormat: Text.PlainText
                    }
                }

                SettingsPillButton {
                    label: page.isAtDefaultScale ? "Cancel" : "Reset to 100%"
                    onTriggered: {
                        if (page.isAtDefaultScale) {
                            page.setStagedScale(SettingsService.activeUiScale);
                        } else {
                            page.setStagedScale(1.0);
                        }
                    }
                }

                SettingsPillButton {
                    label: SettingsService.scaleReloadInProgress ? "Reloading..." : "Apply & Reload Shell"
                    primary: true
                    onTriggered: {
                        if (!SettingsService.scaleReloadInProgress) {
                            SettingsService.applyUiScale(page.stagedScale, true);
                        }
                    }
                }
            }
        }

        // Subtle Reset row when active scale != 100% and nothing new is staged yet
        SettingsRow {
            visible: !page.hasStagedChange && page.activeIsNonDefault && !SettingsService.scaleConfirmPending
            isLastInGroup: true
            title: "Reset Shell Scale"
            subtitle: "Restore default 100% native scale"

            SettingsPillButton {
                label: "Reset to 100%"
                onTriggered: page.setStagedScale(1.0)
            }
        }
    }

    // =========================================================================
    // 2. WINDOW & APPEARANCE (MOVED FROM ISLANDS -> PROFILES)
    // =========================================================================
    SettingsGroup {
        title: "Window & Appearance"
        footerText: "Adjusts Reticle Settings glass opacity (55%–100%) and top Dynamic Island auto-hide behavior."

        Item {
            id: opacityRowItem
            property bool isLastInGroup: false
            readonly property bool highlighted: SettingsService.highlightedSettingKey === "window-opacity"
            Layout.fillWidth: true
            implicitHeight: opacityCol.implicitHeight + 24

            Rectangle {
                anchors.fill: parent
                anchors.margins: 2
                radius: 10
                visible: opacityRowItem.highlighted
                color: Theme.accentSurface(Theme.toggleActiveBlue, 0.16)
                antialiasing: true
            }

            ColumnLayout {
                id: opacityCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        Layout.fillWidth: true
                        text: "Window Glass Opacity"
                        color: Qt.rgba(1, 1, 1, 0.94)
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }

                    Text {
                        text: Math.round(SettingsService.windowOpacity * 100) + "%"
                        color: Qt.rgba(1, 1, 1, 0.88)
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        font.features: ({ "tnum": 1 })
                        textFormat: Text.PlainText
                    }
                }

                ReticleSlider {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 22
                    accentColor: Theme.toggleActiveBlue
                    stepSize: 0.04
                    value: Math.max(0.0, Math.min(1.0, (SettingsService.windowOpacity - 0.55) / 0.45))
                    onMoved: v => {
                        SettingsService.setWindowOpacity(0.55 + v * 0.45);
                    }
                }

                Text {
                    Layout.fillWidth: true
                    text: "Live preview with native Hyprland compositor blur"
                    color: Qt.rgba(1, 1, 1, 0.48)
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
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

        SettingsRow {
            title: "Auto-Hide Main Island"
            subtitle: "Tuck the top bar away and glide it smoothly over windows on top-edge hover"
            settingKey: "auto-hide-bar"
            isLastInGroup: true

            SettingsToggle {
                checked: SettingsService.autoHideBar
                onToggled: next => SettingsService.setAutoHideBar(next)
            }
        }
    }
}
