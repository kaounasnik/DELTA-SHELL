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

    readonly property string a11yScriptPath: decodeURIComponent(
        Qt.resolvedUrl("../../scripts/a11y_apply.py").toString().replace(/^file:\/\//, "")
    )

    readonly property var textScaleOptions: [
        { value: "0.9",  label: "90%" },
        { value: "1.0",  label: "100%" },
        { value: "1.15", label: "115%" },
        { value: "1.25", label: "125%" }
    ]

    property bool statusLoaded: false
    property bool applying: false
    property var cursorThemes: []
    property real textScale: 1.0
    property int cursorSize: 24
    property int stagedCursorSize: 24
    property string cursorTheme: ""
    property bool highContrastBorders: false
    property bool focusRing: false
    property var _queuedPayload: null

    readonly property string textScaleSegmentValue: {
        let bestVal = "1.0";
        let bestDiff = 999.0;
        for (let i = 0; i < textScaleOptions.length; ++i) {
            const optVal = Number(textScaleOptions[i].value);
            const diff = Math.abs(textScale - optVal);
            if (diff < bestDiff) {
                bestDiff = diff;
                bestVal = textScaleOptions[i].value;
            }
        }
        return bestVal;
    }

    readonly property var cursorThemeOptions: {
        const list = Array.isArray(cursorThemes) ? cursorThemes : [];
        const out = [];
        let seenCurrent = false;
        for (let i = 0; i < list.length; ++i) {
            const name = String(list[i] || "").trim();
            if (name.length === 0) continue;
            if (name === cursorTheme) {
                seenCurrent = true;
            }
            out.push({ value: name, label: name });
        }
        if (cursorTheme.length > 0 && !seenCurrent) {
            out.unshift({ value: cursorTheme, label: cursorTheme });
        }
        return out;
    }

    Layout.fillWidth: true
    spacing: 20

    function _syncFromBackendConfig(cfg) {
        if (!cfg || typeof cfg !== "object") {
            return;
        }
        if (cfg.textScale !== undefined && cfg.textScale !== null) {
            const ts = Number(cfg.textScale);
            if (!isNaN(ts) && isFinite(ts)) {
                page.textScale = Math.max(0.85, Math.min(1.35, Math.round(ts * 100) / 100));
            }
        }
        if (cfg.cursorSize !== undefined && cfg.cursorSize !== null) {
            const cs = Math.round(Number(cfg.cursorSize));
            if (!isNaN(cs) && isFinite(cs)) {
                const clampedCs = Math.max(18, Math.min(48, cs));
                page.cursorSize = clampedCs;
                if (!cursorSizeSlider.dragging && !cursorSizeDebounce.running) {
                    page.stagedCursorSize = clampedCs;
                }
            }
        }
        if (typeof cfg.cursorTheme === "string") {
            page.cursorTheme = cfg.cursorTheme.trim();
        }
        if (cfg.highContrastBorders !== undefined) {
            page.highContrastBorders = !!cfg.highContrastBorders;
        }
        if (cfg.focusRing !== undefined) {
            page.focusRing = !!cfg.focusRing;
        }
    }

    function refreshStatus() {
        if (statusProc.running) {
            return;
        }
        statusProc.command = ["python3", page.a11yScriptPath, "status"];
        statusProc.running = true;
    }

    function applyConfig(patch) {
        const payload = Object.assign({
            reduceMotion: SettingsService.reduceMotion,
            textScale: page.textScale,
            cursorSize: page.cursorSize,
            cursorTheme: page.cursorTheme,
            highContrastBorders: page.highContrastBorders,
            focusRing: page.focusRing
        }, patch || {});

        if (applyProc.running) {
            page._queuedPayload = Object.assign({}, page._queuedPayload || {}, payload);
            return;
        }
        page._runApply(payload);
    }

    function _runApply(payload) {
        page.applying = true;
        applyProc.command = ["python3", page.a11yScriptPath, "apply", JSON.stringify(payload)];
        applyProc.running = true;
    }

    function _setServiceAccessibilityOption(key, val) {
        if (typeof SettingsService.setAccessibilityOption === "function") {
            SettingsService.setAccessibilityOption(key, val);
        }
    }

    Component.onCompleted: {
        page.refreshStatus();
    }

    Component.onDestruction: {
        cursorSizeDebounce.stop();
        statusProc.running = false;
        applyProc.running = false;
    }

    Timer {
        id: cursorSizeDebounce
        interval: 160
        repeat: false
        onTriggered: {
            page.cursorSize = page.stagedCursorSize;
            page._setServiceAccessibilityOption("cursorSize", page.stagedCursorSize);
            page.applyConfig({ cursorSize: page.stagedCursorSize });
        }
    }

    Process {
        id: statusProc

        stdout: StdioCollector {
            id: statusStdout
            onStreamFinished: {
                const raw = String(statusStdout.text || "").trim();
                if (raw.length === 0) {
                    return;
                }
                try {
                    const parsed = JSON.parse(raw);
                    if (parsed && parsed.ok) {
                        if (Array.isArray(parsed.cursorThemes)) {
                            page.cursorThemes = parsed.cursorThemes;
                        }
                        if (parsed.config) {
                            page._syncFromBackendConfig(parsed.config);
                        }
                        page.statusLoaded = true;
                    }
                } catch (e) {
                    console.warn("[Reticle:AccessibilityPage] status parse error:", e);
                }
            }
        }

        onExited: (exitCode, exitStatus) => {
            page.statusLoaded = true;
        }
    }

    Process {
        id: applyProc

        stdout: StdioCollector {
            id: applyStdout
            onStreamFinished: {
                const raw = String(applyStdout.text || "").trim();
                if (raw.length === 0) {
                    return;
                }
                try {
                    const parsed = JSON.parse(raw);
                    if (parsed && parsed.ok && Array.isArray(parsed.cursorThemes)) {
                        page.cursorThemes = parsed.cursorThemes;
                    }
                } catch (e) {
                    console.warn("[Reticle:AccessibilityPage] apply parse error:", e);
                }
            }
        }

        onExited: (exitCode, exitStatus) => {
            page.applying = false;
            if (page._queuedPayload) {
                const next = page._queuedPayload;
                page._queuedPayload = null;
                page._runApply(next);
            }
        }
    }

    // =========================================================================
    // 1. MOTION
    // =========================================================================
    SettingsGroup {
        title: "Motion"

        SettingsRow {
            title: "Reduce Motion"
            subtitle: "Disables Hyprland animations, switches TouchGrid to calm blooms, and trims UI transitions."
            wrapSubtitle: true
            settingKey: "a11y-reduce-motion"
            isLastInGroup: true

            SettingsToggle {
                checked: SettingsService.reduceMotion
                onToggled: next => {
                    SettingsService.setReduceMotion(next);
                    page.applyConfig({ reduceMotion: next });
                }
            }
        }
    }

    // =========================================================================
    // 2. DISPLAY & CLARITY
    // =========================================================================
    SettingsGroup {
        title: "Display & Clarity"

        SettingsRow {
            title: "UI Text Size"
            subtitle: "Adjusts GTK/GNOME text scaling factor across desktop applications."
            wrapSubtitle: true
            settingKey: "a11y-text-scale"

            SettingsSegmentedControl {
                options: page.textScaleOptions
                currentValue: page.textScaleSegmentValue
                segmentMinWidth: 56
                onSelected: val => {
                    const numVal = Number(val);
                    if (!isNaN(numVal) && isFinite(numVal)) {
                        page.textScale = numVal;
                        page._setServiceAccessibilityOption("textScale", numVal);
                        page.applyConfig({ textScale: numVal });
                    }
                }
            }
        }

        SettingsRow {
            title: "High Contrast Borders"
            subtitle: "Increases active window border width to 3px with a crisp #FFFFFF outline."
            wrapSubtitle: true
            settingKey: "a11y-high-contrast"

            SettingsToggle {
                checked: page.highContrastBorders
                onToggled: next => {
                    page.highContrastBorders = next;
                    page._setServiceAccessibilityOption("highContrastBorders", next);
                    page.applyConfig({ highContrastBorders: next });
                }
            }
        }

        SettingsRow {
            title: "Keyboard Focus Ring"
            subtitle: "Enables high-visibility focus outlines inside Reticle Settings, Launcher, and Control Center."
            wrapSubtitle: true
            settingKey: "a11y-focus-ring"
            isLastInGroup: true

            SettingsToggle {
                checked: page.focusRing
                onToggled: next => {
                    page.focusRing = next;
                    page._setServiceAccessibilityOption("focusRing", next);
                    page.applyConfig({ focusRing: next });
                }
            }
        }
    }

    // =========================================================================
    // 3. POINTER & CURSOR
    // =========================================================================
    SettingsGroup {
        title: "Pointer & Cursor"
        footerText: "Cursor theme and size apply live in Hyprland and persist in ~/.config/hypr/reticle-a11y.lua."

        // Row 1: Cursor Size (18–48 px, step 2, live preview dot + debounced apply)
        Item {
            id: cursorSizeRow
            property bool isLastInGroup: false
            readonly property bool highlighted: SettingsService.highlightedSettingKey === "a11y-cursor-size"

            Layout.fillWidth: true
            implicitHeight: cursorSizeCol.implicitHeight + 24

            Rectangle {
                anchors.fill: parent
                anchors.margins: 2
                radius: 10
                visible: cursorSizeRow.highlighted
                color: Theme.accentSurface(Theme.toggleActiveBlue, 0.16)
                antialiasing: true
            }

            ColumnLayout {
                id: cursorSizeCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Text {
                        Layout.fillWidth: true
                        text: "Cursor Size"
                        color: Qt.rgba(1, 1, 1, 0.94)
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }

                    // Proportional live pointer size preview dot
                    Item {
                        Layout.preferredWidth: 28
                        Layout.preferredHeight: 28

                        Rectangle {
                            readonly property int dotPx: Math.max(8, Math.round(page.stagedCursorSize * 0.52))
                            anchors.centerIn: parent
                            width: dotPx
                            height: dotPx
                            radius: dotPx / 2
                            color: "#FFFFFF"
                            border.width: 1.5
                            border.color: Qt.rgba(0, 0, 0, 0.55)
                            antialiasing: true
                        }
                    }

                    Text {
                        Layout.preferredWidth: 44
                        horizontalAlignment: Text.AlignRight
                        text: page.stagedCursorSize + " px"
                        color: Qt.rgba(1, 1, 1, 0.88)
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        font.features: ({ "tnum": 1 })
                        textFormat: Text.PlainText
                    }
                }

                ReticleSlider {
                    id: cursorSizeSlider
                    Layout.fillWidth: true
                    Layout.preferredHeight: 22
                    accentColor: Theme.toggleActiveBlue
                    stepSize: 2.0 / 30.0
                    value: Math.max(0.0, Math.min(1.0, (page.stagedCursorSize - 18) / 30.0))
                    onMoved: v => {
                        const rawPx = 18 + v * 30;
                        const snapped = Math.max(18, Math.min(48, Math.round(rawPx / 2) * 2));
                        if (snapped !== page.stagedCursorSize) {
                            page.stagedCursorSize = snapped;
                            cursorSizeDebounce.restart();
                        }
                    }
                }

                Text {
                    Layout.fillWidth: true
                    text: "Adjusts pointer size from 18 px to 48 px in 2 px steps."
                    color: Qt.rgba(1, 1, 1, 0.48)
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }
            }

            Rectangle {
                visible: !cursorSizeRow.isLastInGroup
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                anchors.bottom: parent.bottom
                height: 1
                color: Qt.rgba(1, 1, 1, 0.07)
            }
        }

        // Row 2: Cursor Theme
        SettingsRow {
            title: "Cursor Theme"
            subtitle: page.cursorThemeOptions.length > 0
                ? "Select an installed Xcursor / Hyprcursor theme"
                : "No cursor themes detected in icon directories"
            settingKey: "a11y-cursor-theme"
            isLastInGroup: true

            SettingsDropdown {
                overlayHost: page.overlayHost
                options: page.cursorThemeOptions
                currentValue: page.cursorTheme
                placeholder: page.statusLoaded ? "System Default" : "Loading..."
                enabled: page.cursorThemeOptions.length > 0
                buttonWidth: 214
                onActivated: themeName => {
                    page.cursorTheme = themeName;
                    page._setServiceAccessibilityOption("cursorTheme", themeName);
                    page.applyConfig({ cursorTheme: themeName });
                }
            }
        }
    }
}
