import QtQuick
import "../../core"
import "../../services"

Item {
    id: clockIsland

    // Standard Reticle Island Contract
    property string stage: "minimal"
    property bool detached: false
    property var windowRef: null

    // Explicit tabular dimensions per stage (works cleanly in both Docked and DetachedHost)
    readonly property int minimalPillW: Math.max(58, Math.ceil(minimalTimeLabel.implicitWidth) + 18)

    implicitWidth: {
        if (stage === "expanded") return SettingsService.use24HourClock ? 212 : 256;
        if (stage === "extended") return SettingsService.use24HourClock ? 176 : 216;
        return minimalPillW;
    }

    implicitHeight: {
        if (stage === "expanded") return 68;
        if (stage === "extended") return 54;
        return Theme.islandMinimalSize;
    }

    // Stage 1 (Docked Minimal Exception): Compact time half-pill in pure white
    Rectangle {
        visible: clockIsland.stage === "minimal"
        anchors.centerIn: parent
        width: clockIsland.minimalPillW
        height: Theme.islandMinimalSize
        radius: height / 2
        color: Qt.rgba(1, 1, 1, 0.08)
        antialiasing: true

        Text {
            id: minimalTimeLabel
            anchors.centerIn: parent
            text: SystemService.timeMinimal
            color: Theme.neutral
            font.family: Theme.fontFamily
            font.pixelSize: 13
            font.weight: Font.DemiBold
            font.features: ({ "tnum": 1 })
            renderType: Text.NativeRendering
            textFormat: Text.PlainText
        }
    }

    // Stage 2 & Stage 3 (Extended / Expanded / Detached): Bold tabular HH:MM:SS
    Item {
        visible: clockIsland.stage !== "minimal"
        anchors.fill: parent

        Text {
            anchors.centerIn: parent
            text: SystemService.timeHHMMSS
            color: Theme.neutral
            font.family: Theme.fontFamily
            font.pixelSize: clockIsland.stage === "expanded" ? 32 : 26
            font.weight: Font.Bold
            font.letterSpacing: 0.5
            font.features: ({ "tnum": 1 })
            renderType: Text.NativeRendering
            textFormat: Text.PlainText
        }
    }
}
