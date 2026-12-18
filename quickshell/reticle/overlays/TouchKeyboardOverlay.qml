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

    property real cardX: 0
    property real cardY: 0
    property bool _posInitialized: false

    readonly property bool wantVisible: TabletService.oskVisible
        && TabletService.wvkbdBin.length === 0
        && !ShellState.screenLocked

    readonly property int screenW: (screen && screen.width > 0) ? screen.width : (width > 100 ? width : 1920)
    readonly property int screenH: (screen && screen.height > 0) ? screen.height : (height > 100 ? height : 1080)
    readonly property int deckWidth: Math.min(Math.max(540, screenW - 24), 920)
    readonly property int deckHeight: 288
    readonly property int sideSafeMargin: 12
    readonly property int topSafeMargin: 54
    readonly property int bottomSafeMargin: TabletService.homePillVisible ? 36 : 12
    readonly property int minCardX: sideSafeMargin
    readonly property int maxCardX: Math.max(sideSafeMargin, screenW - deckWidth - sideSafeMargin)
    readonly property int minCardY: topSafeMargin
    readonly property int maxCardY: Math.max(topSafeMargin, screenH - deckHeight - bottomSafeMargin)

    readonly property bool isGreek: TabletService.oskLayout === "gr"
    readonly property bool shifted: shiftOnce || capsActive

    readonly property string uinputScriptPath: decodeURIComponent(
        Qt.resolvedUrl("../scripts/osk_uinput.py").toString().replace(/^file:\/\//, "")
    )
    readonly property string oskRectPath: TabletService.runtimeDirPath + "/reticle-osk-rect.json"

    visible: wantVisible || slideAnim.running || openProgress > 0.001
    color: "transparent"

    anchors.top: true
    anchors.bottom: true
    anchors.left: true
    anchors.right: true

    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "reticle-touch-osk"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    mask: Region {
        id: oskMask
        item: keyboardContainer
    }

    function clampX(rawX) {
        return Math.round(Math.max(minCardX, Math.min(maxCardX, rawX)));
    }

    function clampY(rawY) {
        return Math.round(Math.max(minCardY, Math.min(maxCardY, rawY)));
    }

    function applyStoredOrDefaultPosition() {
        const fx = SettingsService.oskPosX;
        const fy = SettingsService.oskPosY;
        if (fx >= 0.0 && fx <= 1.0 && fy >= 0.0 && fy <= 1.0) {
            cardX = clampX(minCardX + fx * Math.max(0, maxCardX - minCardX));
            cardY = clampY(minCardY + fy * Math.max(0, maxCardY - minCardY));
        } else {
            cardX = clampX(Math.round((screenW - deckWidth) * 0.5));
            cardY = clampY(maxCardY);
        }
        _posInitialized = true;
        Qt.callLater(() => oskMask.changed());
    }

    function persistCurrentPosition() {
        const spanX = Math.max(1, maxCardX - minCardX);
        const spanY = Math.max(1, maxCardY - minCardY);
        const fx = (maxCardX > minCardX) ? ((cardX - minCardX) / spanX) : 0.5;
        const fy = (maxCardY > minCardY) ? ((cardY - minCardY) / spanY) : 1.0;
        SettingsService.setOskPosition(fx, fy);
    }

    function _publishOskRect(isVis) {
        const payload = JSON.stringify({
            visible: !!isVis,
            x: Math.round(keyboardContainer.x),
            y: Math.round(keyboardContainer.y),
            width: Math.round(keyboardContainer.width),
            height: Math.round(keyboardContainer.height),
            screenW: screenW,
            screenH: screenH
        });
        Quickshell.execDetached([
            "sh", "-c",
            "tmp=\"$2.tmp\"; printf '%s\\n' \"$1\" > \"$tmp\" && mv -f \"$tmp\" \"$2\"",
            "_",
            payload,
            oskRectPath
        ]);
    }

    NumberAnimation {
        id: slideAnim
        target: oskWindow
        property: "openProgress"
    }

    function _syncOpenState() {
        slideAnim.stop();
        if (wantVisible) {
            applyStoredOrDefaultPosition();
            _publishOskRect(true);
            slideAnim.to = 1.0;
            slideAnim.duration = Theme.scaledDuration(220);
            slideAnim.easing.type = Easing.OutExpo;
            slideAnim.start();
        } else {
            _publishOskRect(false);
            slideAnim.to = 0.0;
            slideAnim.duration = Theme.scaledDuration(130);
            slideAnim.easing.type = Easing.InCubic;
            slideAnim.start();
        }
    }

    onWantVisibleChanged: _syncOpenState()
    onScreenWChanged: {
        if (_posInitialized) {
            applyStoredOrDefaultPosition();
            if (wantVisible) _publishOskRect(true);
        }
    }
    onScreenHChanged: {
        if (_posInitialized) {
            applyStoredOrDefaultPosition();
            if (wantVisible) _publishOskRect(true);
        }
    }
    onBottomSafeMarginChanged: {
        if (_posInitialized) {
            applyStoredOrDefaultPosition();
            if (wantVisible) _publishOskRect(true);
        }
    }

    Connections {
        target: TabletService
        function onTransformChanged() {
            SettingsService.resetOskPosition();
            oskWindow.applyStoredOrDefaultPosition();
            if (oskWindow.wantVisible) {
                oskWindow._publishOskRect(true);
            }
        }
    }

    Component.onCompleted: {
        TabletService.oskWindowRef = oskWindow;
        applyStoredOrDefaultPosition();
        if (wantVisible) {
            openProgress = 1.0;
            _publishOskRect(true);
        } else {
            _publishOskRect(false);
        }
    }

    Component.onDestruction: {
        if (TabletService.oskWindowRef === oskWindow) {
            TabletService.oskWindowRef = null;
        }
        uinputProc.running = false;
        _publishOskRect(false);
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
        id: keyboardContainer
        x: oskWindow.cardX
        y: oskWindow.cardY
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
        onVisibleChanged: oskMask.changed()

        // Subtle inner top specular hairline for crisp Apple glass separation
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.leftMargin: 22
            anchors.rightMargin: 22
            height: 1
            color: Theme.isLight ? Qt.rgba(1, 1, 1, 0.55) : Qt.rgba(1, 1, 1, 0.08)
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 10
            spacing: 6

            // Compact top bar: EN/GR switcher + centered finger drag grab bar + generous Hide pill
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 36
                spacing: 8

                // EN / GR segmented pill (left, isolated z-layer)
                Rectangle {
                    z: 10
                    Layout.preferredWidth: 80
                    Layout.preferredHeight: 30
                    Layout.alignment: Qt.AlignVCenter
                    radius: 15
                    color: Theme.isLight ? Qt.rgba(0, 0, 0, 0.07) : Qt.rgba(1, 1, 1, 0.09)
                    antialiasing: true

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 3
                        spacing: 2

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: 12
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

                            HoverHandler {
                                cursorShape: Qt.PointingHandCursor
                            }

                            TapHandler {
                                acceptedDevices: PointerDevice.AllDevices
                                gesturePolicy: TapHandler.ReleaseWithinBounds
                                onTapped: TabletService.setOskLayout("en")
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: 12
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

                            HoverHandler {
                                cursorShape: Qt.PointingHandCursor
                            }

                            TapHandler {
                                acceptedDevices: PointerDevice.AllDevices
                                gesturePolicy: TapHandler.ReleaseWithinBounds
                                onTapped: TabletService.setOskLayout("gr")
                            }
                        }
                    }
                }

                // Centered finger drag-to-reposition grab bar (strictly between EN/GR and Hide)
                Item {
                    id: grabBarArea
                    z: 5
                    Layout.fillWidth: true
                    Layout.preferredHeight: 36

                    Rectangle {
                        id: grabPill
                        anchors.centerIn: parent
                        width: oskDrag.active ? 56 : 44
                        height: 5
                        radius: 2.5
                        color: oskDrag.active
                            ? Theme.toggleActiveBlue
                            : (grabHover.hovered
                                ? (Theme.isLight ? Qt.rgba(0, 0, 0, 0.36) : Qt.rgba(1, 1, 1, 0.42))
                                : (Theme.isLight ? Qt.rgba(0, 0, 0, 0.22) : Qt.rgba(1, 1, 1, 0.24)))
                        antialiasing: true

                        Behavior on width {
                            NumberAnimation { duration: Theme.scaledDuration(130); easing.type: Easing.OutCubic }
                        }
                        Behavior on color {
                            ColorAnimation { duration: Theme.scaledDuration(130); easing.type: Easing.OutCubic }
                        }
                    }

                    Text {
                        visible: !TabletService.uinputWritable
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 1
                        width: Math.min(parent.width, implicitWidth)
                        horizontalAlignment: Text.AlignHCenter
                        text: "Needs /dev/uinput access (--install-system & reboot)"
                        color: Theme.amber
                        font.family: Theme.fontFamily
                        font.pixelSize: 9
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }

                    HoverHandler {
                        id: grabHover
                        cursorShape: oskDrag.active ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                    }

                    TapHandler {
                        acceptedDevices: PointerDevice.AllDevices
                        onDoubleTapped: {
                            SettingsService.resetOskPosition();
                            oskWindow.applyStoredOrDefaultPosition();
                            if (oskWindow.wantVisible) {
                                oskWindow._publishOskRect(true);
                            }
                        }
                    }

                    DragHandler {
                        id: oskDrag
                        target: null
                        acceptedDevices: PointerDevice.AllDevices
                        dragThreshold: 4

                        property real startCardX: 0
                        property real startCardY: 0

                        onActiveChanged: {
                            if (active) {
                                startCardX = oskWindow.cardX;
                                startCardY = oskWindow.cardY;
                            } else {
                                oskWindow.persistCurrentPosition();
                                if (oskWindow.wantVisible) {
                                    oskWindow._publishOskRect(true);
                                }
                            }
                        }

                        onCentroidChanged: {
                            if (!active) {
                                return;
                            }
                            const dx = centroid.scenePosition.x - centroid.scenePressPosition.x;
                            const dy = centroid.scenePosition.y - centroid.scenePressPosition.y;
                            oskWindow.cardX = oskWindow.clampX(startCardX + dx);
                            oskWindow.cardY = oskWindow.clampY(startCardY + dy);
                            oskMask.changed();
                        }
                    }
                }

                // Dismiss keyboard capsule (top-level z-order, >=58x36 touch hit target)
                Rectangle {
                    id: hideBtn
                    z: 20
                    Layout.preferredWidth: Math.max(58, hideLabel.implicitWidth + 24)
                    Layout.preferredHeight: 36
                    Layout.alignment: Qt.AlignVCenter
                    radius: 18
                    scale: hideTap.pressed ? 0.94 : 1.0
                    color: hideTap.pressed
                        ? (Theme.isLight ? Qt.rgba(0, 0, 0, 0.18) : Qt.rgba(1, 1, 1, 0.24))
                        : (hideHover.hovered
                            ? (Theme.isLight ? Qt.rgba(0, 0, 0, 0.13) : Qt.rgba(1, 1, 1, 0.18))
                            : (Theme.isLight ? Qt.rgba(0, 0, 0, 0.08) : Qt.rgba(1, 1, 1, 0.12)))
                    antialiasing: true

                    Behavior on color {
                        ColorAnimation { duration: Theme.scaledDuration(110); easing.type: Easing.OutCubic }
                    }
                    Behavior on scale {
                        NumberAnimation { duration: Theme.scaledDuration(70); easing.type: Easing.OutCubic }
                    }

                    Text {
                        id: hideLabel
                        anchors.centerIn: parent
                        text: "Hide"
                        color: Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        textFormat: Text.PlainText
                    }

                    HoverHandler {
                        id: hideHover
                        cursorShape: Qt.PointingHandCursor
                    }

                    TapHandler {
                        id: hideTap
                        acceptedButtons: Qt.LeftButton
                        acceptedDevices: PointerDevice.AllDevices
                        gesturePolicy: TapHandler.ReleaseWithinBounds
                        onTapped: TabletService.hideOsk(true)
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
