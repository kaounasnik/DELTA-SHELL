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

    readonly property string audioScriptPath: decodeURIComponent(
        Qt.resolvedUrl("../../scripts/audio_defaults.py").toString().replace(/^file:\/\//, "")
    )

    property string detectedMixerBin: ""
    property bool mixerLaunchBusy: false
    property bool customSaveBusy: false
    property string customSaveCategory: ""
    property var customOverrides: ({})

    readonly property var coreCategories: [
        { key: "terminal",    label: "Terminal",     shortcut: "Super + T",      settingKey: "app-terminal" },
        { key: "browser",     label: "Web Browser",  shortcut: "Super + W",      settingKey: "app-browser" },
        { key: "editor",      label: "Code Editor",  shortcut: "Super + C",      settingKey: "app-editor" },
        { key: "fileManager", label: "File Manager", shortcut: "Super + E",      settingKey: "app-filemanager" },
        { key: "audioMixer",  label: "Audio Mixer",  shortcut: "Ctrl + Alt + V", settingKey: "app-audiomixer" }
    ]

    readonly property var mediaCategories: [
        { key: "imageViewer", label: "Image Viewer", settingKey: "app-image" },
        { key: "videoPlayer", label: "Video Player", settingKey: "app-video" },
        { key: "audioPlayer", label: "Audio Player", settingKey: "app-audio" },
        { key: "pdfViewer",   label: "PDF Viewer",   settingKey: "app-pdf" }
    ]

    readonly property var outputDeviceOptions: {
        const list = AudioService.outputDevices || [];
        const opts = [];
        for (let i = 0; i < list.length; ++i) {
            const node = list[i];
            if (!node) continue;
            opts.push({
                value: String(node.id),
                label: AudioService.deviceLabel(node)
            });
        }
        return opts;
    }

    readonly property var inputDeviceOptions: {
        const list = AudioService.inputDevices || [];
        const opts = [];
        for (let i = 0; i < list.length; ++i) {
            const node = list[i];
            if (!node) continue;
            opts.push({
                value: String(node.id),
                label: AudioService.deviceLabel(node)
            });
        }
        return opts;
    }

    function findDeviceNode(list, idStr) {
        const target = String(idStr || "");
        const items = list || [];
        for (let i = 0; i < items.length; ++i) {
            if (items[i] && String(items[i].id) === target) {
                return items[i];
            }
        }
        return null;
    }

    function hasNativeCategoryApps(catKey) {
        const list = (SettingsService.defaultAppCategories && SettingsService.defaultAppCategories[catKey])
            ? SettingsService.defaultAppCategories[catKey]
            : [];
        return Array.isArray(list) && list.length > 0;
    }

    function optionsFor(catKey) {
        const list = (SettingsService.defaultAppCategories && SettingsService.defaultAppCategories[catKey])
            ? SettingsService.defaultAppCategories[catKey]
            : [];
        const opts = [];
        for (let i = 0; i < list.length; ++i) {
            opts.push({
                value: String(list[i].id || ""),
                label: String(list[i].name || list[i].id || "")
            });
        }
        if (opts.length === 0 && catKey === "audioMixer") {
            if (detectedMixerBin === "pavucontrol") {
                opts.push({ value: "pavucontrol", label: "PulseAudio Volume Control (pavucontrol)" });
                opts.push({ value: "pwvucontrol", label: "PipeWire Volume Control (pwvucontrol)" });
            } else {
                opts.push({ value: "pwvucontrol", label: "PipeWire Volume Control (pwvucontrol)" });
                opts.push({ value: "pavucontrol", label: "PulseAudio Volume Control (pavucontrol)" });
            }
        }
        return opts;
    }

    function resolvedEntryFor(catKey) {
        if (customOverrides && customOverrides[catKey]) {
            return customOverrides[catKey];
        }
        const savedMap = Settings.defaultApps;
        const saved = (savedMap && typeof savedMap === "object") ? savedMap[catKey] : null;
        if (saved && typeof saved === "object") {
            const savedId = String(saved.id || "").trim();
            const savedExec = String(saved.exec || "").trim();
            if (savedId.length === 0 && savedExec.length > 0) {
                return {
                    id: "",
                    name: String(saved.name || savedExec),
                    exec: savedExec,
                    isCustom: true
                };
            }
        } else if (typeof saved === "string" && saved.trim().length > 0) {
            return {
                id: "",
                name: saved.trim(),
                exec: saved.trim(),
                isCustom: true
            };
        }

        const resolved = SettingsService.resolvedDefaultApps ? SettingsService.resolvedDefaultApps[catKey] : null;
        if (resolved && typeof resolved === "object") {
            const rid = String(resolved.id || "").trim();
            const rexec = String(resolved.exec || "").trim();
            if (rid.length > 0 || rexec.length > 0) {
                return {
                    id: rid,
                    name: String(resolved.name || rid || rexec),
                    exec: rexec,
                    isCustom: false
                };
            }
        }

        if (catKey === "audioMixer" && detectedMixerBin.length > 0) {
            return {
                id: detectedMixerBin,
                name: detectedMixerBin,
                exec: detectedMixerBin,
                isCustom: false
            };
        }
        return { id: "", name: "", exec: "", isCustom: false };
    }

    function currentIdFor(catKey) {
        const entry = resolvedEntryFor(catKey);
        if (entry.isCustom) {
            if (catKey === "audioMixer" && !hasNativeCategoryApps("audioMixer")) {
                if (entry.exec === "pwvucontrol" || entry.exec === "pavucontrol") {
                    return entry.exec;
                }
            }
            return "";
        }
        return entry.id || "";
    }

    function currentExecFor(catKey) {
        const entry = resolvedEntryFor(catKey);
        return entry.exec || "";
    }

    function isCustomEntryFor(catKey) {
        const entry = resolvedEntryFor(catKey);
        if (!entry.isCustom) {
            return false;
        }
        if (catKey === "audioMixer" && !hasNativeCategoryApps("audioMixer")) {
            return entry.exec !== "pwvucontrol" && entry.exec !== "pavucontrol";
        }
        return true;
    }

    function activateAppOption(catKey, val) {
        const v = String(val || "").trim();
        if (v.length === 0) {
            return;
        }
        if (customOverrides && customOverrides[catKey]) {
            const next = Object.assign({}, customOverrides);
            delete next[catKey];
            customOverrides = next;
        }
        SettingsService.setDefaultApp(catKey, v);
        if (catKey === "audioMixer" && !hasNativeCategoryApps("audioMixer") && v.indexOf(".desktop") === -1) {
            saveCustomApp("audioMixer", v);
        }
    }

    function saveCustomApp(catKey, rawCmd) {
        const cmd = String(rawCmd || "").trim();
        if (catKey.length === 0 || cmd.length === 0) {
            return;
        }
        customSaveBusy = true;
        customSaveCategory = catKey;
        customAppProc.running = false;
        customAppProc.command = ["python3", audioScriptPath, "set-custom-app", catKey, cmd];
        customAppProc.running = true;
    }

    function launchMixer() {
        if (mixerLaunchBusy || mixerProc.running) {
            return;
        }
        mixerLaunchBusy = true;
        mixerProc.command = ["python3", audioScriptPath, "launch-mixer"];
        mixerProc.running = true;
    }

    Component.onCompleted: {
        statusProc.command = ["python3", audioScriptPath, "status"];
        statusProc.running = true;
        if (!SettingsService.defaultAppsLoading
                && (!SettingsService.resolvedDefaultApps
                    || Object.keys(SettingsService.resolvedDefaultApps).length === 0)) {
            SettingsService.refreshDefaultApps();
        }
    }

    Component.onDestruction: {
        statusProc.running = false;
        mixerProc.running = false;
        customAppProc.running = false;
    }

    Process {
        id: statusProc

        stdout: StdioCollector {
            id: statusStdout
            onStreamFinished: {
                const raw = String(statusStdout.text || "").trim();
                if (raw.length === 0) return;
                try {
                    const parsed = JSON.parse(raw);
                    if (parsed && typeof parsed.mixerBin === "string") {
                        page.detectedMixerBin = parsed.mixerBin.trim();
                    }
                } catch (e) {}
            }
        }
    }

    Process {
        id: mixerProc

        onExited: (exitCode, exitStatus) => {
            page.mixerLaunchBusy = false;
        }
    }

    Process {
        id: customAppProc

        stdout: StdioCollector {
            id: customAppStdout
            onStreamFinished: {
                const raw = String(customAppStdout.text || "").trim();
                if (raw.length === 0) return;
                try {
                    const parsed = JSON.parse(raw);
                    if (parsed && parsed.ok && parsed.category && parsed.entry) {
                        const next = Object.assign({}, page.customOverrides);
                        next[parsed.category] = {
                            id: String(parsed.entry.id || ""),
                            name: String(parsed.entry.name || ""),
                            exec: String(parsed.entry.exec || ""),
                            isCustom: true
                        };
                        page.customOverrides = next;
                        SettingsService.refreshDefaultApps();
                    }
                } catch (e) {}
            }
        }

        onExited: (exitCode, exitStatus) => {
            page.customSaveBusy = false;
            page.customSaveCategory = "";
        }
    }

    // =========================================================================
    // 1. AUDIO DEVICES CARD (ZERO-POLLING LIVE STATE FROM AudioService)
    // =========================================================================
    SettingsGroup {
        title: "Audio Devices"

        headerAction: [
            SettingsPillButton {
                label: page.mixerLaunchBusy ? "Opening..." : "Open Mixer"
                enabled: !page.mixerLaunchBusy
                opacity: enabled ? 1.0 : 0.45
                onTriggered: page.launchMixer()
            }
        ]

        SettingsRow {
            title: "Output Device"
            subtitle: AudioService.hasOutput ? AudioService.outputName : "No output device detected"
            settingKey: "audio-output-device"

            SettingsDropdown {
                overlayHost: page.overlayHost
                options: page.outputDeviceOptions
                currentValue: (AudioService.defaultSink && AudioService.defaultSink.id !== undefined)
                    ? String(AudioService.defaultSink.id)
                    : ""
                placeholder: "No Output"
                enabled: page.outputDeviceOptions.length > 0
                buttonWidth: 232
                onActivated: val => {
                    const node = page.findDeviceNode(AudioService.outputDevices, val);
                    if (node) {
                        AudioService.setDefaultOutput(node);
                    }
                }
            }
        }

        SettingsRow {
            title: "Output Volume"
            subtitle: AudioService.outputMuted
                ? "Output muted"
                : (AudioService.hasOutput ? "Master sink level" : "Unavailable")
            settingKey: "audio-output-volume"

            SettingsPillButton {
                label: AudioService.outputMuted ? "Muted" : "Mute"
                destructive: AudioService.outputMuted
                enabled: AudioService.hasOutput
                opacity: enabled ? 1.0 : 0.45
                onTriggered: AudioService.toggleOutputMute()
            }

            ReticleSlider {
                Layout.preferredWidth: 160
                Layout.preferredHeight: 24
                interactive: AudioService.hasOutput
                value: AudioService.outputVolume
                accentColor: AudioService.outputMuted ? Theme.mutedGrey : Theme.toggleActiveBlue
                onMoved: v => AudioService.setOutputVolume(v)
            }

            Text {
                Layout.preferredWidth: 40
                horizontalAlignment: Text.AlignRight
                text: AudioService.outputPercent + "%"
                color: AudioService.outputMuted ? Theme.mutedGrey : Qt.rgba(1, 1, 1, 0.88)
                font.family: Theme.fontFamily
                font.pixelSize: 12
                font.weight: Font.Medium
                font.features: ({ "tnum": 1 })
                textFormat: Text.PlainText
            }
        }

        SettingsRow {
            title: "Input Device"
            subtitle: AudioService.hasInput ? AudioService.inputName : "No microphone detected"
            settingKey: "audio-input-device"

            SettingsDropdown {
                overlayHost: page.overlayHost
                options: page.inputDeviceOptions
                currentValue: (AudioService.defaultSource && AudioService.defaultSource.id !== undefined)
                    ? String(AudioService.defaultSource.id)
                    : ""
                placeholder: "No Input"
                enabled: page.inputDeviceOptions.length > 0
                buttonWidth: 232
                onActivated: val => {
                    const node = page.findDeviceNode(AudioService.inputDevices, val);
                    if (node) {
                        AudioService.setDefaultInput(node);
                    }
                }
            }
        }

        SettingsRow {
            title: "Input Level"
            subtitle: AudioService.inputMuted
                ? "Microphone muted"
                : (AudioService.hasInput ? "Default source gain" : "Unavailable")
            settingKey: "audio-input-volume"
            isLastInGroup: true

            SettingsPillButton {
                label: AudioService.inputMuted ? "Muted" : "Mute"
                destructive: AudioService.inputMuted
                enabled: AudioService.hasInput
                opacity: enabled ? 1.0 : 0.45
                onTriggered: AudioService.toggleInputMute()
            }

            ReticleSlider {
                Layout.preferredWidth: 160
                Layout.preferredHeight: 24
                interactive: AudioService.hasInput
                value: AudioService.inputVolume
                accentColor: AudioService.inputMuted ? Theme.mutedGrey : Theme.toggleActiveBlue
                onMoved: v => AudioService.setInputVolume(v)
            }

            Text {
                Layout.preferredWidth: 40
                horizontalAlignment: Text.AlignRight
                text: AudioService.inputPercent + "%"
                color: AudioService.inputMuted ? Theme.mutedGrey : Qt.rgba(1, 1, 1, 0.88)
                font.family: Theme.fontFamily
                font.pixelSize: 12
                font.weight: Font.Medium
                font.features: ({ "tnum": 1 })
                textFormat: Text.PlainText
            }
        }
    }

    // =========================================================================
    // 2. DEFAULT APPLICATIONS CARD (KEYBIND-SYNCED CORE CATEGORIES)
    // =========================================================================
    SettingsGroup {
        title: "Default Applications"
        footerText: "Core apps also sync with Reticle keybinds (Super+T/W/C/E & Ctrl+Alt+V)."

        headerAction: [
            SettingsPillButton {
                label: SettingsService.defaultAppsLoading ? "Scanning..." : "Rescan"
                enabled: !SettingsService.defaultAppsLoading
                opacity: enabled ? 1.0 : 0.45
                onTriggered: SettingsService.refreshDefaultApps()
            }
        ]

        Repeater {
            model: page.coreCategories

            delegate: ColumnLayout {
                id: coreRowWrap

                required property var modelData
                required property int index

                property bool isLastInGroup: index === page.coreCategories.length - 1
                property bool customOpen: false

                readonly property var opts: page.optionsFor(modelData.key)
                readonly property string curId: page.currentIdFor(modelData.key)
                readonly property string curExec: page.currentExecFor(modelData.key)
                readonly property bool isCustom: page.isCustomEntryFor(modelData.key)

                Layout.fillWidth: true
                spacing: 0

                SettingsRow {
                    title: coreRowWrap.modelData.label
                    settingKey: coreRowWrap.modelData.settingKey
                    subtitle: {
                        const badge = coreRowWrap.modelData.shortcut;
                        if (coreRowWrap.isCustom && coreRowWrap.curExec.length > 0) {
                            return badge + "  ·  Custom: " + coreRowWrap.curExec;
                        }
                        if (coreRowWrap.curExec.length > 0) {
                            return badge + "  ·  " + coreRowWrap.curExec;
                        }
                        if (coreRowWrap.opts.length === 0) {
                            return badge + "  ·  No installed apps detected";
                        }
                        return badge + "  ·  Not set";
                    }
                    isLastInGroup: coreRowWrap.isLastInGroup && !coreRowWrap.customOpen

                    leading: [
                        SettingsCategoryIcon {
                            kind: coreRowWrap.modelData.key
                            badgeSize: 26
                        }
                    ]

                    SettingsDropdown {
                        overlayHost: page.overlayHost
                        options: coreRowWrap.opts
                        currentValue: coreRowWrap.curId
                        placeholder: coreRowWrap.isCustom
                            ? "Custom"
                            : (SettingsService.defaultAppsLoading ? "Scanning..." : "Not Set")
                        enabled: coreRowWrap.opts.length > 0 && !SettingsService.defaultAppsLoading
                        buttonWidth: 192
                        onActivated: val => {
                            coreRowWrap.customOpen = false;
                            page.activateAppOption(coreRowWrap.modelData.key, val);
                        }
                    }

                    SettingsPillButton {
                        label: coreRowWrap.customOpen ? "Close" : "Custom"
                        onTriggered: {
                            coreRowWrap.customOpen = !coreRowWrap.customOpen;
                            if (coreRowWrap.customOpen) {
                                customInput.text = coreRowWrap.curExec;
                                customInput.forceActiveFocus();
                            }
                        }
                    }
                }

                Item {
                    visible: coreRowWrap.customOpen
                    Layout.fillWidth: true
                    Layout.preferredHeight: coreRowWrap.customOpen ? 46 : 0

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 48
                        anchors.rightMargin: 14
                        anchors.topMargin: 2
                        anchors.bottomMargin: 8
                        spacing: 8

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 30
                            radius: 8
                            color: Qt.rgba(1, 1, 1, 0.06)
                            border.width: 1
                            border.color: customInput.activeFocus
                                ? Theme.toggleActiveBlue
                                : Qt.rgba(1, 1, 1, 0.12)
                            antialiasing: true

                            Text {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                visible: customInput.text.length === 0
                                text: "Enter custom command..."
                                color: Qt.rgba(1, 1, 1, 0.36)
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                            }

                            TextInput {
                                id: customInput
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                verticalAlignment: TextInput.AlignVCenter
                                color: Qt.rgba(1, 1, 1, 0.94)
                                selectionColor: Theme.accentSurface(Theme.toggleActiveBlue, 0.42)
                                selectedTextColor: "#FFFFFF"
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                clip: true
                                selectByMouse: true

                                Keys.onReturnPressed: event => {
                                    if (customInput.text.trim().length > 0 && !page.customSaveBusy) {
                                        page.saveCustomApp(coreRowWrap.modelData.key, customInput.text);
                                        coreRowWrap.customOpen = false;
                                    }
                                    event.accepted = true;
                                }
                                Keys.onEnterPressed: event => {
                                    if (customInput.text.trim().length > 0 && !page.customSaveBusy) {
                                        page.saveCustomApp(coreRowWrap.modelData.key, customInput.text);
                                        coreRowWrap.customOpen = false;
                                    }
                                    event.accepted = true;
                                }
                                Keys.onEscapePressed: event => {
                                    coreRowWrap.customOpen = false;
                                    event.accepted = true;
                                }
                            }
                        }

                        SettingsPillButton {
                            label: (page.customSaveBusy && page.customSaveCategory === coreRowWrap.modelData.key)
                                ? "Saving..."
                                : "Save"
                            primary: true
                            enabled: customInput.text.trim().length > 0 && !page.customSaveBusy
                            opacity: enabled ? 1.0 : 0.45
                            onTriggered: {
                                page.saveCustomApp(coreRowWrap.modelData.key, customInput.text);
                                coreRowWrap.customOpen = false;
                            }
                        }
                    }

                    Rectangle {
                        visible: !coreRowWrap.isLastInGroup
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        anchors.bottom: parent.bottom
                        height: 1
                        color: Qt.rgba(1, 1, 1, 0.06)
                    }
                }
            }
        }
    }

    // =========================================================================
    // 3. MEDIA & DOCUMENT VIEWERS CARD
    // =========================================================================
    SettingsGroup {
        title: "Media & Documents"
        footerText: "File-type associations remain customizable in Dolphin."

        Repeater {
            model: page.mediaCategories

            delegate: SettingsRow {
                id: mediaRow

                required property var modelData
                required property int index

                readonly property var opts: page.optionsFor(modelData.key)
                readonly property string curId: page.currentIdFor(modelData.key)
                readonly property string curExec: page.currentExecFor(modelData.key)

                title: modelData.label
                settingKey: modelData.settingKey
                subtitle: curExec.length > 0 ? curExec : (opts.length === 0 ? "No installed apps detected" : "")
                isLastInGroup: index === page.mediaCategories.length - 1

                leading: [
                    SettingsCategoryIcon {
                        kind: mediaRow.modelData.key
                        badgeSize: 26
                    }
                ]

                SettingsDropdown {
                    overlayHost: page.overlayHost
                    options: mediaRow.opts
                    currentValue: mediaRow.curId
                    placeholder: SettingsService.defaultAppsLoading ? "Scanning..." : "Not Set"
                    enabled: mediaRow.opts.length > 0 && !SettingsService.defaultAppsLoading
                    buttonWidth: 214
                    onActivated: desktopId => page.activateAppOption(mediaRow.modelData.key, desktopId)
                }
            }
        }
    }
}
