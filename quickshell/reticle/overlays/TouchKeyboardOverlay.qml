import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import "../core"
import "../services"

PanelWindow {
    id: oskWindow

    property real openProgress: 0.0
    property bool shiftOnce: false
    property bool capsActive: false
    property bool ctrlActive: false
    property bool altActive: false
    property bool superActive: false

    readonly property bool wantVisible: TabletService.oskVisible
        && TabletService.wvkbdBin.length === 0
        && !ShellState.screenLocked

    readonly property int screenW: (screen && screen.width > 0) ? screen.width : 1920
    readonly property int deckWidth: Math.min(Math.max(540, screenW - 24), 920)
    readonly property int deckHeight: 274
    readonly property bool isGreek: TabletService.oskLayout === "gr"
    readonly property bool shifted: shiftOnce || capsActive

    readonly property string uinputScriptPath: decodeURIComponent(
        Qt.resolvedUrl("../scripts/osk_uinput.py").toString().replace(/^file:\/\//, "")
    )

    visible: wantVisible || slideAnim.running || openProgress > 0.001
    color: "transparent"

    anchors.bottom: true
    margins.bottom: TabletService.homePillVisible ? 34 : 10

    implicitWidth: deckWidth + 16
    implicitHeight: deckHeight + 16

    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "reticle-touch-osk"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    mask: Region {
        id: oskMask
        item: oskDeck
    }

    NumberAnimation {
        id: slideAnim
        target: oskWindow
        property: "openProgress"
    }

    function _syncOpenState() {
        slideAnim.stop();
        if (wantVisible) {
            slideAnim.to = 1.0;
            slideAnim.duration = Theme.scaledDuration(220);
            slideAnim.easing.type = Easing.OutExpo;
            slideAnim.start();
        } else {
            slideAnim.to = 0.0;
            slideAnim.duration = Theme.scaledDuration(130);
            slideAnim.easing.type = Easing.InCubic;
            slideAnim.start();
        }
    }

    onWantVisibleChanged: _syncOpenState()

    Component.onCompleted: {
        if (wantVisible) {
            openProgress = 1.0;
        }
    }

    Component.onDestruction: {
        uinputProc.running = false;
    }

    function activeMods() {
        const mods = [];
        if (ctrlActive) mods.push("KEY_LEFTCTRL");
        if (altActive) mods.push("KEY_LEFTALT");
        if (superActive) mods.push("KEY_LEFTMETA");
        if (shiftOnce) mods.push("KEY_LEFTSHIFT");
        return mods;
    }

    function sendKey(keyCode, isMod) {
        if (keyCode === "KEY_LEFTSHIFT") {
            shiftOnce = !shiftOnce;
            return;
        }
        if (keyCode === "KEY_CAPSLOCK") {
            capsActive = !capsActive;
            if (uinputProc.running) {
                uinputProc.write(JSON.stringify({ key: "KEY_CAPSLOCK", mods: [] }) + "\n");
            }
            return;
        }
        if (keyCode === "KEY_LEFTCTRL") {
            ctrlActive = !ctrlActive;
            return;
        }
        if (keyCode === "KEY_LEFTALT") {
            altActive = !altActive;
            return;
        }
        if (keyCode === "KEY_LEFTMETA") {
            superActive = !superActive;
            return;
        }

        const mods = activeMods();
        if (uinputProc.running) {
            uinputProc.write(JSON.stringify({ key: keyCode, mods: mods }) + "\n");
        }
        if (!isMod) {
            shiftOnce = false;
            ctrlActive = false;
            altActive = false;
            superActive = false;
        }
    }

    function _handleUinputLine(rawLine) {
        const line = String(rawLine || "").trim();
        if (line.length === 0) return;
        try {
            const msg = JSON.parse(line);
            if (msg && msg.event === "status") {
                TabletService.setUinputStatus(msg.writable === true, msg.error || "");
            }
        } catch (e) {}
    }

    Process {
        id: uinputProc
        stdinEnabled: true
        command: ["python3", "-u", oskWindow.uinputScriptPath]
        running: oskWindow.visible

        stdout: SplitParser {
            onRead: line => oskWindow._handleUinputLine(line)
        }
    }

    readonly property var row0: [
        { k: "KEY_1", en: "1", s: "!", gr: "1", w: 1.0 },
        { k: "KEY_2", en: "2", s: "@", gr: "2", w: 1.0 },
        { k: "KEY_3", en: "3", s: "#", gr: "3", w: 1.0 },
        { k: "KEY_4", en: "4", s: "$", gr: "4", w: 1.0 },
        { k: "KEY_5", en: "5", s: "%", gr: "5", w: 1.0 },
        { k: "KEY_6", en: "6", s: "^", gr: "6", w: 1.0 },
        { k: "KEY_7", en: "7", s: "&", gr: "7", w: 1.0 },
        { k: "KEY_8", en: "8", s: "*", gr: "8", w: 1.0 },
        { k: "KEY_9", en: "9", s: "(", gr: "9", w: 1.0 },
        { k: "KEY_0", en: "0", s: ")", gr: "0", w: 1.0 },
        { k: "KEY_MINUS", en: "-", s: "_", gr: "-", w: 1.0 },
        { k: "KEY_EQUAL", en: "=", s: "+", gr: "=", w: 1.0 },
        { k: "KEY_BACKSPACE", en: "⌫", s: "⌫", gr: "⌫", w: 1.6, fn: true }
    ]

    readonly property var row1: [
        { k: "KEY_TAB", en: "Tab", s: "Tab", gr: "Tab", w: 1.35, fn: true },
        { k: "KEY_Q", en: "q", s: "Q", gr: ";", gs: ":", w: 1.0 },
        { k: "KEY_W", en: "w", s: "W", gr: "ς", gs: "΅", w: 1.0 },
        { k: "KEY_E", en: "e", s: "E", gr: "ε", gs: "Ε", w: 1.0 },
        { k: "KEY_R", en: "r", s: "R", gr: "ρ", gs: "Ρ", w: 1.0 },
        { k: "KEY_T", en: "t", s: "T", gr: "τ", gs: "Τ", w: 1.0 },
        { k: "KEY_Y", en: "y", s: "Y", gr: "υ", gs: "Υ", w: 1.0 },
        { k: "KEY_U", en: "u", s: "U", gr: "θ", gs: "Θ", w: 1.0 },
        { k: "KEY_I", en: "i", s: "I", gr: "ι", gs: "Ι", w: 1.0 },
        { k: "KEY_O", en: "o", s: "O", gr: "ο", gs: "Ο", w: 1.0 },
        { k: "KEY_P", en: "p", s: "P", gr: "π", gs: "Π", w: 1.0 },
        { k: "KEY_LEFTBRACE", en: "[", s: "{", gr: "[", w: 1.0 },
        { k: "KEY_RIGHTBRACE", en: "]", s: "}", gr: "]", w: 1.0 }
    ]

    readonly property var row2: [
        { k: "KEY_CAPSLOCK", en: "Caps", s: "Caps", gr: "Caps", w: 1.55, fn: true, mod: "caps" },
        { k: "KEY_A", en: "a", s: "A", gr: "α", gs: "Α", w: 1.0 },
        { k: "KEY_S", en: "s", s: "S", gr: "σ", gs: "Σ", w: 1.0 },
        { k: "KEY_D", en: "d", s: "D", gr: "δ", gs: "Δ", w: 1.0 },
        { k: "KEY_F", en: "f", s: "F", gr: "φ", gs: "Φ", w: 1.0 },
        { k: "KEY_G", en: "g", s: "G", gr: "γ", gs: "Γ", w: 1.0 },
        { k: "KEY_H", en: "h", s: "H", gr: "η", gs: "Η", w: 1.0 },
        { k: "KEY_J", en: "j", s: "J", gr: "ξ", gs: "Ξ", w: 1.0 },
        { k: "KEY_K", en: "k", s: "K", gr: "κ", gs: "Κ", w: 1.0 },
        { k: "KEY_L", en: "l", s: "L", gr: "λ", gs: "Λ", w: 1.0 },
        { k: "KEY_SEMICOLON", en: ";", s: ":", gr: "΄", gs: "¨", w: 1.0 },
        { k: "KEY_APOSTROPHE", en: "'", s: "\"", gr: "'", w: 1.0 },
        { k: "KEY_ENTER", en: "Return", s: "Return", gr: "Return", w: 1.75, fn: true, accent: true }
    ]

    readonly property var row3: [
        { k: "KEY_LEFTSHIFT", en: "Shift", s: "Shift", gr: "Shift", w: 1.7, fn: true, mod: "shift" },
        { k: "KEY_Z", en: "z", s: "Z", gr: "ζ", gs: "Ζ", w: 1.0 },
        { k: "KEY_X", en: "x", s: "X", gr: "χ", gs: "Χ", w: 1.0 },
        { k: "KEY_C", en: "c", s: "C", gr: "ψ", gs: "Ψ", w: 1.0 },
        { k: "KEY_V", en: "v", s: "V", gr: "ω", gs: "Ω", w: 1.0 },
        { k: "KEY_B", en: "b", s: "B", gr: "β", gs: "Β", w: 1.0 },
        { k: "KEY_N", en: "n", s: "N", gr: "ν", gs: "Ν", w: 1.0 },
        { k: "KEY_M", en: "m", s: "M", gr: "μ", gs: "Μ", w: 1.0 },
        { k: "KEY_COMMA", en: ",", s: "<", gr: ",", w: 1.0 },
        { k: "KEY_DOT", en: ".", s: ">", gr: ".", w: 1.0 },
        { k: "KEY_SLASH", en: "/", s: "?", gr: "/", w: 1.0 },
        { k: "KEY_UP", en: "↑", s: "↑", gr: "↑", w: 1.15, fn: true }
    ]

    readonly property var row4: [
        { k: "KEY_LEFTCTRL", en: "Ctrl", s: "Ctrl", gr: "Ctrl", w: 1.25, fn: true, mod: "ctrl" },
        { k: "KEY_LEFTMETA", en: "Super", s: "Super", gr: "Super", w: 1.25, fn: true, mod: "super" },
        { k: "KEY_LEFTALT", en: "Alt", s: "Alt", gr: "Alt", w: 1.15, fn: true, mod: "alt" },
        { k: "KEY_SPACE", en: "Space", s: "Space", gr: "Space", w: 4.8 },
        { k: "KEY_LEFT", en: "←", s: "←", gr: "←", w: 1.05, fn: true },
        { k: "KEY_DOWN", en: "↓", s: "↓", gr: "↓", w: 1.05, fn: true },
        { k: "KEY_RIGHT", en: "→", s: "→", gr: "→", w: 1.05, fn: true }
    ]

    function keyLabel(item) {
        if (isGreek) {
            if (shifted && item.gs) return item.gs;
            if (item.gr) return item.gr;
        }
        return shifted ? (item.s || item.en) : item.en;
    }

    function isKeyModActive(modName) {
        if (modName === "shift") return oskWindow.shiftOnce;
        if (modName === "caps") return oskWindow.capsActive;
        if (modName === "ctrl") return oskWindow.ctrlActive;
        if (modName === "alt") return oskWindow.altActive;
        if (modName === "super") return oskWindow.superActive;
        return false;
    }

    component KeyRowStrip: RowLayout {
        required property var keysModel
        Layout.fillWidth: true
        Layout.preferredHeight: 40
        spacing: 6

        Repeater {
            model: keysModel

            delegate: Rectangle {
                id: keyCap
                required property var modelData
                readonly property bool isModActive: modelData.mod ? oskWindow.isKeyModActive(modelData.mod) : false
                readonly property bool isAccentEnter: modelData.accent === true
                readonly property bool isFn: modelData.fn === true

                Layout.fillWidth: true
                Layout.preferredWidth: Math.round((modelData.w || 1.0) * 56)
                Layout.preferredHeight: 40
                radius: 10
                antialiasing: true
                scale: keyArea.pressed ? 0.94 : 1.0

                color: {
                    if (isModActive || isAccentEnter) {
                        return keyArea.pressed ? Qt.darker(Theme.toggleActiveBlue, 1.08) : Theme.toggleActiveBlue;
                    }
                    if (keyArea.pressed) {
                        return Theme.isLight ? Qt.rgba(0, 0, 0, 0.22) : Qt.rgba(1, 1, 1, 0.24);
                    }
                    if (keyArea.containsMouse) {
                        return Theme.isLight ? Qt.rgba(0, 0, 0, 0.14) : Qt.rgba(1, 1, 1, 0.17);
                    }
                    if (isFn) {
                        return Theme.isLight ? Qt.rgba(0, 0, 0, 0.08) : Qt.rgba(1, 1, 1, 0.07);
                    }
                    return Theme.isLight ? Qt.rgba(1, 1, 1, 0.85) : Qt.rgba(1, 1, 1, 0.12);
                }

                Behavior on color {
                    ColorAnimation { duration: Theme.scaledDuration(95); easing.type: Easing.OutCubic }
                }
                Behavior on scale {
                    NumberAnimation { duration: Theme.scaledDuration(70); easing.type: Easing.OutQuad }
                }

                Text {
                    anchors.centerIn: parent
                    text: oskWindow.keyLabel(keyCap.modelData)
                    color: (keyCap.isModActive || keyCap.isAccentEnter) ? "#FFFFFF" : Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: keyCap.isFn ? 12 : 14
                    font.weight: (keyCap.isModActive || keyCap.isAccentEnter) ? Font.DemiBold : Font.Medium
                    textFormat: Text.PlainText
                }

                MouseArea {
                    id: keyArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: oskWindow.sendKey(keyCap.modelData.k, !!keyCap.modelData.mod)
                }
            }
        }
    }

    Rectangle {
        id: oskDeck
        anchors.centerIn: parent
        width: oskWindow.deckWidth
        height: oskWindow.deckHeight
        radius: 22
        color: Theme.shadeBg
        border.width: 1
        border.color: Theme.shadeBorder
        clip: true
        antialiasing: true

        opacity: oskWindow.openProgress
        scale: 0.96 + 0.04 * oskWindow.openProgress
        transformOrigin: Item.Bottom
        transform: Translate {
            y: Math.round(28 * (1.0 - oskWindow.openProgress))
        }

        onXChanged: oskMask.changed()
        onYChanged: oskMask.changed()
        onWidthChanged: oskMask.changed()
        onHeightChanged: oskMask.changed()

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 10
            spacing: 6

            // Compact top bar: EN/GR switcher + optional uinput permission hint + Hide pill
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 26
                spacing: 8

                // EN / GR segmented pill
                Rectangle {
                    Layout.preferredWidth: 74
                    Layout.preferredHeight: 24
                    radius: 12
                    color: Qt.rgba(1, 1, 1, Theme.isLight ? 0.08 : 0.09)
                    antialiasing: true

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 2
                        spacing: 2

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: 10
                            color: !oskWindow.isGreek ? Theme.toggleActiveBlue : "transparent"

                            Text {
                                anchors.centerIn: parent
                                text: "EN"
                                color: !oskWindow.isGreek ? "#FFFFFF" : Theme.textMuted
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                                textFormat: Text.PlainText
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: TabletService.setOskLayout("en")
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: 10
                            color: oskWindow.isGreek ? Theme.toggleActiveBlue : "transparent"

                            Text {
                                anchors.centerIn: parent
                                text: "GR"
                                color: oskWindow.isGreek ? "#FFFFFF" : Theme.textMuted
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                                textFormat: Text.PlainText
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: TabletService.setOskLayout("gr")
                            }
                        }
                    }
                }

                Text {
                    visible: !TabletService.uinputWritable
                    Layout.fillWidth: true
                    text: "Key injection needs /dev/uinput access (run --install-system & reboot)"
                    color: Theme.amber
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }

                Item {
                    visible: TabletService.uinputWritable
                    Layout.fillWidth: true
                }

                // Dismiss keyboard capsule
                Rectangle {
                    Layout.preferredWidth: hideLabel.implicitWidth + 18
                    Layout.preferredHeight: 24
                    radius: 12
                    color: hideArea.pressed
                        ? Qt.rgba(1, 1, 1, 0.22)
                        : (hideArea.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.10))
                    antialiasing: true

                    Text {
                        id: hideLabel
                        anchors.centerIn: parent
                        text: "Hide"
                        color: Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.weight: Font.Medium
                        textFormat: Text.PlainText
                    }

                    MouseArea {
                        id: hideArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: TabletService.hideOsk()
                    }
                }
            }

            KeyRowStrip { keysModel: oskWindow.row0 }
            KeyRowStrip { keysModel: oskWindow.row1 }
            KeyRowStrip { keysModel: oskWindow.row2 }
            KeyRowStrip { keysModel: oskWindow.row3 }
            KeyRowStrip { keysModel: oskWindow.row4 }
        }
    }
}
