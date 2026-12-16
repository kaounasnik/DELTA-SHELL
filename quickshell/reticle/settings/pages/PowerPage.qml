import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import "../../core"
import "../../components"
import "../../services"
import "../components"

ColumnLayout {
    id: page

    property Item overlayHost: null

    width: parent ? parent.width : 640
    spacing: 20

    // Selected timer sub-tab: "battery" or "ac" (defaults cleanly to current power source)
    property string timerSourceTab: PowerService.isPluggedIn ? "ac" : "battery"

    // Local staged battery thresholds for silky 1:1 slider drag
    property int stagedStart: PowerService.chargeStartThreshold
    property int stagedEnd: PowerService.chargeEndThreshold

    readonly property bool hasStagedThresholdDiff: stagedStart !== PowerService.chargeStartThreshold
        || stagedEnd !== PowerService.chargeEndThreshold

    readonly property var baseTimerOptions: [
        { value: "0",    label: "Never" },
        { value: "60",   label: "1 min" },
        { value: "120",  label: "2 min" },
        { value: "180",  label: "3 min" },
        { value: "300",  label: "5 min" },
        { value: "600",  label: "10 min" },
        { value: "900",  label: "15 min" },
        { value: "1800", label: "30 min" },
        { value: "3600", label: "60 min" }
    ]

    readonly property var graceDurationOptions: [
        { value: "10", label: "10s" },
        { value: "15", label: "15s" },
        { value: "20", label: "20s" },
        { value: "30", label: "30s" },
        { value: "60", label: "60s" }
    ]

    readonly property var powerProfileOptions: {
        const list = [
            { value: "power-saver", label: "Power Saver" },
            { value: "balanced",    label: "Balanced" }
        ];
        if (PowerService.hasPerformanceProfile || PowerService.availableProfiles.indexOf("performance") !== -1) {
            list.push({ value: "performance", label: "Performance" });
        }
        return list;
    }

    readonly property int activeDimSec: timerSourceTab === "ac" ? PowerService.acDimSeconds : PowerService.batteryDimSeconds
    readonly property int activeSaverSec: timerSourceTab === "ac" ? PowerService.acScreensaverSeconds : PowerService.batteryScreensaverSeconds
    readonly property int activeLockSec: timerSourceTab === "ac" ? PowerService.acLockSeconds : PowerService.batteryLockSeconds
    readonly property int activeSuspendSec: timerSourceTab === "ac" ? PowerService.acSuspendSeconds : PowerService.batterySuspendSeconds
    readonly property bool graceApplicable: activeLockSec > 0

    readonly property color statusDotColor: {
        if (!PowerService.powerManagementEnabled) return Theme.mutedGrey;
        if (PowerService.caffeineActive) return Theme.caffeineAmber;
        if (!PowerService.hasAnyActiveTimer) return Theme.mutedGrey;
        return PowerService.hypridleRunning ? Theme.positive : Theme.amber;
    }

    function optionsWithCurrent(currentSecs) {
        const cur = Math.max(0, Math.round(Number(currentSecs) || 0));
        const out = baseTimerOptions.slice();
        for (let i = 0; i < out.length; ++i) {
            if (Number(out[i].value) === cur) {
                return out;
            }
        }
        const label = (cur >= 60 && cur % 60 === 0)
            ? (Math.round(cur / 60) + " min")
            : (cur + "s");
        out.push({ value: String(cur), label: label });
        out.sort((a, b) => Number(a.value) - Number(b.value));
        return out;
    }

    function snapThreshold(rawVal, minVal, maxVal) {
        const clamped = Math.max(minVal, Math.min(maxVal, Number(rawVal) || minVal));
        return Math.round(clamped / 5) * 5;
    }

    function commitStagedThresholds() {
        PowerService.setChargeThresholds(stagedStart, stagedEnd);
    }

    Connections {
        target: PowerService
        function onChargeStartThresholdChanged() {
            if (!startSlider.dragging) {
                page.stagedStart = PowerService.chargeStartThreshold;
            }
        }
        function onChargeEndThresholdChanged() {
            if (!endSlider.dragging) {
                page.stagedEnd = PowerService.chargeEndThreshold;
            }
        }
    }

    Timer {
        id: thresholdAutoApplyTimer
        interval: 260
        repeat: false
        onTriggered: {
            if (PowerService.chargeThresholdWritable && page.hasStagedThresholdDiff) {
                page.commitStagedThresholds();
            }
        }
    }

    Component.onCompleted: {
        PowerService.refreshPowerManagerStatus();
        stagedStart = PowerService.chargeStartThreshold;
        stagedEnd = PowerService.chargeEndThreshold;
    }

    Component.onDestruction: {
        thresholdAutoApplyTimer.stop();
    }

    // =========================================================================
    // 1. MASTER SWITCH & QUICK STATUS BANNER
    // =========================================================================
    SettingsGroup {
        title: "Idle & Sleep Automation"
        footerText: "Writes ~/.config/hypr/reticle-idle.conf automatically and swaps between On Battery and Plugged In timers when AC power changes."

        headerAction: Rectangle {
            Layout.preferredWidth: statusPillRow.implicitWidth + 16
            Layout.preferredHeight: 22
            radius: 11
            color: {
                if (!PowerService.powerManagementEnabled) return Qt.rgba(1, 1, 1, 0.08);
                if (PowerService.caffeineActive) return Theme.accentSurface(Theme.caffeineAmber, 0.18);
                if (PowerService.hypridleRunning) return Theme.accentSurface(Theme.positive, 0.18);
                return Qt.rgba(1, 1, 1, 0.08);
            }
            antialiasing: true

            RowLayout {
                id: statusPillRow
                anchors.centerIn: parent
                spacing: 6

                Rectangle {
                    Layout.preferredWidth: 6
                    Layout.preferredHeight: 6
                    radius: 3
                    color: page.statusDotColor
                    antialiasing: true
                }

                Text {
                    text: PowerService.idleAutomationBadge
                    color: {
                        if (!PowerService.powerManagementEnabled) return Qt.rgba(1, 1, 1, 0.65);
                        if (PowerService.caffeineActive) return Theme.caffeineAmber;
                        if (PowerService.hypridleRunning) return Theme.positive;
                        return Qt.rgba(1, 1, 1, 0.72);
                    }
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.weight: Font.DemiBold
                    textFormat: Text.PlainText
                }
            }
        }

        SettingsRow {
            title: "Enable Idle & Sleep Automation"
            subtitle: PowerService.powerManagementEnabled
                ? "Manages hypridle dim, screensaver, lock, and suspend timers automatically"
                : "All automatic idle timers are paused and hypridle is stopped"
            settingKey: "power-master"

            SettingsToggle {
                checked: PowerService.powerManagementEnabled
                onToggled: val => PowerService.setPowerManagementEnabled(val)
            }
        }

        // Quick Actions Row (Preview Screensaver Now + Restore Recommended Defaults)
        Item {
            id: quickActionsRow
            property bool isLastInGroup: true
            Layout.fillWidth: true
            implicitHeight: quickActionsCol.implicitHeight + 22

            ColumnLayout {
                id: quickActionsCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    SettingsPillButton {
                        label: "Preview Screensaver Now"
                        primary: true
                        onTriggered: ScreensaverService.previewScreensaver()
                    }

                    SettingsPillButton {
                        label: "Restore Recommended Defaults"
                        onTriggered: PowerService.restoreRecommendedDefaults()
                    }

                    Item { Layout.fillWidth: true }
                }

                Text {
                    visible: PowerService.powerManagerError.length > 0
                    Layout.fillWidth: true
                    text: PowerService.powerManagerError
                    color: Theme.critical
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    wrapMode: Text.WordWrap
                    textFormat: Text.PlainText
                }

                Text {
                    visible: PowerService.powerManagerError.length === 0 && PowerService.powerManagerNotice.length > 0
                    Layout.fillWidth: true
                    text: PowerService.powerManagerNotice
                    color: Theme.positive
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    wrapMode: Text.WordWrap
                    textFormat: Text.PlainText
                }
            }
        }
    }

    // =========================================================================
    // 2. POWER PROFILE CARD
    // =========================================================================
    SettingsGroup {
        title: "Power Profile"
        footerText: PowerService.hasPowerProfiles
            ? "Synced live with power-profiles-daemon (powerprofilesctl) and the Battery Island STRADA / SPORT / CORSA toggle."
            : "power-profiles-daemon / tuned-ppd is not active on this system."

        SettingsRow {
            title: "Active Power Profile"
            subtitle: PowerService.isPluggedIn
                ? "Currently plugged into AC power"
                : "Currently running on battery"
            settingKey: "power-profile"

            SettingsSegmentedControl {
                enabled: PowerService.hasPowerProfiles || PowerService.availableProfiles.length > 0
                opacity: enabled ? 1.0 : 0.45
                options: page.powerProfileOptions
                currentValue: PowerService.activePowerProfile
                segmentMinWidth: 92
                onSelected: val => PowerService.setPowerProfile(val)
            }
        }
    }

    // =========================================================================
    // 3. IDLE & SLEEP TIMERS CARD (ON BATTERY / PLUGGED IN SUB-TAB)
    // =========================================================================
    SettingsGroup {
        title: "Idle & Sleep Timers"
        footerText: page.timerSourceTab === "ac"
            ? (PowerService.isPluggedIn ? "Viewing Plugged In (AC) timers · Currently active source." : "Viewing Plugged In (AC) timers · Applied automatically when connected to AC.")
            : (!PowerService.isPluggedIn ? "Viewing On Battery timers · Currently active source." : "Viewing On Battery timers · Applied automatically when unplugged.")

        headerAction: SettingsSegmentedControl {
            options: [
                { value: "battery", label: "On Battery" },
                { value: "ac",      label: "Plugged In (AC)" }
            ]
            currentValue: page.timerSourceTab
            segmentMinWidth: 106
            onSelected: val => { page.timerSourceTab = val; }
        }

        SettingsRow {
            title: "Dim Display"
            subtitle: "Lower backlight brightness to 20% while idle and restore on input"
            settingKey: "power-dim"

            SettingsDropdown {
                overlayHost: page.overlayHost
                buttonWidth: 144
                options: page.optionsWithCurrent(page.activeDimSec)
                currentValue: String(page.activeDimSec)
                onActivated: val => PowerService.setIdleTimer(page.timerSourceTab, "dimSeconds", Number(val))
            }
        }

        SettingsRow {
            title: "Start Screensaver"
            subtitle: "Launch your active Reticle screensaver plugin full-screen"
            settingKey: "power-screensaver"

            SettingsDropdown {
                overlayHost: page.overlayHost
                buttonWidth: 144
                options: page.optionsWithCurrent(page.activeSaverSec)
                currentValue: String(page.activeSaverSec)
                onActivated: val => PowerService.setIdleTimer(page.timerSourceTab, "screensaverSeconds", Number(val))
            }
        }

        SettingsRow {
            title: "Lock Screen"
            subtitle: "Secure the Wayland session with Reticle Lock Screen"
            settingKey: "power-lock"

            SettingsDropdown {
                overlayHost: page.overlayHost
                buttonWidth: 144
                options: page.optionsWithCurrent(page.activeLockSec)
                currentValue: String(page.activeLockSec)
                onActivated: val => PowerService.setIdleTimer(page.timerSourceTab, "lockSeconds", Number(val))
            }
        }

        SettingsRow {
            title: "Suspend System"
            subtitle: (page.timerSourceTab === "ac" && PowerService.inhibitOnAC)
                ? "Disabled while 'Never Sleep While Plugged In' is enabled below"
                : "Put the machine into low-power sleep via systemd"
            settingKey: "power-suspend"

            SettingsDropdown {
                overlayHost: page.overlayHost
                enabled: !(page.timerSourceTab === "ac" && PowerService.inhibitOnAC)
                buttonWidth: 144
                options: page.optionsWithCurrent(page.activeSuspendSec)
                currentValue: String(page.activeSuspendSec)
                onActivated: val => PowerService.setIdleTimer(page.timerSourceTab, "suspendSeconds", Number(val))
            }
        }
    }

    // =========================================================================
    // 4. SCREENSAVER GRACE & INHIBITION RULES CARD
    // =========================================================================
    SettingsGroup {
        title: "Screensaver Grace & Inhibition Rules"
        footerText: "Caffeine uses native Wayland idle inhibition and systemd-inhibit, cleanly suppressing hypridle without modifying your saved timers."

        SettingsRow {
            enabled: page.graceApplicable
            title: "Screensaver Grace Period"
            subtitle: "Keeps the screensaver unlocked for this window before arming the lock screen (only applies when Lock Screen is enabled). Once armed, the screensaver stays visible until you wake it."
            wrapSubtitle: true
            settingKey: "power-grace"

            SettingsToggle {
                enabled: page.graceApplicable
                checked: PowerService.screensaverGraceEnabled
                onToggled: val => PowerService.setScreensaverGraceEnabled(val)
            }
        }

        SettingsRow {
            visible: PowerService.screensaverGraceEnabled
            enabled: page.graceApplicable
            title: "Grace Window Duration"
            subtitle: "Minimum unlocked window after the screensaver starts before lock arms silently"
            settingKey: "power-grace-duration"

            SettingsSegmentedControl {
                enabled: page.graceApplicable
                options: page.graceDurationOptions
                currentValue: String(PowerService.screensaverGraceSeconds)
                segmentMinWidth: 46
                onSelected: val => PowerService.setScreensaverGraceSeconds(Number(val))
            }
        }

        SettingsRow {
            title: "Inhibit Sleep on Fullscreen Media/Apps"
            subtitle: "Skip dim, screensaver, lock, and suspend when a fullscreen window is active"
            settingKey: "power-inhibit-fullscreen"

            SettingsToggle {
                checked: PowerService.inhibitFullscreen
                onToggled: val => PowerService.setInhibitFullscreen(val)
            }
        }

        SettingsRow {
            title: "Inhibit Sleep While Audio Plays"
            subtitle: "Keep the system awake while active PipeWire / PulseAudio playback streams run"
            settingKey: "power-inhibit-audio"

            SettingsToggle {
                checked: PowerService.inhibitAudio
                onToggled: val => PowerService.setInhibitAudio(val)
            }
        }

        SettingsRow {
            title: "Never Sleep While Plugged In"
            subtitle: "Prevent automatic system suspend whenever connected to AC power"
            settingKey: "power-inhibit-ac"

            SettingsToggle {
                checked: PowerService.inhibitOnAC
                onToggled: val => PowerService.setInhibitOnAC(val)
            }
        }

        SettingsRow {
            title: "Caffeine (Keep Awake)"
            subtitle: IdleInhibitorService.statusSubtitle
            settingKey: "power-caffeine"

            SettingsToggle {
                checked: PowerService.caffeineActive
                onToggled: val => {
                    if (val) {
                        IdleInhibitorService.enableFor(0);
                    } else {
                        IdleInhibitorService.disable();
                    }
                }
            }
        }
    }

    // =========================================================================
    // 5. BATTERY HEALTH & CHARGE THRESHOLDS CARD (AUTO-HIDDEN ON DESKTOPS)
    // =========================================================================
    SettingsGroup {
        visible: PowerService.supportsChargeThresholds
        title: "Battery Health & Charge Thresholds"
        footerText: (!PowerService.udevRuleInstalled || !PowerService.chargeThresholdWritable)
            ? "Run scripts/reticle-sync-configs --install-system to enable passwordless thresholds"
            : "ThinkPad / sysfs charge thresholds are writable by wheel — updates apply instantaneously without prompts."

        headerAction: Rectangle {
            Layout.preferredWidth: hwCapTxt.implicitWidth + 14
            Layout.preferredHeight: 20
            radius: 10
            color: PowerService.topUpOnceActive
                ? Theme.accentSurface(Theme.toggleActiveBlue, 0.22)
                : Qt.rgba(1, 1, 1, 0.08)
            antialiasing: true

            Text {
                id: hwCapTxt
                anchors.centerIn: parent
                text: PowerService.topUpOnceActive
                    ? "Top-Up Active · 100%"
                    : ("Hardware: " + PowerService.hwChargeStartThreshold + "%–" + PowerService.hwChargeEndThreshold + "%")
                color: PowerService.topUpOnceActive ? Theme.toggleActiveBlue : Qt.rgba(1, 1, 1, 0.68)
                font.family: Theme.fontFamily
                font.pixelSize: 10
                font.weight: Font.DemiBold
                font.features: ({ "tnum": 1 })
                textFormat: Text.PlainText
            }
        }

        SettingsRow {
            title: "Limit Maximum Charge"
            subtitle: "Preserve lithium-ion lifespan by capping daily charge (default 75% / 80%)"
            settingKey: "power-charge-limit"

            SettingsToggle {
                enabled: !PowerService.powerManagerBusy
                checked: PowerService.chargeLimitEnabled
                onToggled: val => PowerService.setChargeLimitEnabled(val)
            }
        }

        // Start & Stop Threshold Sliders (40%–90% start, 50%–100% stop)
        Item {
            id: thresholdSliderRow
            visible: PowerService.chargeLimitEnabled
            property bool isLastInGroup: false
            readonly property bool highlighted: SettingsService.highlightedSettingKey === "power-charge-thresholds"

            Layout.fillWidth: true
            implicitHeight: threshCol.implicitHeight + 24
            opacity: PowerService.topUpOnceActive ? 0.55 : 1.0

            Rectangle {
                anchors.fill: parent
                anchors.margins: 2
                radius: 10
                visible: thresholdSliderRow.highlighted
                color: Theme.accentSurface(Theme.toggleActiveBlue, 0.16)
                antialiasing: true
            }

            ColumnLayout {
                id: threshCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 12

                // Start Charging Below (40%–90%)
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            Layout.fillWidth: true
                            text: "Start Charging Below"
                            color: Qt.rgba(1, 1, 1, 0.94)
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            font.weight: Font.Medium
                            textFormat: Text.PlainText
                        }

                        Text {
                            text: page.stagedStart + "%"
                            color: page.hasStagedThresholdDiff ? Theme.toggleActiveBlue : Qt.rgba(1, 1, 1, 0.88)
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
                            text: "40%"
                            color: Qt.rgba(1, 1, 1, 0.40)
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.weight: Font.Medium
                            font.features: ({ "tnum": 1 })
                            textFormat: Text.PlainText
                        }

                        ReticleSlider {
                            id: startSlider
                            Layout.fillWidth: true
                            Layout.preferredHeight: 22
                            interactive: !PowerService.powerManagerBusy && !PowerService.topUpOnceActive
                            accentColor: Theme.positive
                            stepSize: 5.0 / 50.0
                            value: Math.max(0.0, Math.min(1.0, (page.stagedStart - 40) / 50.0))
                            onMoved: v => {
                                const nextStart = page.snapThreshold(40 + v * 50, 40, 90);
                                page.stagedStart = nextStart;
                                if (page.stagedEnd <= nextStart) {
                                    page.stagedEnd = Math.min(100, nextStart + 5);
                                }
                                if (PowerService.chargeThresholdWritable && !dragging) {
                                    thresholdAutoApplyTimer.restart();
                                }
                            }
                            onDraggingChanged: {
                                if (!dragging && PowerService.chargeThresholdWritable && page.hasStagedThresholdDiff) {
                                    page.commitStagedThresholds();
                                }
                            }
                        }

                        Text {
                            text: "90%"
                            color: Qt.rgba(1, 1, 1, 0.40)
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.weight: Font.Medium
                            font.features: ({ "tnum": 1 })
                            textFormat: Text.PlainText
                        }
                    }
                }

                // Stop Charging At (50%–100%)
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            Layout.fillWidth: true
                            text: "Stop Charging At"
                            color: Qt.rgba(1, 1, 1, 0.94)
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            font.weight: Font.Medium
                            textFormat: Text.PlainText
                        }

                        Text {
                            text: page.stagedEnd + "%"
                            color: page.hasStagedThresholdDiff ? Theme.toggleActiveBlue : Qt.rgba(1, 1, 1, 0.88)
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
                            text: "50%"
                            color: Qt.rgba(1, 1, 1, 0.40)
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.weight: Font.Medium
                            font.features: ({ "tnum": 1 })
                            textFormat: Text.PlainText
                        }

                        ReticleSlider {
                            id: endSlider
                            Layout.fillWidth: true
                            Layout.preferredHeight: 22
                            interactive: !PowerService.powerManagerBusy && !PowerService.topUpOnceActive
                            accentColor: Theme.toggleActiveBlue
                            stepSize: 5.0 / 50.0
                            value: Math.max(0.0, Math.min(1.0, (page.stagedEnd - 50) / 50.0))
                            onMoved: v => {
                                const nextEnd = page.snapThreshold(50 + v * 50, 50, 100);
                                page.stagedEnd = nextEnd;
                                if (page.stagedStart >= nextEnd) {
                                    page.stagedStart = Math.max(40, nextEnd - 5);
                                }
                                if (PowerService.chargeThresholdWritable && !dragging) {
                                    thresholdAutoApplyTimer.restart();
                                }
                            }
                            onDraggingChanged: {
                                if (!dragging && PowerService.chargeThresholdWritable && page.hasStagedThresholdDiff) {
                                    page.commitStagedThresholds();
                                }
                            }
                        }

                        Text {
                            text: "100%"
                            color: Qt.rgba(1, 1, 1, 0.40)
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.weight: Font.Medium
                            font.features: ({ "tnum": 1 })
                            textFormat: Text.PlainText
                        }
                    }
                }

                // Explicit Apply bar when sysfs requires pkexec (avoids firing Polkit mid-drag)
                RowLayout {
                    visible: page.hasStagedThresholdDiff && !PowerService.chargeThresholdWritable
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        Layout.fillWidth: true
                        text: "Ready to apply " + page.stagedStart + "%–" + page.stagedEnd + "% thresholds"
                        color: Qt.rgba(1, 1, 1, 0.56)
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.features: ({ "tnum": 1 })
                        textFormat: Text.PlainText
                    }

                    SettingsPillButton {
                        label: "Reset"
                        onTriggered: {
                            page.stagedStart = PowerService.chargeStartThreshold;
                            page.stagedEnd = PowerService.chargeEndThreshold;
                        }
                    }

                    SettingsPillButton {
                        label: "Apply (" + page.stagedStart + "%–" + page.stagedEnd + "%)"
                        primary: true
                        enabled: !PowerService.powerManagerBusy
                        onTriggered: page.commitStagedThresholds()
                    }
                }
            }

            Rectangle {
                visible: !thresholdSliderRow.isLastInGroup
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                anchors.bottom: parent.bottom
                height: 1
                color: Qt.rgba(1, 1, 1, 0.07)
            }
        }

        // Prominent 1-Click "Top Up to 100% Once" Row
        SettingsRow {
            title: "One-Time Full Charge"
            subtitle: PowerService.topUpOnceActive
                ? ("Topping up to 100% — automatically restores " + PowerService.topUpSavedStart + "%–" + PowerService.topUpSavedEnd + "% when full or unplugged")
                : "Temporarily lift the charge cap to 100% for travel, then restore your limit automatically"
            settingKey: "power-top-up"

            SettingsPillButton {
                enabled: !PowerService.powerManagerBusy
                opacity: enabled ? 1.0 : 0.55
                primary: true
                label: PowerService.topUpOnceActive ? "Topping Up (100%) · Cancel" : "Top Up to 100% Once"
                onTriggered: {
                    if (PowerService.topUpOnceActive) {
                        PowerService.cancelTopUpOnce();
                    } else {
                        PowerService.startTopUpOnce();
                    }
                }
            }
        }
    }
}
