import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "."
import "../components"
import "../services"

PanelWindow {
    id: brightnessWin

    property real openProgress: 0.0

    readonly property int pillWidth: Theme.islandExpandedWidth
    readonly property int displayCount: PowerService.displays.length
    readonly property bool showKbdRow: PowerService.hasKeyboardBacklight

    readonly property bool closingAnimRunning: !ShellState.brightnessOverlayOpen
        && (openAnim.running || openProgress > 0.001)

    // Strictly false when closed so we never hit the empty Region {} click-through trap
    visible: ShellState.brightnessOverlayOpen || closingAnimRunning
    color: "transparent"

    // Anchored top-center directly below the main Dynamic Island
    anchors.top: true
    margins.top: 52

    implicitWidth: pillWidth + 24
    implicitHeight: 380

    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "delta-brightness-overlay"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: ShellState.brightnessOverlayOpen
        ? WlrKeyboardFocus.OnDemand
        : WlrKeyboardFocus.None

    mask: Region {
        id: overlayMask
        item: brightnessPill
    }

    HyprlandFocusGrab {
        id: brightnessGrab
        windows: [brightnessWin]
        active: ShellState.brightnessOverlayOpen
        onCleared: {
            if (ShellState.brightnessOverlayOpen) {
                ShellState.closeBrightnessOverlay();
            }
        }
    }

    NumberAnimation {
        id: openAnim
        target: brightnessWin
        property: "openProgress"
    }

    Connections {
        target: ShellState
        function onBrightnessOverlayOpenChanged() {
            openAnim.stop();

            if (ShellState.brightnessOverlayOpen) {
                PowerService.refreshBrightness();
                PowerService.startKbdSync();

                openAnim.to = 1.0;
                openAnim.duration = Theme.scaledDuration(200);
                openAnim.easing.type = Easing.OutCubic;
                openAnim.start();

                Qt.callLater(() => {
                    if (ShellState.brightnessOverlayOpen) {
                        keyScope.forceActiveFocus();
                    }
                });
            } else {
                PowerService.stopKbdSync();

                openAnim.to = 0.0;
                openAnim.duration = Theme.scaledDuration(150);
                openAnim.easing.type = Easing.InCubic;
                openAnim.start();
            }
        }
    }

    Component.onDestruction: {
        PowerService.stopKbdSync();
    }

    PillSurface {
        id: brightnessPill

        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(4 - 12 * (1.0 - brightnessWin.openProgress))

        targetWidth: brightnessWin.pillWidth
        targetHeight: Math.min(352, Math.max(72, Math.ceil(contentCol.implicitHeight + 32)))
        targetRadius: Theme.radiusExpanded
        springMotion: false

        opacity: brightnessWin.openProgress
        scale: 0.96 + 0.04 * brightnessWin.openProgress
        transformOrigin: Item.Top

        onXChanged: overlayMask.changed()
        onYChanged: overlayMask.changed()
        onWidthChanged: overlayMask.changed()
        onHeightChanged: overlayMask.changed()

        FocusScope {
            id: keyScope
            anchors.fill: parent
            focus: true

            Keys.onEscapePressed: event => {
                ShellState.closeBrightnessOverlay();
                event.accepted = true;
            }

            ColumnLayout {
                id: contentCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                anchors.topMargin: 16
                spacing: 14

                // Detected display brightness sliders (pastel orange sun symbol + systemAccent slider)
                Repeater {
                    model: PowerService.displays

                    delegate: ColumnLayout {
                        id: dispRow

                        required property var modelData
                        readonly property bool showLabel: brightnessWin.displayCount > 1
                        readonly property int currentPct: PowerService.displayValues[modelData.id] !== undefined
                            ? PowerService.displayValues[modelData.id]
                            : 50

                        Layout.fillWidth: true
                        spacing: 6

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            SunBrightnessIcon {
                                Layout.preferredWidth: 20
                                Layout.preferredHeight: 20
                                Layout.alignment: Qt.AlignVCenter
                                accentColor: Theme.brightnessSunIcon
                            }

                            Text {
                                Layout.fillWidth: true
                                text: dispRow.showLabel ? dispRow.modelData.label : "Display"
                                color: Theme.textPrimary
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontXs
                                font.weight: Font.Medium
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                            }

                            Text {
                                text: dispRow.currentPct + "%"
                                color: Theme.textMuted
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontXs
                                font.weight: Font.Medium
                                horizontalAlignment: Text.AlignRight
                                textFormat: Text.PlainText
                            }
                        }

                        DeltaSlider {
                            Layout.fillWidth: true
                            value: dispRow.currentPct / 100.0
                            accentColor: Theme.systemAccent
                            stepSize: 0.05
                            onMoved: newValue => {
                                PowerService.setDisplayBrightness(
                                    dispRow.modelData.id,
                                    Math.round(newValue * 100)
                                );
                            }
                        }
                    }
                }

                // Fallback strictly when no display backlight or DDC monitor is available
                RowLayout {
                    visible: brightnessWin.displayCount === 0
                    Layout.fillWidth: true
                    spacing: 10

                    SunBrightnessIcon {
                        Layout.preferredWidth: 20
                        Layout.preferredHeight: 20
                        Layout.alignment: Qt.AlignVCenter
                        accentColor: Theme.textMuted
                    }

                    Text {
                        Layout.fillWidth: true
                        text: PowerService.refreshingBrightness
                            ? "Detecting displays..."
                            : "No controllable displays found"
                        color: Theme.textMuted
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontXs
                        textFormat: Text.PlainText
                    }
                }

                // Hairline separator strictly when keyboard backlight is present
                Rectangle {
                    visible: brightnessWin.showKbdRow
                    Layout.fillWidth: true
                    Layout.preferredHeight: 1
                    color: Theme.borderHairline
                }

                // Keyboard backlight slider (pastel blue vector symbol + systemAccent slider)
                ColumnLayout {
                    visible: brightnessWin.showKbdRow
                    Layout.fillWidth: true
                    spacing: 6

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        KeyboardBacklightIcon {
                            Layout.preferredWidth: 20
                            Layout.preferredHeight: 20
                            Layout.alignment: Qt.AlignVCenter
                            accentColor: Theme.kbdBacklightIcon
                        }

                        Text {
                            Layout.fillWidth: true
                            text: "Keyboard"
                            color: Theme.textPrimary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontXs
                            font.weight: Font.Medium
                            textFormat: Text.PlainText
                        }

                        Text {
                            text: PowerService.keyboardBrightness + "%"
                            color: Theme.textMuted
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontXs
                            font.weight: Font.Medium
                            horizontalAlignment: Text.AlignRight
                            textFormat: Text.PlainText
                        }
                    }

                    DeltaSlider {
                        Layout.fillWidth: true
                        value: PowerService.keyboardBrightness / 100.0
                        accentColor: Theme.systemAccent
                        stepSize: (PowerService.keyboardMaxValue > 0 && PowerService.keyboardMaxValue <= 10)
                            ? (1.0 / PowerService.keyboardMaxValue)
                            : 0.1
                        onMoved: newValue => {
                            PowerService.setKeyboardBrightness(Math.round(newValue * 100));
                        }
                    }
                }
            }
        }
    }
}
