import QtQuick
import QtQuick.Layouts
import "../../core"
import "../../components"
import "../../services"

Item {
    id: voiceIsland

    // Standard Reticle Island Contract (2-stage only: minimal & extended; NO expanded stage)
    property string stage: "minimal"
    property bool detached: false
    property bool hostedInSettings: false
    property var windowRef: null

    signal hostedStageChangeRequested(string nextStage)

    readonly property color accent: Theme.critical // #FF453A
    readonly property bool isRecording: RecordingService.voiceRecording
    readonly property bool isStaged: RecordingService.voiceStaged
    readonly property var spectrum: RecordingService.voiceSpectrum

    // 7 sampled indices across the 20-bar spectrum for the compact 32x32 minimal spectrogram
    readonly property var minimalIndices: [1, 4, 7, 10, 13, 16, 18]

    // Explicit deterministic dimensions per stage for IslandHost & DetachedHost
    implicitWidth: stage === "extended" ? 288 : Theme.islandMinimalSize
    implicitHeight: stage === "extended" ? 60 : Theme.islandMinimalSize

    function onMinimalClick() {
        if (hostedInSettings) {
            hostedStageChangeRequested("extended");
            return;
        }
        if (RecordingService.voiceRecording) {
            if (ShellState.stagedExtendedId === "voicerec") {
                ShellState.clearStagedExtended();
            } else {
                ShellState.setStagedExtended("voicerec");
            }
        } else if (RecordingService.voiceStaged) {
            RecordingService.dismissVoiceStaging();
        }
    }

    function spectrumLevelAt(idx) {
        if (!isRecording || !spectrum || idx < 0 || idx >= spectrum.length) {
            return 0.0;
        }
        const v = Number(spectrum[idx]);
        return isNaN(v) ? 0.0 : Math.max(0.0, Math.min(1.0, v));
    }

    // =========================================================================
    // STAGE 1: MINIMAL (32x32 — Red vertical spectrogram lines dancing live)
    // =========================================================================
    Item {
        id: minimalView
        visible: voiceIsland.stage === "minimal"
        anchors.fill: parent

        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: voiceIsland.isRecording
                ? Theme.accentSurface(voiceIsland.accent, 0.14)
                : Qt.rgba(1, 1, 1, 0.06)
            antialiasing: true

            Behavior on color {
                ColorAnimation {
                    duration: Theme.scaledDuration(180)
                    easing.type: Easing.OutCubic
                }
            }

            Row {
                id: minimalSpecRow
                anchors.centerIn: parent
                height: 20
                spacing: 2

                Repeater {
                    model: voiceIsland.minimalIndices

                    delegate: Rectangle {
                        required property int modelData
                        readonly property real level: voiceIsland.spectrumLevelAt(modelData)

                        y: Math.round((minimalSpecRow.height - height) * 0.5)
                        width: 2
                        height: voiceIsland.isRecording
                            ? Math.max(4, Math.round(4 + level * 15))
                            : 3
                        radius: 1
                        color: voiceIsland.accent
                        opacity: voiceIsland.isRecording ? (0.76 + 0.24 * level) : 0.72
                        antialiasing: true

                        Behavior on height {
                            NumberAnimation {
                                duration: 70
                                easing.type: Easing.OutCubic
                            }
                        }

                        Behavior on opacity {
                            NumberAnimation {
                                duration: 90
                                easing.type: Easing.OutCubic
                            }
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // STAGE 2: EXTENDED (Hover or Staged — Playline Spectrogram + Timer + Capture)
    // =========================================================================
    Item {
        id: extendedView
        visible: voiceIsland.stage !== "minimal"
        anchors.fill: parent

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 10
            anchors.topMargin: 8
            anchors.bottomMargin: 8
            spacing: 12

            // Left / Center: Sleek horizontal playline with live red vertical spectrogram bars
            Item {
                id: playlineTrack
                Layout.fillWidth: true
                Layout.preferredHeight: 38

                // Horizontal playline baseline (still when staged, subtle red tint while capturing)
                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    height: 1.5
                    radius: 0.75
                    color: voiceIsland.isRecording
                        ? Theme.accentSurface(voiceIsland.accent, 0.42)
                        : Qt.rgba(1, 1, 1, 0.22)
                    antialiasing: true

                    Behavior on color {
                        ColorAnimation {
                            duration: Theme.scaledDuration(180)
                            easing.type: Easing.OutCubic
                        }
                    }
                }

                // 20 red vertical spectrogram lines rising cleanly along the playline
                Row {
                    id: spectrogramRow
                    anchors.centerIn: parent
                    height: 36
                    spacing: 4

                    Repeater {
                        model: RecordingService.spectrumBarCount

                        delegate: Rectangle {
                            required property int index
                            readonly property real level: voiceIsland.spectrumLevelAt(index)

                            y: Math.round((spectrogramRow.height - height) * 0.5)
                            width: 2.5
                            height: voiceIsland.isRecording
                                ? Math.max(3, Math.round(3 + level * 31))
                                : 2
                            radius: 1.25
                            color: voiceIsland.accent
                            opacity: voiceIsland.isRecording ? (0.68 + 0.32 * level) : 0.42
                            antialiasing: true

                            Behavior on height {
                                NumberAnimation {
                                    duration: 65
                                    easing.type: Easing.OutCubic
                                }
                            }

                            Behavior on opacity {
                                NumberAnimation {
                                    duration: 100
                                    easing.type: Easing.OutCubic
                                }
                            }
                        }
                    }
                }
            }

            // Right of playline: Crisp tabular recording time counter
            Text {
                Layout.alignment: Qt.AlignVCenter
                text: RecordingService.voiceFormatted
                color: voiceIsland.isRecording ? "#F5F5F7" : "#8E8E93"
                font.family: Theme.fontFamily
                font.pixelSize: RecordingService.voiceFormatted.length > 5 ? 13 : 15
                font.weight: Font.DemiBold
                font.features: ({ "tnum": 1 })
                textFormat: Text.PlainText

                Behavior on color {
                    ColorAnimation {
                        duration: Theme.scaledDuration(160)
                        easing.type: Easing.OutCubic
                    }
                }
            }

            // Far Right: Iconic Apple-style red square inside a white ring Capture / Stop button
            Item {
                id: captureButton
                Layout.alignment: Qt.AlignVCenter
                Layout.preferredWidth: 40
                Layout.preferredHeight: 40

                scale: captureArea.pressed ? 0.92 : (captureArea.containsMouse ? 1.04 : 1.0)
                transformOrigin: Item.Center

                Behavior on scale {
                    NumberAnimation {
                        duration: Theme.scaledDuration(130)
                        easing.type: Easing.OutCubic
                    }
                }

                // Crisp outer white ring
                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    color: captureArea.pressed
                        ? Qt.rgba(1, 1, 1, 0.10)
                        : (captureArea.containsMouse ? Qt.rgba(1, 1, 1, 0.06) : "transparent")
                    border.width: 2.5
                    border.color: captureArea.containsMouse ? "#FFFFFF" : "#F5F5F7"
                    antialiasing: true

                    Behavior on color {
                        ColorAnimation {
                            duration: Theme.scaledDuration(130)
                            easing.type: Easing.OutCubic
                        }
                    }
                }

                // Inner solid Apple red rounded square (subtle visual morph between staged & recording)
                Rectangle {
                    anchors.centerIn: parent
                    width: voiceIsland.isRecording ? 15 : 18
                    height: voiceIsland.isRecording ? 15 : 18
                    radius: voiceIsland.isRecording ? 3.8 : 5.2
                    color: captureArea.pressed
                        ? Qt.darker(voiceIsland.accent, 1.12)
                        : (captureArea.containsMouse ? Qt.lighter(voiceIsland.accent, 1.06) : voiceIsland.accent)
                    antialiasing: true

                    Behavior on width {
                        NumberAnimation {
                            duration: Theme.scaledDuration(160)
                            easing.type: Easing.OutExpo
                        }
                    }
                    Behavior on height {
                        NumberAnimation {
                            duration: Theme.scaledDuration(160)
                            easing.type: Easing.OutExpo
                        }
                    }
                    Behavior on radius {
                        NumberAnimation {
                            duration: Theme.scaledDuration(160)
                            easing.type: Easing.OutExpo
                        }
                    }
                    Behavior on color {
                        ColorAnimation {
                            duration: Theme.scaledDuration(120)
                            easing.type: Easing.OutCubic
                        }
                    }
                }

                MouseArea {
                    id: captureArea
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (RecordingService.voiceRecording) {
                            RecordingService.stopVoiceRecording();
                        } else {
                            RecordingService.startVoiceRecording();
                        }
                    }
                }
            }
        }
    }
}
