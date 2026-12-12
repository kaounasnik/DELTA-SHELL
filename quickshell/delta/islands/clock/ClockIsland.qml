import QtQuick
import "../../core"
import "../../services"

Item {
    id: clockIsland

    // Standard Delta Island Contract
    property string stage: "minimal"
    property bool detached: false
    property var windowRef: null

    // Explicit tabular dimensions per stage (works cleanly in both Docked and DetachedHost)
    implicitWidth: {
        if (stage === "expanded") return 212;
        if (stage === "extended") return 176;
        return 58;
    }

    implicitHeight: {
        if (stage === "expanded") return 68;
        if (stage === "extended") return 54;
        return Theme.islandMinimalSize;
    }

    // Stage 1 (Docked Minimal Exception): Compact HH:MM half-pill in pure white
    Rectangle {
        visible: clockIsland.stage === "minimal"
        anchors.centerIn: parent
        width: 58
        height: Theme.islandMinimalSize
        radius: height / 2
        color: Qt.rgba(1, 1, 1, 0.08)
        antialiasing: true

        Text {
            anchors.centerIn: parent
            text: SystemService.timeHHMM
            color: Theme.neutral
            font.family: Theme.fontFamily
            font.pixelSize: 13
            font.weight: Font.DemiBold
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
            renderType: Text.NativeRendering
            textFormat: Text.PlainText
        }
    }
}
