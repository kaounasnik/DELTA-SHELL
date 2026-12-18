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

    // Live diagnostic & calibration state (only active while this page is visible)
    property bool diagProximity: false
    property bool diagTip: false
    property bool diagEraser: false
    property bool diagBtnLower: false
    property bool diagBtnUpper: false
    property string diagLowerRawCode: "BTN_TOOL_RUBBER"
    property string diagUpperRawCode: "BTN_STYLUS"
    property int diagLastKeyCode: 0
    property string diagLastKeyName: ""
    property string calibratingTarget: ""
    property int diagPressure: 0
    property bool diagEvdevAvailable: true
    property bool diagUinputWritable: true
    property string diagDeviceName: TabletService.stylusDeviceName || "wacom-hid-5308-pen"
    property string diagError: ""

    readonly property bool diagStreamWanted: page.visible
        && SettingsService.windowOpen
        && SettingsService.activeCategoryId === "tablet-stylus"

    readonly property var touchActionOptions: [
        { value: "controlcenter",     label: "Control Center" },
        { value: "notifications",     label: "Notifications" },
        { value: "launcher",          label: "App Launcher" },
        { value: "osk",               label: "On-Screen Keyboard" },
        { value: "clipboard",         label: "Clipboard History" },
        { value: "screenshot_region", label: "Region Screenshot" },
        { value: "radial_menu",       label: "Stylus Radial Menu" },
        { value: "none",              label: "Disabled" }
    ]

    readonly property var sideEdgeOptions: [
        { value: "none",      label: "Disabled" },
        { value: "workspace", label: "Switch Workspace" },
        { value: "back",      label: "Navigate Back" }
    ]

    readonly property var threeFingerHorizOptions: [
        { value: "workspace", label: "Switch Workspace" },
        { value: "none",      label: "Disabled" }
    ]

    readonly property var threeFingerVertOptions: [
        { value: "fullscreen_float", label: "Fullscreen / Float" },
        { value: "maximize_dismiss", label: "Maximize / Dismiss" },
        { value: "launcher",         label: "App Launcher" },
        { value: "controlcenter",    label: "Control Center" },
        { value: "osk",              label: "On-Screen Keyboard" },
        { value: "none",             label: "Disabled" }
    ]

    readonly property var threeFingerHoldOptions: [
        { value: "move_tile", label: "Move Active Tile" },
        { value: "none",      label: "Disabled" }
    ]

    readonly property var fourFingerHorizOptions: [
        { value: "move_workspace", label: "Move to Next / Prev WS" },
        { value: "workspace",      label: "Switch Workspace" },
        { value: "none",           label: "Disabled" }
    ]

    readonly property var fourFingerUpOptions: [
        { value: "scratchpad",    label: "Special Scratchpad" },
        { value: "fullscreen",    label: "Maximize / Restore" },
        { value: "launcher",      label: "App Launcher" },
        { value: "controlcenter", label: "Control Center" },
        { value: "none",          label: "Disabled" }
    ]

    readonly property var fourFingerDownOptions: [
        { value: "close_window",    label: "Close Window" },
        { value: "dismiss_overlay", label: "Dismiss Overlays" },
        { value: "float_toggle",    label: "Toggle Floating" },
        { value: "none",            label: "Disabled" }
    ]

    readonly property var twoFingerPinchOptions: [
        { value: "none",         label: "Disabled" },
        { value: "toggle_split", label: "Toggle Split" },
        { value: "fullscreen",   label: "Maximize / Restore" }
    ]

    readonly property var stylusActionOptions: [
        { value: "radial_menu",       label: "Radial Menu" },
        { value: "right_click",       label: "Right Click" },
        { value: "middle_click",      label: "Middle Click" },
        { value: "undo",              label: "Undo" },
        { value: "redo",              label: "Redo" },
        { value: "screenshot_region", label: "Region Screenshot" },
        { value: "toggle_osk",        label: "On-Screen Keyboard" },
        { value: "open_launcher",     label: "App Launcher" },
        { value: "open_controlcenter",label: "Control Center" },
        { value: "passthrough",       label: "Pass-Through" }
    ]

    function addPassthroughApp() {
        const raw = String(newAppInput.text || "").trim();
        if (raw.length === 0) return;
        const cur = Array.isArray(SettingsService.stylusPassthroughApps)
            ? SettingsService.stylusPassthroughApps.slice()
            : [];
        const low = raw.toLowerCase();
        for (let i = 0; i < cur.length; ++i) {
            if (String(cur[i]).toLowerCase() === low) {
                newAppInput.text = "";
                return;
            }
        }
        cur.push(raw);
        SettingsService.setStylusPassthroughApps(cur);
        TabletService.reloadStylusDaemon();
        newAppInput.text = "";
    }

    function removePassthroughApp(appId) {
        const cur = Array.isArray(SettingsService.stylusPassthroughApps)
            ? SettingsService.stylusPassthroughApps
            : [];
        const next = [];
        for (let i = 0; i < cur.length; ++i) {
            if (String(cur[i]) !== String(appId)) {
                next.push(cur[i]);
            }
        }
        SettingsService.setStylusPassthroughApps(next);
        TabletService.reloadStylusDaemon();
    }

    function beginCalibration(target) {
        if (page.calibratingTarget === target) {
            cancelCalibration();
            return;
        }
        page.calibratingTarget = target;
        page.diagLastKeyCode = 0;
        page.diagLastKeyName = "";
        TabletService.setStylusCalibrating(true);
    }

    function cancelCalibration() {
        if (page.calibratingTarget !== "") {
            page.calibratingTarget = "";
            TabletService.setStylusCalibrating(false);
        }
    }

    function resetButtonCalibration() {
        cancelCalibration();
        SettingsService.setStylusLowerKeyCode(0);
        SettingsService.setStylusUpperKeyCode(0);
        TabletService.reloadStylusDaemon();
    }

    function _ingestDiagLine(rawLine) {
        const txt = String(rawLine || "").trim();
        if (txt.length === 0) return;
        try {
            const msg = JSON.parse(txt);
            if (!msg || typeof msg !== "object") return;
            if (msg.proximity !== undefined) page.diagProximity = !!msg.proximity;
            if (msg.tip !== undefined) page.diagTip = !!msg.tip;
            if (msg.eraser !== undefined) page.diagEraser = !!msg.eraser;
            if (msg.btnStylus !== undefined) page.diagBtnLower = !!msg.btnStylus;
            if (msg.btnStylus2 !== undefined) page.diagBtnUpper = !!msg.btnStylus2;
            if (typeof msg.lowerRawCode === "string" && msg.lowerRawCode.length > 0) page.diagLowerRawCode = msg.lowerRawCode;
            if (typeof msg.upperRawCode === "string" && msg.upperRawCode.length > 0) page.diagUpperRawCode = msg.upperRawCode;
            if (typeof msg.lastKeyCode === "number") page.diagLastKeyCode = Math.round(msg.lastKeyCode);
            if (typeof msg.lastKeyName === "string") page.diagLastKeyName = msg.lastKeyName;
            if (typeof msg.pressure === "number") page.diagPressure = Math.max(0, Math.min(100, Math.round(msg.pressure)));
            if (msg.evdevAvailable !== undefined) page.diagEvdevAvailable = !!msg.evdevAvailable;
            if (msg.uinputWritable !== undefined) page.diagUinputWritable = !!msg.uinputWritable;
            if (typeof msg.deviceName === "string" && msg.deviceName.length > 0) page.diagDeviceName = msg.deviceName;
            if (typeof msg.error === "string") page.diagError = msg.error;

            if (page.calibratingTarget !== "" && msg.calibrating === true && typeof msg.lastKeyCode === "number" && msg.lastKeyCode > 0 && msg.lastKeyCode !== 320 && msg.lastKeyCode !== 330) {
                const capturedCode = Math.round(msg.lastKeyCode);
                if (page.calibratingTarget === "lower") {
                    SettingsService.setStylusLowerKeyCode(capturedCode);
                } else if (page.calibratingTarget === "upper") {
                    SettingsService.setStylusUpperKeyCode(capturedCode);
                }
                page.calibratingTarget = "";
                TabletService.setStylusCalibrating(false);
                TabletService.reloadStylusDaemon();
            }
        } catch (e) {}
    }

    Process {
        id: diagProc
        command: ["python3", "-u", TabletService.stylusDaemonScriptPath, "--diagnostic"]
        running: page.diagStreamWanted

        stdout: SplitParser {
            onRead: line => page._ingestDiagLine(line)
        }
    }

    onVisibleChanged: {
        if (!visible) cancelCalibration();
    }

    Component.onDestruction: {
        cancelCalibration();
        diagProc.running = false;
    }

    // =========================================================================
    // CARD 1: 2-IN-1 & AUTO-ROTATION
    // =========================================================================
    SettingsGroup {
        title: "2-in-1 & Auto-Rotation"
        footerText: "Automatically rotates only the internal eDP display, touchscreen, and Wacom digitizer."

        SettingsRow {
            title: "2-in-1 Hinge & Panel Status"
            subtitle: (TabletService.panelName || "eDP-1") + " · Orientation: " + TabletService.orientation
            settingKey: "tablet-hinge-status"

            Rectangle {
                Layout.preferredWidth: hingeBadgeText.implicitWidth + 18
                Layout.preferredHeight: 24
                radius: 12
                color: TabletService.hardwareTabletMode
                    ? Theme.accentSurface(Theme.positive, 0.22)
                    : Qt.rgba(1, 1, 1, 0.08)
                antialiasing: true

                Text {
                    id: hingeBadgeText
                    anchors.centerIn: parent
                    text: TabletService.hardwareTabletMode
                        ? "Hardware Tablet"
                        : (TabletService.evdevAvailable ? "Laptop Mode" : "Hinge Awaiting Input Group")
                    color: TabletService.hardwareTabletMode ? Theme.positive : Qt.rgba(1, 1, 1, 0.78)
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    textFormat: Text.PlainText
                }
            }
        }

        SettingsRow {
            title: "Manual Tablet Mode"
            subtitle: "Force tablet ergonomics, home indicator pill, and auto-rotation"
            settingKey: "tablet-manual-mode"

            SettingsToggle {
                checked: TabletService.tabletModeManual
                onToggled: val => TabletService.setTabletModeManual(val)
            }
        }

        SettingsRow {
            title: "Auto-Rotation Policy"
            subtitle: "When the accelerometer rotates the internal display"
            settingKey: "tablet-rotate-policy"

            SettingsSegmentedControl {
                options: [
                    { value: "tablet_only", label: "Tablet Only" },
                    { value: "always",      label: "Always" },
                    { value: "locked",      label: "Locked" }
                ]
                currentValue: TabletService.autoRotatePolicy
                segmentMinWidth: 74
                onSelected: val => TabletService.setAutoRotatePolicy(val)
            }
        }

        SettingsRow {
            title: "Invert 90° / 270° Mapping"
            subtitle: "Flip portrait left/right orientation if sensor reports inverted sides"
            settingKey: "tablet-invert-rotation"

            SettingsToggle {
                checked: TabletService.invertRotation
                onToggled: val => TabletService.setInvertRotation(val)
            }
        }

        SettingsRow {
            title: "Tablet Window Mode"
            subtitle: "Keep tiled layout or auto-maximize windows when in Tablet Mode"
            settingKey: "tablet-window-mode"

            SettingsSegmentedControl {
                options: [
                    { value: "keep",     label: "Keep Tiled" },
                    { value: "maximize", label: "Maximize" }
                ]
                currentValue: TabletService.tabletWindowMode
                segmentMinWidth: 84
                onSelected: val => TabletService.setTabletWindowMode(val)
            }
        }

        SettingsRow {
            title: "Home Indicator Pill"
            subtitle: "Bottom iPad-style gesture bar for launcher & workspace stepping"
            settingKey: "tablet-home-pill"

            SettingsSegmentedControl {
                options: [
                    { value: "tablet_only", label: "Tablet Only" },
                    { value: "always",      label: "Always" },
                    { value: "off",         label: "Off" }
                ]
                currentValue: TabletService.homePillMode
                segmentMinWidth: 74
                onSelected: val => TabletService.setHomePillMode(val)
            }
        }
    }

    // =========================================================================
    // CARD 2: IPAD TOUCH GESTURES
    // =========================================================================
    SettingsGroup {
        title: "iPad Touch Gestures"
        footerText: "Pure evdev touchscreen gestures with automatic palm rejection whenever the stylus is hovering."

        SettingsRow {
            title: "Enable Touch Gestures"
            subtitle: "Edge swipes, 3-finger tile & workspace gestures, and 4-finger controls"
            settingKey: "touch-gestures-enabled"

            SettingsToggle {
                checked: SettingsService.touchGesturesEnabled
                onToggled: val => {
                    SettingsService.setTouchGesturesEnabled(val);
                    TabletService.reloadTouchDaemon();
                }
            }
        }

        SettingsRow {
            title: "Gesture Sensitivity"
            subtitle: "Edge grab zone width and swipe distance threshold"
            settingKey: "touch-sensitivity"

            SettingsSegmentedControl {
                enabled: SettingsService.touchGesturesEnabled
                options: [
                    { value: "low",      label: "Low" },
                    { value: "balanced", label: "Balanced" },
                    { value: "high",     label: "High" }
                ]
                currentValue: SettingsService.touchGestureSensitivity
                segmentMinWidth: 74
                onSelected: val => {
                    SettingsService.setTouchGestureSensitivity(val);
                    TabletService.reloadTouchDaemon();
                }
            }
        }

        SettingsRow {
            title: "Top-Right Edge Swipe Down"
            settingKey: "touch-top-right"

            SettingsDropdown {
                enabled: SettingsService.touchGesturesEnabled
                overlayHost: page.overlayHost
                options: page.touchActionOptions
                currentValue: SettingsService.touchTopRightAction
                onActivated: val => {
                    SettingsService.setTouchTopRightAction(val);
                    TabletService.reloadTouchDaemon();
                }
            }
        }

        SettingsRow {
            title: "Top-Left Edge Swipe Down"
            settingKey: "touch-top-left"

            SettingsDropdown {
                enabled: SettingsService.touchGesturesEnabled
                overlayHost: page.overlayHost
                options: page.touchActionOptions
                currentValue: SettingsService.touchTopLeftAction
                onActivated: val => {
                    SettingsService.setTouchTopLeftAction(val);
                    TabletService.reloadTouchDaemon();
                }
            }
        }

        SettingsRow {
            title: "Top-Center Edge Swipe Down"
            subtitle: "Keep Disabled so dragging near the top bar never fights islands"
            settingKey: "touch-top-center"

            SettingsDropdown {
                enabled: SettingsService.touchGesturesEnabled
                overlayHost: page.overlayHost
                options: page.touchActionOptions
                currentValue: SettingsService.touchTopCenterAction
                onActivated: val => {
                    SettingsService.setTouchTopCenterAction(val);
                    TabletService.reloadTouchDaemon();
                }
            }
        }

        SettingsRow {
            title: "Bottom Edge Swipe Up"
            settingKey: "touch-bottom"

            SettingsDropdown {
                enabled: SettingsService.touchGesturesEnabled
                overlayHost: page.overlayHost
                options: page.touchActionOptions
                currentValue: SettingsService.touchBottomAction
                onActivated: val => {
                    SettingsService.setTouchBottomAction(val);
                    TabletService.reloadTouchDaemon();
                }
            }
        }

        SettingsRow {
            title: "Side Edge Swipe In"
            settingKey: "touch-side-edge"

            SettingsDropdown {
                enabled: SettingsService.touchGesturesEnabled
                overlayHost: page.overlayHost
                options: page.sideEdgeOptions
                currentValue: SettingsService.touchSideEdgeAction
                onActivated: val => {
                    SettingsService.setTouchSideEdgeAction(val);
                    TabletService.reloadTouchDaemon();
                }
            }
        }

        SettingsRow {
            title: "3-Finger Horizontal Swipe"
            settingKey: "touch-3f-horiz"

            SettingsDropdown {
                enabled: SettingsService.touchGesturesEnabled
                overlayHost: page.overlayHost
                options: page.threeFingerHorizOptions
                currentValue: SettingsService.touchThreeFingerSwipe
                onActivated: val => {
                    SettingsService.setTouchThreeFingerSwipe(val);
                    TabletService.reloadTouchDaemon();
                }
            }
        }

        SettingsRow {
            title: "3-Finger Vertical Swipe"
            settingKey: "touch-3f-vert"

            SettingsDropdown {
                enabled: SettingsService.touchGesturesEnabled
                overlayHost: page.overlayHost
                options: page.threeFingerVertOptions
                currentValue: SettingsService.touchThreeFingerVertical
                onActivated: val => {
                    SettingsService.setTouchThreeFingerVertical(val);
                    TabletService.reloadTouchDaemon();
                }
            }
        }

        SettingsRow {
            title: "3-Finger Hold + Drag"
            settingKey: "touch-3f-hold"

            SettingsDropdown {
                enabled: SettingsService.touchGesturesEnabled
                overlayHost: page.overlayHost
                options: page.threeFingerHoldOptions
                currentValue: SettingsService.touchThreeFingerHoldDrag
                onActivated: val => {
                    SettingsService.setTouchThreeFingerHoldDrag(val);
                    TabletService.reloadTouchDaemon();
                }
            }
        }

        SettingsRow {
            title: "4-Finger Horizontal Swipe"
            settingKey: "touch-4f-horiz"

            SettingsDropdown {
                enabled: SettingsService.touchGesturesEnabled
                overlayHost: page.overlayHost
                options: page.fourFingerHorizOptions
                currentValue: SettingsService.touchFourFingerSwipe
                onActivated: val => {
                    SettingsService.setTouchFourFingerSwipe(val);
                    TabletService.reloadTouchDaemon();
                }
            }
        }

        SettingsRow {
            title: "4-Finger Swipe Up"
            settingKey: "touch-4f-up"

            SettingsDropdown {
                enabled: SettingsService.touchGesturesEnabled
                overlayHost: page.overlayHost
                options: page.fourFingerUpOptions
                currentValue: SettingsService.touchFourFingerUp
                onActivated: val => {
                    SettingsService.setTouchFourFingerUp(val);
                    TabletService.reloadTouchDaemon();
                }
            }
        }

        SettingsRow {
            title: "4-Finger Swipe Down"
            settingKey: "touch-4f-down"

            SettingsDropdown {
                enabled: SettingsService.touchGesturesEnabled
                overlayHost: page.overlayHost
                options: page.fourFingerDownOptions
                currentValue: SettingsService.touchFourFingerDown
                onActivated: val => {
                    SettingsService.setTouchFourFingerDown(val);
                    TabletService.reloadTouchDaemon();
                }
            }
        }

        SettingsRow {
            title: "2-Finger Pinch In / Out"
            settingKey: "touch-2f-pinch"

            SettingsDropdown {
                enabled: SettingsService.touchGesturesEnabled
                overlayHost: page.overlayHost
                options: page.twoFingerPinchOptions
                currentValue: SettingsService.touchTwoFingerPinch
                onActivated: val => {
                    SettingsService.setTouchTwoFingerPinch(val);
                    TabletService.reloadTouchDaemon();
                }
            }
        }
    }

    // =========================================================================
    // CARD 3: ON-SCREEN KEYBOARD
    // =========================================================================
    SettingsGroup {
        title: "On-Screen Keyboard"

        SettingsRow {
            title: "Auto-Show Keyboard on Text Fields (Tablet Mode)"
            subtitle: "Watcher: " + (TabletService.oskFocusBackend.length > 0 ? TabletService.oskFocusBackend : "Checking Wayland IM / AT-SPI2...")
            settingKey: "tablet-auto-osk"

            SettingsToggle {
                checked: SettingsService.autoOskEnabled
                onToggled: val => {
                    SettingsService.setAutoOskEnabled(val);
                    TabletService.reloadOskFocusDaemon();
                }
            }
        }

        SettingsRow {
            title: "Keyboard Backend"
            subtitle: TabletService.wvkbdBin.length > 0
                ? ("External wvkbd detected: " + TabletService.wvkbdBin)
                : "Built-in Reticle TouchKeyboardOverlay (uinput)"
            settingKey: "tablet-osk-backend"

            SettingsPillButton {
                label: TabletService.oskVisible ? "Hide Keyboard" : "Show Keyboard Now"
                primary: true
                onTriggered: TabletService.toggleOsk()
            }
        }

        SettingsRow {
            title: "OSK Layout"
            subtitle: "Active virtual keyboard legend & Hyprland XKB layout"
            settingKey: "tablet-osk-layout"

            SettingsSegmentedControl {
                options: [
                    { value: "en", label: "English (US)" },
                    { value: "gr", label: "Greek (EL)" }
                ]
                currentValue: TabletService.oskLayout
                segmentMinWidth: 96
                onSelected: val => TabletService.setOskLayout(val)
            }
        }
    }

    // =========================================================================
    // CARD 4: THINKPAD STYLUS BUTTONS
    // =========================================================================
    SettingsGroup {
        title: "ThinkPad Stylus Buttons"
        footerText: "Native pressure, tilt, and hover cursor stay untouched. Pass-through apps receive raw Wacom barrel button events."

        SettingsRow {
            title: "Detected Digitizer"
            subtitle: page.diagDeviceName + " · Short Click vs Long Press (>320ms)"
            settingKey: "stylus-device-badge"

            RowLayout {
                spacing: 8

                Rectangle {
                    Layout.preferredWidth: penBadgeTxt.implicitWidth + 16
                    Layout.preferredHeight: 24
                    radius: 12
                    color: Theme.accentSurface(Theme.toggleActiveBlue, 0.20)
                    antialiasing: true

                    Text {
                        id: penBadgeTxt
                        anchors.centerIn: parent
                        text: page.diagDeviceName
                        color: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        textFormat: Text.PlainText
                    }
                }

                SettingsPillButton {
                    label: TabletService.stylusPassthroughOverride ? "Pass-Through: ON" : "Pass-Through"
                    primary: TabletService.stylusPassthroughOverride
                    onTriggered: TabletService.toggleStylusPassthrough()
                }
            }
        }

        SettingsRow {
            title: "Hardware Button Profile"
            subtitle: "ThinkPad AES maps BTN_TOOL_RUBBER to Lower Barrel & BTN_STYLUS to Upper Barrel"
            settingKey: "stylus-hw-profile"

            SettingsSegmentedControl {
                options: [
                    { value: "thinkpad_aes_rubber", label: "ThinkPad AES" },
                    { value: "standard",            label: "Standard Wacom" }
                ]
                currentValue: SettingsService.stylusHardwareProfile
                segmentMinWidth: 102
                onSelected: val => {
                    SettingsService.setStylusHardwareProfile(val);
                    TabletService.reloadStylusDaemon();
                }
            }
        }

        SettingsRow {
            title: "Calibrate Buttons"
            subtitle: {
                if (page.calibratingTarget === "lower") return "Press Lower Button on pen now...";
                if (page.calibratingTarget === "upper") return "Press Upper Button on pen now...";
                return "Lower: " + page.diagLowerRawCode + "  ·  Upper: " + page.diagUpperRawCode;
            }
            settingKey: "stylus-calibrate-buttons"

            RowLayout {
                spacing: 6

                SettingsPillButton {
                    label: page.calibratingTarget === "lower" ? "Press Lower..." : "Calibrate Lower"
                    primary: page.calibratingTarget === "lower"
                    onTriggered: page.beginCalibration("lower")
                }

                SettingsPillButton {
                    label: page.calibratingTarget === "upper" ? "Press Upper..." : "Calibrate Upper"
                    primary: page.calibratingTarget === "upper"
                    onTriggered: page.beginCalibration("upper")
                }

                SettingsPillButton {
                    visible: SettingsService.stylusLowerKeyCode > 0 || SettingsService.stylusUpperKeyCode > 0
                    label: "Reset"
                    onTriggered: page.resetButtonCalibration()
                }
            }
        }

        SettingsRow {
            title: "Lower Barrel · Short Click"
            settingKey: "stylus-lower-short"

            SettingsDropdown {
                overlayHost: page.overlayHost
                options: page.stylusActionOptions
                currentValue: SettingsService.stylusLowerShort
                onActivated: val => {
                    SettingsService.setStylusLowerShort(val);
                    TabletService.reloadStylusDaemon();
                }
            }
        }

        SettingsRow {
            title: "Lower Barrel · Long Press"
            settingKey: "stylus-lower-long"

            SettingsDropdown {
                overlayHost: page.overlayHost
                options: page.stylusActionOptions
                currentValue: SettingsService.stylusLowerLong
                onActivated: val => {
                    SettingsService.setStylusLowerLong(val);
                    TabletService.reloadStylusDaemon();
                }
            }
        }

        SettingsRow {
            title: "Upper Barrel · Short Click"
            settingKey: "stylus-upper-short"

            SettingsDropdown {
                overlayHost: page.overlayHost
                options: page.stylusActionOptions
                currentValue: SettingsService.stylusUpperShort
                onActivated: val => {
                    SettingsService.setStylusUpperShort(val);
                    TabletService.reloadStylusDaemon();
                }
            }
        }

        SettingsRow {
            title: "Upper Barrel · Long Press"
            settingKey: "stylus-upper-long"

            SettingsDropdown {
                overlayHost: page.overlayHost
                options: page.stylusActionOptions
                currentValue: SettingsService.stylusUpperLong
                onActivated: val => {
                    SettingsService.setStylusUpperLong(val);
                    TabletService.reloadStylusDaemon();
                }
            }
        }

        SettingsRow {
            title: "Left-Handed Stylus Mode"
            subtitle: "Rotates pen coordinate orientation 180° for left-handed grip"
            settingKey: "stylus-left-handed"

            SettingsToggle {
                checked: SettingsService.stylusLeftHanded
                onToggled: val => {
                    SettingsService.setStylusLeftHanded(val);
                    TabletService.applyStylusHyprlandSettings();
                }
            }
        }

        SettingsRow {
            title: "Disable Touch While Pen Is Near"
            subtitle: "Temporarily disables touchscreen input while pen hovers over glass"
            settingKey: "stylus-disable-touch"

            SettingsToggle {
                checked: SettingsService.stylusDisableTouchNearPen
                onToggled: val => {
                    SettingsService.setStylusDisableTouchNearPen(val);
                    TabletService.reloadStylusDaemon();
                }
            }
        }

        SettingsRow {
            title: "Auto-Show Pen Island Near Screen"
            subtitle: "Briefly reveals the Pen Island when the stylus enters hover proximity"
            settingKey: "stylus-pen-autoshow"

            SettingsToggle {
                checked: SettingsService.penIslandAutoShow
                onToggled: val => SettingsService.setPenIslandAutoShow(val)
            }
        }

        SettingsRow {
            title: "Pen Has Physical Tail Eraser"
            subtitle: "Keep off for garaged ThinkPad AES pens where Lower Button reports BTN_TOOL_RUBBER"
            settingKey: "stylus-tail-eraser"

            SettingsToggle {
                checked: SettingsService.stylusHasTailEraser
                onToggled: val => {
                    SettingsService.setStylusHasTailEraser(val);
                    TabletService.reloadStylusDaemon();
                }
            }
        }

        SettingsRow {
            title: "Map Stylus to " + (TabletService.panelName || "eDP-1")
            subtitle: "Locks Wacom digitizer coordinates exclusively to the internal panel"
            settingKey: "stylus-map-internal"

            SettingsToggle {
                checked: SettingsService.stylusMapToInternal
                onToggled: val => {
                    SettingsService.setStylusMapToInternal(val);
                    TabletService.applyStylusHyprlandSettings();
                }
            }
        }

        // Editable Auto Pass-Through Apps chips
        Item {
            Layout.fillWidth: true
            implicitHeight: passthroughCol.implicitHeight + 22

            ColumnLayout {
                id: passthroughCol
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
                        text: "Auto Pass-Through Apps"
                        color: Qt.rgba(1, 1, 1, 0.94)
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.Medium
                        textFormat: Text.PlainText
                    }

                    Text {
                        text: "Window classes where stylus barrel buttons pass through natively"
                        color: Qt.rgba(1, 1, 1, 0.48)
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        textFormat: Text.PlainText
                    }
                }

                Flow {
                    Layout.fillWidth: true
                    spacing: 6

                    Repeater {
                        model: SettingsService.stylusPassthroughApps || []

                        delegate: Rectangle {
                            required property var modelData
                            width: chipRow.implicitWidth + 14
                            height: 26
                            radius: 13
                            color: Qt.rgba(1, 1, 1, 0.08)
                            border.width: 1
                            border.color: Qt.rgba(1, 1, 1, 0.10)
                            antialiasing: true

                            RowLayout {
                                id: chipRow
                                anchors.centerIn: parent
                                spacing: 6

                                Text {
                                    text: String(modelData)
                                    color: Qt.rgba(1, 1, 1, 0.88)
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    font.weight: Font.Medium
                                    textFormat: Text.PlainText
                                }

                                Rectangle {
                                    Layout.preferredWidth: 16
                                    Layout.preferredHeight: 16
                                    radius: 8
                                    color: rmArea.containsMouse ? Qt.rgba(1, 1, 1, 0.18) : "transparent"

                                    Text {
                                        anchors.centerIn: parent
                                        text: "×"
                                        color: Qt.rgba(1, 1, 1, 0.72)
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 12
                                        font.weight: Font.DemiBold
                                        textFormat: Text.PlainText
                                    }

                                    MouseArea {
                                        id: rmArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: page.removePassthroughApp(modelData)
                                    }
                                }
                            }
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 30
                        radius: 8
                        color: Qt.rgba(1, 1, 1, 0.07)
                        border.width: 1
                        border.color: newAppInput.activeFocus
                            ? Theme.accentSurface(Theme.toggleActiveBlue, 0.65)
                            : Qt.rgba(1, 1, 1, 0.10)
                        antialiasing: true

                        TextInput {
                            id: newAppInput
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            verticalAlignment: TextInput.AlignVCenter
                            color: "#FFFFFF"
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            clip: true
                            selectByMouse: true
                            onAccepted: page.addPassthroughApp()

                            Text {
                                anchors.fill: parent
                                verticalAlignment: Text.AlignVCenter
                                visible: !newAppInput.text && !newAppInput.activeFocus
                                text: "Add window class (e.g. inkscape, mypaint)..."
                                color: Qt.rgba(1, 1, 1, 0.36)
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                textFormat: Text.PlainText
                            }
                        }
                    }

                    SettingsPillButton {
                        label: "Add"
                        primary: true
                        enabled: newAppInput.text.trim().length > 0
                        onTriggered: page.addPassthroughApp()
                    }
                }
            }
        }
    }

    // =========================================================================
    // CARD 5: LIVE STYLUS DIAGNOSTIC TESTER
    // =========================================================================
    SettingsGroup {
        title: "Live Stylus Diagnostic Tester"
        footerText: "Streams raw stylus events only while this page is open."

        // Permission / reboot banner when /dev/uinput or evdev awaits input group activation
        Rectangle {
            visible: !page.diagEvdevAvailable || !page.diagUinputWritable || !TabletService.uinputWritable
            Layout.fillWidth: true
            implicitHeight: permWarnCol.implicitHeight + 18
            color: Qt.rgba(255 / 255.0, 159 / 255.0, 10 / 255.0, 0.13)

            ColumnLayout {
                id: permWarnCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 2

                Text {
                    Layout.fillWidth: true
                    text: "Input permissions await session reboot / re-login"
                    color: "#FF9F0A"
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    textFormat: Text.PlainText
                }

                Text {
                    Layout.fillWidth: true
                    text: page.diagError.length > 0
                        ? page.diagError
                        : "/dev/uinput or /dev/input/event* requires your user session to activate the input group after one reboot."
                    color: Qt.rgba(1, 1, 1, 0.72)
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    wrapMode: Text.WordWrap
                    textFormat: Text.PlainText
                }
            }
        }

        // 5 Live Indicator Pills
        Item {
            Layout.fillWidth: true
            implicitHeight: diagPillsFlow.implicitHeight + 24

            Flow {
                id: diagPillsFlow
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 8

                Repeater {
                    model: {
                        const list = [
                            { label: "Proximity",    active: page.diagProximity, isGreen: true,  code: "" },
                            { label: "Tip",          active: page.diagTip,       isGreen: false, code: "" },
                            { label: "Lower Barrel", active: page.diagBtnLower,  isGreen: false, code: page.diagLowerRawCode },
                            { label: "Upper Barrel", active: page.diagBtnUpper,  isGreen: false, code: page.diagUpperRawCode }
                        ];
                        if (SettingsService.stylusHasTailEraser) {
                            list.splice(2, 0, { label: "Eraser", active: page.diagEraser, isGreen: false, code: "BTN_TOOL_RUBBER" });
                        }
                        return list;
                    }

                    delegate: Rectangle {
                        required property var modelData
                        width: pillInnerRow.implicitWidth + 22
                        height: 28
                        radius: 14
                        color: modelData.active
                            ? (modelData.isGreen ? Theme.positive : Theme.toggleActiveBlue)
                            : Qt.rgba(1, 1, 1, 0.08)
                        antialiasing: true

                        Behavior on color {
                            ColorAnimation { duration: Theme.scaledDuration(110); easing.type: Easing.OutCubic }
                        }

                        Row {
                            id: pillInnerRow
                            anchors.centerIn: parent
                            spacing: 6

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: modelData.label
                                color: modelData.active ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.65)
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                font.weight: modelData.active ? Font.DemiBold : Font.Medium
                                textFormat: Text.PlainText
                            }

                            Text {
                                visible: modelData.active && modelData.code.length > 0
                                anchors.verticalCenter: parent.verticalCenter
                                text: "code: " + modelData.code
                                color: Qt.rgba(1, 1, 1, 0.78)
                                font.family: Theme.monoFontFamily
                                font.pixelSize: 9
                                textFormat: Text.PlainText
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

        // Live Pressure % Bar
        SettingsRow {
            title: "Pen Pressure"
            valueText: page.diagPressure + "%"
            tabularValue: true
            settingKey: "stylus-pressure-bar"

            Rectangle {
                Layout.preferredWidth: 180
                Layout.preferredHeight: 8
                radius: 4
                color: Qt.rgba(1, 1, 1, 0.10)
                clip: true
                antialiasing: true

                Rectangle {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: Math.round(parent.width * Math.max(0, Math.min(100, page.diagPressure)) / 100.0)
                    radius: 4
                    color: Theme.toggleActiveBlue
                    antialiasing: true

                    Behavior on width {
                        NumberAnimation { duration: 40; easing.type: Easing.OutCubic }
                    }
                }
            }
        }
    }
}
