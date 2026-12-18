import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../../core"
import "../../components"
import "../../services"
import "../components"

ColumnLayout {
    id: page

    property Item overlayHost: null

    Layout.fillWidth: true
    spacing: 20

    readonly property string scriptPath: Qt.resolvedUrl("../../scripts/input_manager.py")
        .toString()
        .replace(/^file:\/\//, "")

    property bool loaded: false
    property bool busy: false
    property bool _pendingApply: false
    property string lastError: ""

    // Detected hardware & live XKB readout
    property bool hasTouchpad: false
    property var touchpads: []
    property var mice: []
    property string activeLayout: ""
    property string activeKeymap: ""

    // Trackpad config
    property bool naturalScroll: true
    property bool tapToClick: true
    property bool disableWhileTyping: true
    property real touchpadSensitivity: 0.0
    property real touchpadScrollFactor: 1.0
    property bool swipe3FingerWorkspace: false

    // Mouse & Pointer config
    property real mouseSensitivity: 0.0
    property string accelProfile: "flat"
    property bool leftHanded: false
    property bool middleClickPaste: false

    // Keyboard config
    property string kbLayout: "us,gr"
    property string kbSwitchShortcut: "grp:alt_shift_toggle"
    property string capsLockBehavior: "default"
    property int repeatRate: 25
    property int repeatDelay: 600
    property bool numlockByDefault: false

    readonly property var kbLayoutPresets: [
        { value: "us",    label: "English (US) · us" },
        { value: "us,gr", label: "US + Greek · us,gr" },
        { value: "de",    label: "German · de" },
        { value: "fr",    label: "French · fr" },
        { value: "es",    label: "Spanish · es" },
        { value: "gb",    label: "English (UK) · gb" },
        { value: "it",    label: "Italian · it" },
        { value: "us,de", label: "US + German · us,de" }
    ]

    readonly property var kbShortcutOptions: [
        { value: "grp:alt_shift_toggle",  label: "Alt + Shift" },
        { value: "grp:ctrl_space_toggle", label: "Ctrl + Space" },
        { value: "grp:ctrl_shift_toggle", label: "Ctrl + Shift" },
        { value: "grp:alt_space_toggle",  label: "Alt + Space" },
        { value: "grp:shifts_toggle",     label: "Both Shifts" },
        { value: "grp:alt_caps_toggle",   label: "Alt + Caps Lock" },
        { value: "",                      label: "None" }
    ]

    readonly property var accelOptions: [
        { value: "adaptive", label: "Adaptive" },
        { value: "flat",     label: "Flat" }
    ]

    readonly property var capsLockOptions: [
        { value: "default",  label: "Default" },
        { value: "escape",   label: "Escape" },
        { value: "ctrl",     label: "Ctrl" },
        { value: "swap_esc", label: "Swap Esc" }
    ]

    function snapFloat(rawVal, step, minVal, maxVal, decimals) {
        const clamped = Math.max(minVal, Math.min(maxVal, Number(rawVal) || 0));
        const snapped = Math.round(clamped / step) * step;
        const factor = Math.pow(10, decimals);
        const rounded = Math.round(Math.max(minVal, Math.min(maxVal, snapped)) * factor) / factor;
        return Object.is(rounded, -0) ? 0.0 : rounded;
    }

    function formatSignedFloat(val) {
        const n = Number(val) || 0;
        const clean = Math.abs(n) < 0.005 ? 0.0 : n;
        return (clean > 0 ? "+" : "") + clean.toFixed(2);
    }

    function buildPayload() {
        return {
            naturalScroll: page.naturalScroll,
            tapToClick: page.tapToClick,
            disableWhileTyping: page.disableWhileTyping,
            touchpadSensitivity: page.touchpadSensitivity,
            touchpadScrollFactor: page.touchpadScrollFactor,
            swipe3FingerWorkspace: page.swipe3FingerWorkspace,
            mouseSensitivity: page.mouseSensitivity,
            accelProfile: page.accelProfile,
            leftHanded: page.leftHanded,
            middleClickPaste: page.middleClickPaste,
            kbLayout: page.kbLayout,
            kbSwitchShortcut: page.kbSwitchShortcut,
            capsLockBehavior: page.capsLockBehavior,
            repeatRate: page.repeatRate,
            repeatDelay: page.repeatDelay,
            numlockByDefault: page.numlockByDefault
        };
    }

    function applyConfigDict(cfg) {
        if (!cfg || typeof cfg !== "object") {
            return;
        }
        if (cfg.naturalScroll !== undefined) page.naturalScroll = !!cfg.naturalScroll;
        if (cfg.tapToClick !== undefined) page.tapToClick = !!cfg.tapToClick;
        if (cfg.disableWhileTyping !== undefined) page.disableWhileTyping = !!cfg.disableWhileTyping;
        if (cfg.touchpadSensitivity !== undefined && !tpSpeedSlider.dragging) {
            page.touchpadSensitivity = page.snapFloat(cfg.touchpadSensitivity, 0.05, -1.0, 1.0, 2);
        }
        if (cfg.touchpadScrollFactor !== undefined && !tpScrollSlider.dragging) {
            page.touchpadScrollFactor = page.snapFloat(cfg.touchpadScrollFactor, 0.1, 0.3, 2.0, 1);
        }
        if (cfg.swipe3FingerWorkspace !== undefined) page.swipe3FingerWorkspace = !!cfg.swipe3FingerWorkspace;
        if (cfg.mouseSensitivity !== undefined && !mouseSpeedSlider.dragging) {
            page.mouseSensitivity = page.snapFloat(cfg.mouseSensitivity, 0.05, -1.0, 1.0, 2);
        }
        if (cfg.accelProfile !== undefined) page.accelProfile = String(cfg.accelProfile);
        if (cfg.leftHanded !== undefined) page.leftHanded = !!cfg.leftHanded;
        if (cfg.middleClickPaste !== undefined) page.middleClickPaste = !!cfg.middleClickPaste;
        if (cfg.kbLayout !== undefined) {
            page.kbLayout = String(cfg.kbLayout);
            if (!customLayoutInput.activeFocus) {
                customLayoutInput.text = page.kbLayout;
            }
        }
        if (cfg.kbSwitchShortcut !== undefined) page.kbSwitchShortcut = String(cfg.kbSwitchShortcut);
        if (cfg.capsLockBehavior !== undefined) page.capsLockBehavior = String(cfg.capsLockBehavior);
        if (cfg.repeatRate !== undefined && !repeatRateSlider.dragging) {
            page.repeatRate = Math.max(15, Math.min(60, Math.round(Number(cfg.repeatRate) || 25)));
        }
        if (cfg.repeatDelay !== undefined && !repeatDelaySlider.dragging) {
            page.repeatDelay = Math.max(150, Math.min(600, Math.round(Number(cfg.repeatDelay) || 600)));
        }
        if (cfg.numlockByDefault !== undefined) page.numlockByDefault = !!cfg.numlockByDefault;
    }

    function _ingestResponse(rawText, syncConfig) {
        const txt = String(rawText || "").trim();
        if (!txt) {
            return;
        }
        try {
            const data = JSON.parse(txt);
            if (!data || data.ok === false) {
                page.lastError = (data && data.error) ? String(data.error) : "Input manager returned an error";
                return;
            }
            page.lastError = "";
            if (data.hasTouchpad !== undefined) page.hasTouchpad = !!data.hasTouchpad;
            if (Array.isArray(data.touchpads)) page.touchpads = data.touchpads;
            if (Array.isArray(data.mice)) page.mice = data.mice;
            if (data.activeLayout !== undefined) page.activeLayout = String(data.activeLayout);
            if (data.activeKeymap !== undefined) page.activeKeymap = String(data.activeKeymap);
            if (syncConfig && data.config) {
                page.applyConfigDict(data.config);
            }
            page.loaded = true;
        } catch (e) {
            page.lastError = "Failed to parse input status response";
        }
    }

    function refreshStatus() {
        if (statusProc.running) {
            return;
        }
        statusProc.command = ["python3", page.scriptPath, "status"];
        statusProc.running = true;
    }

    function scheduleApply() {
        applyDebounceTimer.restart();
    }

    function applyNow() {
        applyDebounceTimer.stop();
        _runApply();
    }

    function _runApply() {
        if (applyProc.running) {
            page._pendingApply = true;
            return;
        }
        page._pendingApply = false;
        page.busy = true;
        applyProc.command = ["python3", page.scriptPath, "apply", JSON.stringify(page.buildPayload())];
        applyProc.running = true;
    }

    function commitCustomLayout() {
        const cleaned = String(customLayoutInput.text || "")
            .split(",")
            .map(s => s.trim())
            .filter(s => s.length > 0)
            .join(",");
        if (cleaned.length === 0) {
            customLayoutInput.text = page.kbLayout;
            return;
        }
        page.kbLayout = cleaned;
        customLayoutInput.text = cleaned;
        page.applyNow();
    }

    Timer {
        id: applyDebounceTimer
        interval: 180
        repeat: false
        onTriggered: page._runApply()
    }

    Process {
        id: statusProc

        stdout: StdioCollector {
            id: statusStdout
            onStreamFinished: page._ingestResponse(statusStdout.text, true)
        }

        stderr: StdioCollector {
            id: statusStderr
        }

        onExited: (exitCode, exitStatus) => {
            if (exitCode !== 0 && page.lastError.length === 0) {
                const err = String(statusStderr.text || "").trim();
                page.lastError = err.length > 0 ? err : ("Input status exited with code " + exitCode);
            }
        }
    }

    Process {
        id: applyProc

        stdout: StdioCollector {
            id: applyStdout
            onStreamFinished: {
                const shouldSync = !applyDebounceTimer.running && !page._pendingApply;
                page._ingestResponse(applyStdout.text, shouldSync);
            }
        }

        stderr: StdioCollector {
            id: applyStderr
        }

        onExited: (exitCode, exitStatus) => {
            page.busy = false;
            if (exitCode !== 0 && page.lastError.length === 0) {
                const err = String(applyStderr.text || "").trim();
                page.lastError = err.length > 0 ? err : ("Input apply exited with code " + exitCode);
            }
            if (page._pendingApply) {
                page._pendingApply = false;
                page._runApply();
            }
        }
    }

    Component.onCompleted: {
        page.refreshStatus();
    }

    Component.onDestruction: {
        applyDebounceTimer.stop();
        statusProc.running = false;
        applyProc.running = false;
    }

    // Error banner (only shown when backend reports an issue)
    Rectangle {
        visible: page.lastError.length > 0
        Layout.fillWidth: true
        implicitHeight: errText.implicitHeight + 16
        radius: 10
        color: Theme.accentSurface(Theme.critical, 0.16)
        border.width: 1
        border.color: Theme.accentSurface(Theme.critical, 0.35)
        antialiasing: true

        Text {
            id: errText
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.margins: 12
            text: page.lastError
            color: Theme.critical
            font.family: Theme.fontFamily
            font.pixelSize: 11
            font.weight: Font.Medium
            wrapMode: Text.WordWrap
            textFormat: Text.PlainText
        }
    }

    // =========================================================================
    // 1. TRACKPAD CARD
    // =========================================================================
    SettingsGroup {
        title: "Trackpad"
        opacity: page.hasTouchpad ? 1.0 : 0.45
        enabled: page.hasTouchpad
        footerText: !page.hasTouchpad ? "No touchpad detected on this device." : ""

        Behavior on opacity {
            NumberAnimation { duration: Theme.scaledDuration(160); easing.type: Easing.OutCubic }
        }

        SettingsRow {
            title: "Natural Scroll"
            subtitle: "Content tracks finger movement"
            settingKey: "input-natural-scroll"

            SettingsToggle {
                checked: page.naturalScroll
                onToggled: val => {
                    page.naturalScroll = val;
                    page.applyNow();
                }
            }
        }

        SettingsRow {
            title: "Tap-to-Click"
            subtitle: "Tap the touchpad to click"
            settingKey: "input-tap-to-click"

            SettingsToggle {
                checked: page.tapToClick
                onToggled: val => {
                    page.tapToClick = val;
                    page.applyNow();
                }
            }
        }

        SettingsRow {
            title: "Disable While Typing"
            subtitle: "Ignore accidental palm brushes while typing"
            settingKey: "input-dwt"

            SettingsToggle {
                checked: page.disableWhileTyping
                onToggled: val => {
                    page.disableWhileTyping = val;
                    page.applyNow();
                }
            }
        }

        SettingsRow {
            title: "Trackpad Speed"
            subtitle: "Tracking sensitivity for the built-in touchpad"
            valueText: page.formatSignedFloat(page.touchpadSensitivity)
            settingKey: "input-touchpad-speed"

            ReticleSlider {
                id: tpSpeedSlider
                Layout.preferredWidth: 180
                Layout.preferredHeight: 22
                accentColor: Theme.toggleActiveBlue
                stepSize: 0.05 / 2.0
                value: Math.max(0.0, Math.min(1.0, (page.touchpadSensitivity + 1.0) / 2.0))
                onMoved: v => {
                    page.touchpadSensitivity = page.snapFloat(-1.0 + v * 2.0, 0.05, -1.0, 1.0, 2);
                    page.scheduleApply();
                }
            }
        }

        SettingsRow {
            title: "Scroll Factor"
            subtitle: "Two-finger scroll distance multiplier"
            valueText: page.touchpadScrollFactor.toFixed(1) + "×"
            settingKey: "input-scroll-factor"

            ReticleSlider {
                id: tpScrollSlider
                Layout.preferredWidth: 180
                Layout.preferredHeight: 22
                accentColor: Theme.toggleActiveBlue
                stepSize: 0.1 / 1.7
                value: Math.max(0.0, Math.min(1.0, (page.touchpadScrollFactor - 0.3) / 1.7))
                onMoved: v => {
                    page.touchpadScrollFactor = page.snapFloat(0.3 + v * 1.7, 0.1, 0.3, 2.0, 1);
                    page.scheduleApply();
                }
            }
        }

        SettingsRow {
            title: "3-Finger Workspace Swipe"
            subtitle: "Swipe horizontally with three fingers to switch workspaces"
            settingKey: "input-swipe"

            SettingsToggle {
                checked: page.swipe3FingerWorkspace
                onToggled: val => {
                    page.swipe3FingerWorkspace = val;
                    page.applyNow();
                }
            }
        }
    }

    // =========================================================================
    // 2. MOUSE & POINTER CARD
    // =========================================================================
    SettingsGroup {
        title: "Mouse & Pointer"

        SettingsRow {
            title: "Pointer Sensitivity"
            subtitle: "Global pointer speed applied to connected mice"
            valueText: page.formatSignedFloat(page.mouseSensitivity)
            settingKey: "input-mouse-speed"

            ReticleSlider {
                id: mouseSpeedSlider
                Layout.preferredWidth: 180
                Layout.preferredHeight: 22
                accentColor: Theme.toggleActiveBlue
                stepSize: 0.05 / 2.0
                value: Math.max(0.0, Math.min(1.0, (page.mouseSensitivity + 1.0) / 2.0))
                onMoved: v => {
                    page.mouseSensitivity = page.snapFloat(-1.0 + v * 2.0, 0.05, -1.0, 1.0, 2);
                    page.scheduleApply();
                }
            }
        }

        SettingsRow {
            title: "Acceleration Profile"
            subtitle: page.accelProfile === "flat"
                ? "Raw 1:1 pointer movement without velocity scaling"
                : "Pointer speed increases with faster hand movement"
            settingKey: "input-accel"

            SettingsSegmentedControl {
                options: page.accelOptions
                currentValue: page.accelProfile
                segmentMinWidth: 74
                onSelected: val => {
                    page.accelProfile = val;
                    page.applyNow();
                }
            }
        }

        SettingsRow {
            title: "Left-Handed Buttons"
            subtitle: "Swap primary and secondary mouse buttons"
            settingKey: "input-left-handed"

            SettingsToggle {
                checked: page.leftHanded
                onToggled: val => {
                    page.leftHanded = val;
                    page.applyNow();
                }
            }
        }

        SettingsRow {
            title: "Middle-Click Paste"
            subtitle: "Paste primary selection when clicking the middle button"
            settingKey: "input-middle-paste"

            SettingsToggle {
                checked: page.middleClickPaste
                onToggled: val => {
                    page.middleClickPaste = val;
                    page.applyNow();
                }
            }
        }
    }

    // =========================================================================
    // 3. KEYBOARD CARD
    // =========================================================================
    SettingsGroup {
        title: "Keyboard"

        // Keyboard Layout(s): Preset Dropdown + Custom Comma-Separated Input + Apply
        Item {
            id: kbLayoutRow
            property string settingKey: "input-kb-layout"
            property bool isLastInGroup: false
            readonly property bool isHighlighted: SettingsService.highlightedSettingKey === settingKey
            property real highlightAlpha: 0.0

            Layout.fillWidth: true
            implicitHeight: kbLayoutCol.implicitHeight + 22

            onIsHighlightedChanged: {
                if (isHighlighted) {
                    kbHighlightAnim.restart();
                }
            }

            Component.onCompleted: {
                if (isHighlighted) {
                    kbHighlightAnim.restart();
                }
            }

            SequentialAnimation {
                id: kbHighlightAnim
                NumberAnimation { target: kbLayoutRow; property: "highlightAlpha"; from: 0.0; to: 0.24; duration: 200; easing.type: Easing.OutCubic }
                PauseAnimation { duration: 480 }
                NumberAnimation { target: kbLayoutRow; property: "highlightAlpha"; to: 0.08; duration: 380; easing.type: Easing.InOutQuad }
                NumberAnimation { target: kbLayoutRow; property: "highlightAlpha"; to: 0.20; duration: 260; easing.type: Easing.OutCubic }
                PauseAnimation { duration: 360 }
                NumberAnimation { target: kbLayoutRow; property: "highlightAlpha"; to: 0.0; duration: 500; easing.type: Easing.OutCubic }
            }

            Rectangle {
                anchors.fill: parent
                anchors.margins: 2
                radius: 10
                visible: kbLayoutRow.highlightAlpha > 0.002
                color: Theme.accentSurface(Theme.toggleActiveBlue, kbLayoutRow.highlightAlpha)
                antialiasing: true
            }

            ColumnLayout {
                id: kbLayoutCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Text {
                            Layout.fillWidth: true
                            text: "Keyboard Layout(s)"
                            color: Qt.rgba(1, 1, 1, 0.94)
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            font.weight: Font.Medium
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                        }

                        Text {
                            Layout.fillWidth: true
                            text: page.activeKeymap.length > 0
                                ? ("Active keymap: " + page.activeKeymap + " (" + (page.activeLayout.length > 0 ? page.activeLayout : page.kbLayout) + ")")
                                : ("Configured layouts: " + page.kbLayout)
                            color: Qt.rgba(1, 1, 1, 0.48)
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            font.weight: Font.Normal
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                        }
                    }

                    SettingsDropdown {
                        overlayHost: page.overlayHost
                        options: page.kbLayoutPresets
                        currentValue: page.kbLayout
                        placeholder: page.kbLayout.length > 0 ? page.kbLayout : "Custom"
                        buttonWidth: 196
                        onActivated: val => {
                            page.kbLayout = val;
                            customLayoutInput.text = val;
                            page.applyNow();
                        }
                    }
                }

                // Compact custom comma-separated layout pill + Apply button
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: "Custom:"
                        color: Qt.rgba(1, 1, 1, 0.48)
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        textFormat: Text.PlainText
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 28
                        radius: 8
                        color: Qt.rgba(1, 1, 1, 0.06)
                        border.width: 1
                        border.color: customLayoutInput.activeFocus
                            ? Theme.accentSurface(Theme.toggleActiveBlue, 0.72)
                            : Qt.rgba(1, 1, 1, 0.10)
                        antialiasing: true

                        Item {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: customLayoutInput.text.length === 0
                                text: "Comma-separated XKB layouts (e.g. us,gr,de)"
                                color: Qt.rgba(1, 1, 1, 0.34)
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                            }

                            TextInput {
                                id: customLayoutInput
                                anchors.fill: parent
                                verticalAlignment: TextInput.AlignVCenter
                                color: "#FFFFFF"
                                selectionColor: Theme.accentSurface(Theme.toggleActiveBlue, 0.40)
                                selectedTextColor: "#FFFFFF"
                                font.family: Theme.monoFontFamily
                                font.pixelSize: 12
                                clip: true
                                text: page.kbLayout
                                onAccepted: page.commitCustomLayout()
                            }
                        }
                    }

                    SettingsPillButton {
                        label: "Apply"
                        primary: customLayoutInput.text.trim() !== page.kbLayout && customLayoutInput.text.trim().length > 0
                        onTriggered: page.commitCustomLayout()
                    }
                }
            }

            Rectangle {
                visible: !kbLayoutRow.isLastInGroup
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
            title: "Layout Switch Shortcut"
            subtitle: "Super + Space is reserved for App Launcher"
            settingKey: "input-kb-shortcut"

            SettingsDropdown {
                overlayHost: page.overlayHost
                options: page.kbShortcutOptions
                currentValue: page.kbSwitchShortcut
                placeholder: "Alt + Shift"
                buttonWidth: 196
                onActivated: val => {
                    page.kbSwitchShortcut = val;
                    page.applyNow();
                }
            }
        }

        SettingsRow {
            title: "Caps Lock Behavior"
            subtitle: "Remap the physical Caps Lock key"
            settingKey: "input-capslock"

            SettingsSegmentedControl {
                options: page.capsLockOptions
                currentValue: page.capsLockBehavior
                segmentMinWidth: 64
                onSelected: val => {
                    page.capsLockBehavior = val;
                    page.applyNow();
                }
            }
        }

        SettingsRow {
            title: "Repeat Rate"
            subtitle: "Characters repeated per second when a key is held"
            valueText: page.repeatRate + " /s"
            settingKey: "input-repeat-rate"

            ReticleSlider {
                id: repeatRateSlider
                Layout.preferredWidth: 180
                Layout.preferredHeight: 22
                accentColor: Theme.toggleActiveBlue
                stepSize: 1.0 / 45.0
                value: Math.max(0.0, Math.min(1.0, (page.repeatRate - 15) / 45.0))
                onMoved: v => {
                    page.repeatRate = Math.max(15, Math.min(60, Math.round(15 + v * 45)));
                    page.scheduleApply();
                }
            }
        }

        SettingsRow {
            title: "Repeat Delay"
            subtitle: "Wait time before a held key begins repeating"
            valueText: page.repeatDelay + " ms"
            settingKey: "input-repeat-delay"

            ReticleSlider {
                id: repeatDelaySlider
                Layout.preferredWidth: 180
                Layout.preferredHeight: 22
                accentColor: Theme.toggleActiveBlue
                stepSize: 25.0 / 450.0
                value: Math.max(0.0, Math.min(1.0, (page.repeatDelay - 150) / 450.0))
                onMoved: v => {
                    const snapped = Math.round((150 + v * 450) / 25) * 25;
                    page.repeatDelay = Math.max(150, Math.min(600, snapped));
                    page.scheduleApply();
                }
            }
        }

        SettingsRow {
            title: "NumLock on Startup"
            subtitle: "Enable NumLock automatically when Hyprland starts"
            settingKey: "input-numlock"

            SettingsToggle {
                checked: page.numlockByDefault
                onToggled: val => {
                    page.numlockByDefault = val;
                    page.applyNow();
                }
            }
        }
    }
}
