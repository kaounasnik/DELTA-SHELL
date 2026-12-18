import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import "../../core"
import "../../components"
import "../../services"
import "../components"

ColumnLayout {
    id: page

    property Item overlayHost: null

    readonly property string scriptPath: Qt.resolvedUrl("../../scripts/system_info.py").toString().replace(/^file:\/\//, "")

    property var info: null
    readonly property bool hasData: info !== null && info !== undefined && info.ok === true
    readonly property var bat: (hasData && info.battery && info.battery.present) ? info.battery : null
    readonly property string repoPath: (hasData && info.repoPath) ? String(info.repoPath) : ""

    property bool infoLoading: false
    property string infoError: ""
    property bool copiedSpec: false

    // Config Sync Status state
    property bool syncLoading: false
    property bool syncChecked: false
    property bool syncOk: false
    property int syncOkCount: 0
    property int syncDriftCount: 0
    property var syncDriftItems: []
    property string syncError: ""

    // Export Config Backup state
    property bool backupLoading: false
    property string backupPath: ""
    property string backupFolder: ""
    property string backupFilename: ""
    property double backupSizeBytes: 0
    property int backupFileCount: 0
    property string backupError: ""
    property bool copiedBackupPath: false

    // Diagnostics (hyprctl configerrors) state
    property bool configErrorsLoading: false
    property bool configErrorsChecked: false
    property bool hasConfigErrors: false
    property var configErrorLines: []
    property string configErrorsError: ""

    Layout.fillWidth: true
    spacing: 20

    Component.onCompleted: {
        refreshInfo();
    }

    Component.onDestruction: {
        infoProc.running = false;
        syncProc.running = false;
        backupProc.running = false;
        configErrorsProc.running = false;
        copySpecResetTimer.stop();
        copyBackupResetTimer.stop();
    }

    Timer {
        id: copySpecResetTimer
        interval: 1600
        repeat: false
        onTriggered: page.copiedSpec = false
    }

    Timer {
        id: copyBackupResetTimer
        interval: 1600
        repeat: false
        onTriggered: page.copiedBackupPath = false
    }

    function copyText(payload) {
        const s = String(payload || "");
        if (s.length === 0) {
            return;
        }
        if (typeof SettingsService.copyToClipboard === "function") {
            SettingsService.copyToClipboard(s);
        }
    }

    function refreshInfo() {
        if (infoProc.running) {
            return;
        }
        infoLoading = true;
        infoError = "";
        infoProc.command = ["python3", scriptPath, "info"];
        infoProc.running = true;
    }

    function runSyncDiff() {
        if (syncProc.running) {
            return;
        }
        syncLoading = true;
        syncError = "";
        syncProc.command = ["python3", scriptPath, "sync-diff"];
        syncProc.running = true;
    }

    function runBackup() {
        if (backupProc.running) {
            return;
        }
        backupLoading = true;
        backupError = "";
        copiedBackupPath = false;
        backupProc.command = ["python3", scriptPath, "backup"];
        backupProc.running = true;
    }

    function runConfigErrors() {
        if (configErrorsProc.running) {
            return;
        }
        configErrorsLoading = true;
        configErrorsError = "";
        configErrorsProc.command = ["python3", scriptPath, "config-errors"];
        configErrorsProc.running = true;
    }

    function formatNumber(n) {
        const val = Number(n);
        if (!isFinite(val)) return "--";
        return Math.round(val).toString().replace(/\B(?=(\d{3})+(?!\d))/g, ",");
    }

    function formatBytes(bytes) {
        const b = Number(bytes);
        if (!isFinite(b) || b <= 0) return "--";
        if (b >= 1024 * 1024) return (b / (1024 * 1024)).toFixed(1) + " MiB";
        if (b >= 1024) return (b / 1024).toFixed(1) + " KiB";
        return Math.round(b) + " B";
    }

    function batteryHealthColor(pct) {
        const v = Number(pct);
        if (!isFinite(v) || v < 0) return Theme.textMuted;
        if (v >= 80) return Theme.positive;
        if (v >= 60) return Theme.amber;
        return Theme.critical;
    }

    function formatSpecMarkdown() {
        if (!hasData) return "";
        const lines = [
            "Device: " + (info.hostname || "Linux") + " (" + (info.deviceModel || "Linux PC") + ")",
            "Reticle: " + (info.reticleVersion || "v0.9") + " · " + (info.gitCommit || "--") + " (" + (info.gitBranch || "--") + ")",
            "OS: " + (info.osName || "Linux") + " (" + (info.arch || "") + ")",
            "Kernel: " + (info.kernel || "--"),
            "Hyprland: " + (info.hyprlandVersion || "Hyprland"),
            "Quickshell: " + (info.quickshellVersion || "Quickshell") + " / " + (info.shell || ""),
            "CPU: " + (info.cpuModel || "--") + " (" + info.cpuCores + "C/" + info.cpuThreads + "T @ " + (info.cpuMaxMhz / 1000.0).toFixed(2) + " GHz)",
            "GPU: " + (Array.isArray(info.gpus) && info.gpus.length > 0 ? info.gpus.join(", ") : "--"),
            "Memory: " + Number(info.memoryUsedGb).toFixed(1) + " / " + Number(info.memoryTotalGb).toFixed(1) + " GiB (" + info.memoryPercent + "%)",
            "BIOS: " + (info.biosVersion || "--")
        ];
        if (Array.isArray(info.displays) && info.displays.length > 0) {
            const disp = info.displays.map(d => d.name + " " + d.res + " @ " + d.refreshHz + "Hz (" + d.scale + "x)").join(", ");
            lines.push("Displays: " + disp);
        }
        if (bat) {
            lines.push("Battery: " + bat.healthPercent + "% health (" + bat.currentWh + "/" + bat.designWh + " Wh, " + (bat.cycleCount >= 0 ? bat.cycleCount + " cycles" : "N/A cycles") + ")");
        }
        lines.push("Packages: " + (info.packagesCount || 0) + " (pacman)");
        lines.push("Uptime: " + (info.uptime || "--"));
        return lines.join("\n");
    }

    // =========================================================================
    // ON-DEMAND PROCESSES (ZERO POLLING)
    // =========================================================================
    Process {
        id: infoProc

        stdout: StdioCollector {
            id: infoStdout
            onStreamFinished: {
                const raw = String(infoStdout.text || "").trim();
                if (raw.length === 0) return;
                try {
                    const parsed = JSON.parse(raw);
                    if (parsed && parsed.ok) {
                        page.info = parsed;
                        page.infoError = "";
                    } else {
                        page.infoError = (parsed && parsed.error) ? String(parsed.error) : "Telemetry unavailable";
                    }
                } catch (e) {
                    page.infoError = "Failed to parse system telemetry";
                }
            }
        }

        onExited: (exitCode, exitStatus) => {
            page.infoLoading = false;
            if (exitCode !== 0 && !page.hasData && page.infoError.length === 0) {
                page.infoError = "System telemetry command failed";
            }
        }
    }

    Process {
        id: syncProc

        stdout: StdioCollector {
            id: syncStdout
            onStreamFinished: {
                const raw = String(syncStdout.text || "").trim();
                if (raw.length === 0) return;
                try {
                    const parsed = JSON.parse(raw);
                    if (parsed && parsed.ok) {
                        page.syncChecked = true;
                        page.syncOk = !!parsed.synced;
                        page.syncOkCount = Number(parsed.okCount || 0);
                        page.syncDriftCount = Number(parsed.driftCount || 0);
                        const allItems = Array.isArray(parsed.items) ? parsed.items : [];
                        page.syncDriftItems = allItems.filter(it => it && it.status !== "OK");
                        page.syncError = "";
                    } else {
                        page.syncError = (parsed && parsed.error) ? String(parsed.error) : "Config sync audit failed";
                    }
                } catch (e) {
                    page.syncError = "Failed to parse sync diff output";
                }
            }
        }

        onExited: (exitCode, exitStatus) => {
            page.syncLoading = false;
            if (exitCode !== 0 && page.syncError.length === 0 && !page.syncChecked) {
                page.syncError = "Config sync check failed";
            }
        }
    }

    Process {
        id: backupProc

        stdout: StdioCollector {
            id: backupStdout
            onStreamFinished: {
                const raw = String(backupStdout.text || "").trim();
                if (raw.length === 0) return;
                try {
                    const parsed = JSON.parse(raw);
                    if (parsed && parsed.ok) {
                        page.backupPath = String(parsed.path || "");
                        page.backupFolder = String(parsed.folder || "");
                        page.backupFilename = String(parsed.filename || "");
                        page.backupSizeBytes = Number(parsed.sizeBytes || 0);
                        page.backupFileCount = Number(parsed.fileCount || 0);
                        page.backupError = "";
                    } else {
                        page.backupError = (parsed && parsed.error) ? String(parsed.error) : "Backup export failed";
                    }
                } catch (e) {
                    page.backupError = "Failed to parse backup result";
                }
            }
        }

        onExited: (exitCode, exitStatus) => {
            page.backupLoading = false;
            if (exitCode !== 0 && page.backupError.length === 0 && page.backupPath.length === 0) {
                page.backupError = "Backup export failed";
            }
        }
    }

    Process {
        id: configErrorsProc

        stdout: StdioCollector {
            id: configErrorsStdout
            onStreamFinished: {
                const raw = String(configErrorsStdout.text || "").trim();
                if (raw.length === 0) return;
                try {
                    const parsed = JSON.parse(raw);
                    if (parsed && parsed.ok) {
                        page.configErrorsChecked = true;
                        page.hasConfigErrors = !!parsed.hasErrors;
                        page.configErrorLines = Array.isArray(parsed.errors) ? parsed.errors : [];
                        page.configErrorsError = "";
                    } else {
                        page.configErrorsError = (parsed && parsed.errors && parsed.errors.length > 0)
                            ? String(parsed.errors[0])
                            : "Unable to query hyprctl configerrors";
                    }
                } catch (e) {
                    page.configErrorsError = "Failed to parse configerrors output";
                }
            }
        }

        onExited: (exitCode, exitStatus) => {
            page.configErrorsLoading = false;
            if (exitCode !== 0 && page.configErrorsError.length === 0 && !page.configErrorsChecked) {
                page.configErrorsError = "Unable to query hyprctl configerrors";
            }
        }
    }

    // =========================================================================
    // IDENTITY & HARDWARE HERO CARD
    // =========================================================================
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: heroLayout.implicitHeight + 36
        radius: 14
        color: Qt.rgba(1, 1, 1, 0.045)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.08)
        antialiasing: true

        RowLayout {
            id: heroLayout
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: 20
            anchors.rightMargin: 20
            spacing: 18

            // Reticle Obsidian Emblem (PNG mark + geometric Shape fallback)
            Rectangle {
                Layout.preferredWidth: 68
                Layout.preferredHeight: 68
                radius: 16
                color: "#000000"
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.14)
                antialiasing: true

                Image {
                    id: reticleMarkImg
                    anchors.centerIn: parent
                    width: 44
                    height: 44
                    source: Qt.resolvedUrl("../../assets/reticle-mark.png")
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                    mipmap: true
                    asynchronous: true
                    visible: status === Image.Ready
                }

                Shape {
                    anchors.centerIn: parent
                    width: 40
                    height: 40
                    preferredRendererType: Shape.CurveRenderer
                    antialiasing: true
                    visible: reticleMarkImg.status !== Image.Ready

                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: "#F5F5F7"
                        strokeWidth: 2.2
                        joinStyle: ShapePath.RoundJoin
                        capStyle: ShapePath.RoundCap
                        startX: 8; startY: 18
                        PathLine { x: 20; y: 4 }
                        PathLine { x: 32; y: 18 }
                        PathLine { x: 26; y: 18 }
                        PathLine { x: 20; y: 11 }
                        PathLine { x: 14; y: 18 }
                        PathLine { x: 8; y: 18 }
                    }

                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: "#F5F5F7"
                        strokeWidth: 2.2
                        capStyle: ShapePath.RoundCap
                        startX: 20; startY: 17
                        PathLine { x: 20; y: 36 }
                    }

                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: "#F5F5F7"
                        strokeWidth: 2.2
                        capStyle: ShapePath.RoundCap
                        startX: 11; startY: 27
                        PathLine { x: 29; y: 27 }
                    }
                }
            }

            // Hostname + Device Model + Reticle / OS / Hyprland Pill Badges
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 5

                Text {
                    Layout.fillWidth: true
                    text: page.hasData ? (page.info.hostname || "Linux") : (SettingsService.hostname || "Device")
                    color: "#FFFFFF"
                    font.family: Theme.fontFamily
                    font.pixelSize: 22
                    font.weight: Font.Bold
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }

                Text {
                    Layout.fillWidth: true
                    text: page.hasData
                        ? (page.info.deviceModel || "Linux Workstation")
                        : (page.infoLoading ? "Inspecting hardware..." : (page.infoError.length > 0 ? page.infoError : "Hardware telemetry unavailable"))
                    color: Qt.rgba(1, 1, 1, 0.62)
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }

                Flow {
                    Layout.fillWidth: true
                    Layout.topMargin: 2
                    spacing: 6

                    Rectangle {
                        implicitWidth: reticlePillTxt.implicitWidth + 16
                        implicitHeight: 22
                        radius: 11
                        color: Theme.accentSurface(Theme.toggleActiveBlue, 0.20)
                        antialiasing: true

                        Text {
                            id: reticlePillTxt
                            anchors.centerIn: parent
                            text: page.hasData
                                ? ("Reticle " + (page.info.reticleVersion || "v0.9") + " · " + (page.info.gitCommit || "--"))
                                : "Reticle"
                            color: "#FFFFFF"
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            font.features: ({ "tnum": 1 })
                            textFormat: Text.PlainText
                        }
                    }

                    Rectangle {
                        implicitWidth: osPillTxt.implicitWidth + 16
                        implicitHeight: 22
                        radius: 11
                        color: Qt.rgba(1, 1, 1, 0.08)
                        antialiasing: true

                        Text {
                            id: osPillTxt
                            anchors.centerIn: parent
                            text: page.hasData ? (page.info.osName || "Linux") : "Linux"
                            color: Qt.rgba(1, 1, 1, 0.85)
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.weight: Font.Medium
                            textFormat: Text.PlainText
                        }
                    }

                    Rectangle {
                        implicitWidth: hyprPillTxt.implicitWidth + 16
                        implicitHeight: 22
                        radius: 11
                        color: Theme.accentSurface(Theme.telemetry, 0.16)
                        antialiasing: true

                        Text {
                            id: hyprPillTxt
                            anchors.centerIn: parent
                            text: page.hasData ? (page.info.hyprlandVersion || "Hyprland") : "Hyprland"
                            color: Theme.telemetry
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            font.features: ({ "tnum": 1 })
                            textFormat: Text.PlainText
                        }
                    }
                }
            }

            // Right Actions: Copy System Spec + Refresh
            ColumnLayout {
                Layout.alignment: Qt.AlignVCenter
                spacing: 6

                SettingsPillButton {
                    Layout.alignment: Qt.AlignRight
                    primary: true
                    enabled: page.hasData
                    opacity: enabled ? 1.0 : 0.45
                    label: page.copiedSpec ? "Spec Copied" : "Copy System Spec"
                    onTriggered: {
                        page.copyText(page.formatSpecMarkdown());
                        page.copiedSpec = true;
                        copySpecResetTimer.restart();
                    }
                }

                SettingsPillButton {
                    Layout.alignment: Qt.AlignRight
                    enabled: !page.infoLoading
                    opacity: enabled ? 1.0 : 0.55
                    label: page.infoLoading ? "Refreshing..." : "Refresh"
                    onTriggered: page.refreshInfo()
                }
            }
        }
    }

    // =========================================================================
    // HARDWARE CARD
    // =========================================================================
    SettingsGroup {
        title: "Hardware"

        SettingsRow {
            title: "Processor"
            settingKey: "about-cpu"
            subtitle: page.hasData
                ? (page.info.cpuCores + " Cores · " + page.info.cpuThreads + " Threads"
                    + (page.info.cpuMaxMhz > 0 ? (" · Up to " + (page.info.cpuMaxMhz / 1000.0).toFixed(2) + " GHz") : ""))
                : ""
            valueText: page.hasData ? (page.info.cpuModel || "--") : "--"
        }

        SettingsRow {
            title: "Graphics"
            settingKey: "about-gpu"
            valueText: (page.hasData && Array.isArray(page.info.gpus) && page.info.gpus.length > 0)
                ? page.info.gpus.join(" · ")
                : "--"
        }

        SettingsRow {
            title: "Memory"
            settingKey: "about-memory"
            subtitle: (page.hasData && page.info.swapTotalGb > 0)
                ? ("Swap: " + Number(page.info.swapUsedGb).toFixed(1) + " / " + Number(page.info.swapTotalGb).toFixed(1) + " GiB")
                : ""

            ColumnLayout {
                spacing: 5
                Layout.preferredWidth: 200

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Text {
                        Layout.fillWidth: true
                        text: page.hasData
                            ? (Number(page.info.memoryUsedGb).toFixed(1) + " / " + Number(page.info.memoryTotalGb).toFixed(1) + " GiB")
                            : "--"
                        color: Qt.rgba(1, 1, 1, 0.88)
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.features: ({ "tnum": 1 })
                        horizontalAlignment: Text.AlignRight
                        textFormat: Text.PlainText
                    }

                    Text {
                        text: page.hasData ? (page.info.memoryPercent + "%") : "--"
                        color: Theme.memoryIndigo
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        font.features: ({ "tnum": 1 })
                        textFormat: Text.PlainText
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 5
                    radius: 2.5
                    color: Qt.rgba(1, 1, 1, 0.10)
                    clip: true
                    antialiasing: true

                    Rectangle {
                        height: parent.height
                        width: page.hasData ? Math.max(4, Math.round(parent.width * Math.min(1, page.info.memoryPercent / 100.0))) : 0
                        radius: 2.5
                        color: Theme.memoryIndigo
                        antialiasing: true
                    }
                }
            }
        }

        Repeater {
            model: (page.hasData && Array.isArray(page.info.displays)) ? page.info.displays : []

            delegate: SettingsRow {
                required property var modelData
                required property int index
                title: index === 0 ? "Display" : ("Display " + (index + 1))
                settingKey: index === 0 ? "about-display" : ""
                subtitle: (modelData.name || "") + (modelData.model ? (" · " + modelData.model) : "")
                valueText: (modelData.res || "--") + " @ " + Math.round(Number(modelData.refreshHz || 60)) + " Hz"
                    + (modelData.scale && Math.abs(modelData.scale - 1.0) > 0.01 ? (" · " + modelData.scale + "×") : "")
            }
        }

        SettingsRow {
            title: "Firmware / BIOS"
            settingKey: "about-bios"
            valueText: page.hasData ? (page.info.biosVersion || "--") : "--"
        }
    }

    // =========================================================================
    // STORAGE CARD
    // =========================================================================
    SettingsGroup {
        title: "Storage"
        visible: page.hasData && Array.isArray(page.info.disks) && page.info.disks.length > 0

        Repeater {
            model: (page.hasData && Array.isArray(page.info.disks)) ? page.info.disks : []

            delegate: SettingsRow {
                id: diskRow
                required property var modelData
                required property int index
                readonly property real pctFrac: Math.max(0.0, Math.min(1.0, (Number(diskRow.modelData.percent) || 0) / 100.0))
                readonly property color barColor: (Number(diskRow.modelData.percent) || 0) >= 88
                    ? Theme.critical
                    : ((Number(diskRow.modelData.percent) || 0) >= 72 ? Theme.amber : Theme.diskTeal)

                title: diskRow.modelData.mount === "/" ? "System Volume (/)" : diskRow.modelData.mount
                settingKey: diskRow.index === 0 ? "about-storage" : ""
                subtitle: (diskRow.modelData.device || "") + " · " + String(diskRow.modelData.fs || "").toUpperCase()

                ColumnLayout {
                    spacing: 5
                    Layout.preferredWidth: 210

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Text {
                            Layout.fillWidth: true
                            text: Number(diskRow.modelData.usedGb).toFixed(1) + " / " + Number(diskRow.modelData.totalGb).toFixed(1) + " GiB"
                            color: Qt.rgba(1, 1, 1, 0.86)
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.features: ({ "tnum": 1 })
                            horizontalAlignment: Text.AlignRight
                            textFormat: Text.PlainText
                        }

                        Text {
                            text: diskRow.modelData.percent + "%"
                            color: diskRow.barColor
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            font.features: ({ "tnum": 1 })
                            textFormat: Text.PlainText
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 5
                        radius: 2.5
                        color: Qt.rgba(1, 1, 1, 0.10)
                        clip: true
                        antialiasing: true

                        Rectangle {
                            height: parent.height
                            width: Math.max(4, Math.round(parent.width * diskRow.pctFrac))
                            radius: 2.5
                            color: diskRow.barColor
                            antialiasing: true
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // BATTERY HEALTH CARD
    // =========================================================================
    SettingsGroup {
        title: "Battery Health"
        visible: page.bat !== null

        SettingsRow {
            title: "Maximum Capacity"
            settingKey: "about-battery"
            subtitle: page.bat ? ("Battery " + page.bat.name + " · Current vs. Design Capacity") : ""
            valueText: (page.bat && page.bat.healthPercent >= 0) ? (page.bat.healthPercent.toFixed(1) + "%") : "--"
            valueColor: page.bat ? page.batteryHealthColor(page.bat.healthPercent) : Theme.textMuted
        }

        SettingsRow {
            title: "Cycle Count"
            valueText: (page.bat && page.bat.cycleCount >= 0) ? String(page.bat.cycleCount) : "Unavailable"
        }

        SettingsRow {
            title: "Energy Capacity"
            valueText: (page.bat && page.bat.designWh > 0)
                ? (page.bat.currentWh.toFixed(2) + " Wh / " + page.bat.designWh.toFixed(2) + " Wh design")
                : "--"
        }

        SettingsRow {
            title: "Power Status"
            valueText: {
                if (!page.bat) return "--";
                let s = page.bat.status + " (" + page.bat.capacity + "%)";
                if (page.bat.pluggedIn && page.bat.adapterWatts > 0) {
                    s += " · " + page.bat.adapterWatts + " W USB-C PD";
                }
                return s;
            }
        }
    }

    // =========================================================================
    // SOFTWARE & VERSIONS CARD
    // =========================================================================
    SettingsGroup {
        title: "Software & Versions"

        SettingsRow {
            title: "Operating System"
            settingKey: "about-os"
            valueText: page.hasData ? (page.info.osName + " (" + page.info.arch + ")") : "--"
        }

        SettingsRow {
            title: "Kernel"
            settingKey: "about-kernel"
            copyable: true
            valueText: page.hasData ? (page.info.kernel || "--") : "--"
        }

        SettingsRow {
            title: "Hyprland"
            settingKey: "about-hyprland"
            valueText: page.hasData ? (page.info.hyprlandVersion || "--") : "--"
        }

        SettingsRow {
            title: "Quickshell"
            settingKey: "about-quickshell"
            valueText: page.hasData ? (page.info.quickshellVersion || "--") : "--"
        }

        SettingsRow {
            title: "Reticle Commit"
            settingKey: "about-version"
            copyable: true
            copyPayload: page.hasData ? (page.info.gitCommit || "") : ""
            valueText: page.hasData
                ? ((page.info.reticleVersion || "v0.9") + " · " + (page.info.gitCommit || "--") + " (" + (page.info.gitBranch || "--") + ")")
                : "--"
        }

        SettingsRow {
            title: "Uptime"
            valueText: page.hasData ? (page.info.uptime || "--") : "--"
        }

        SettingsRow {
            title: "Local IP"
            settingKey: "about-ip"
            copyable: true
            valueText: page.hasData ? (page.info.localIp || "--") : "--"
        }
    }

    // =========================================================================
    // CONFIG HEALTH & REPRODUCIBILITY CARD
    // =========================================================================
    SettingsGroup {
        title: "Config Health & Reproducibility"

        // 1. Config Sync Status
        SettingsRow {
            title: "Config Sync Status"
            settingKey: "system-sync"
            subtitle: {
                if (page.syncError.length > 0) return page.syncError;
                if (page.syncChecked) {
                    return page.syncOk
                        ? (page.syncOkCount + " managed targets verified against repository")
                        : (page.syncOkCount + " synced · " + page.syncDriftCount + (page.syncDriftCount === 1 ? " drift item" : " drift items"));
                }
                return "Compare live Hyprland, theme, and system targets against repo";
            }

            RowLayout {
                spacing: 8

                Rectangle {
                    visible: page.syncChecked
                    Layout.preferredWidth: syncStatusTxt.implicitWidth + 16
                    Layout.preferredHeight: 24
                    radius: 12
                    color: page.syncOk
                        ? Theme.accentSurface(Theme.positive, 0.18)
                        : Theme.accentSurface(Theme.amber, 0.18)
                    antialiasing: true

                    Text {
                        id: syncStatusTxt
                        anchors.centerIn: parent
                        text: page.syncOk
                            ? "All configs synced"
                            : (page.syncDriftCount + (page.syncDriftCount === 1 ? " drift item" : " drift items"))
                        color: page.syncOk ? Theme.positive : Theme.amber
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        font.features: ({ "tnum": 1 })
                        textFormat: Text.PlainText
                    }
                }

                SettingsPillButton {
                    enabled: !page.syncLoading
                    opacity: enabled ? 1.0 : 0.55
                    label: page.syncLoading ? "Checking..." : "Check Sync"
                    onTriggered: page.runSyncDiff()
                }
            }
        }

        // Compact Drift List (shown when driftCount > 0)
        Item {
            visible: page.syncChecked && page.syncDriftCount > 0 && page.syncDriftItems.length > 0
            Layout.fillWidth: true
            implicitHeight: visible ? (driftCol.implicitHeight + 18) : 0

            ColumnLayout {
                id: driftCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                anchors.topMargin: 8
                spacing: 6

                Repeater {
                    model: page.syncDriftItems

                    delegate: RowLayout {
                        id: driftRow
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: 8

                        Rectangle {
                            Layout.preferredWidth: driftBadgeTxt.implicitWidth + 12
                            Layout.preferredHeight: 20
                            radius: 6
                            color: (driftRow.modelData.status === "MISS" || driftRow.modelData.status === "STALE")
                                ? Theme.accentSurface(Theme.critical, 0.18)
                                : Theme.accentSurface(Theme.amber, 0.18)
                            antialiasing: true

                            Text {
                                id: driftBadgeTxt
                                anchors.centerIn: parent
                                text: String(driftRow.modelData.status || "DRIFT")
                                color: (driftRow.modelData.status === "MISS" || driftRow.modelData.status === "STALE")
                                    ? Theme.critical
                                    : Theme.amber
                                font.family: Theme.monoFontFamily
                                font.pixelSize: 9
                                font.weight: Font.Bold
                                textFormat: Text.PlainText
                            }
                        }

                        Text {
                            text: String(driftRow.modelData.id || "")
                            color: Qt.rgba(1, 1, 1, 0.90)
                            font.family: Theme.monoFontFamily
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            textFormat: Text.PlainText
                        }

                        Text {
                            Layout.fillWidth: true
                            text: String(driftRow.modelData.detail || "")
                            color: Qt.rgba(1, 1, 1, 0.50)
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            elide: Text.ElideMiddle
                            textFormat: Text.PlainText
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

        // 2. Export Config Backup
        SettingsRow {
            title: "Export Config Backup"
            settingKey: "system-backup"
            subtitle: page.backupError.length > 0
                ? page.backupError
                : "Archive ~/.config/reticle/ and active Hyprland Lua configs into ~/reticle-backup-*.tar.gz"

            SettingsPillButton {
                primary: true
                enabled: !page.backupLoading
                opacity: enabled ? 1.0 : 0.55
                label: page.backupLoading ? "Exporting..." : "Export Backup"
                onTriggered: page.runBackup()
            }
        }

        // Backup Archive Result Strip
        Item {
            visible: page.backupPath.length > 0
            Layout.fillWidth: true
            implicitHeight: visible ? (backupResultRow.implicitHeight + 16) : 0

            RowLayout {
                id: backupResultRow
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                anchors.topMargin: 6
                spacing: 8

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        Layout.fillWidth: true
                        text: page.backupPath
                        color: Theme.positive
                        font.family: Theme.monoFontFamily
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        elide: Text.ElideMiddle
                        textFormat: Text.PlainText
                    }

                    Text {
                        Layout.fillWidth: true
                        text: page.backupFileCount + " files · " + page.formatBytes(page.backupSizeBytes)
                        color: Qt.rgba(1, 1, 1, 0.52)
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.features: ({ "tnum": 1 })
                        textFormat: Text.PlainText
                    }
                }

                SettingsPillButton {
                    label: page.copiedBackupPath ? "Copied" : "Copy Path"
                    onTriggered: {
                        page.copyText(page.backupPath);
                        page.copiedBackupPath = true;
                        copyBackupResetTimer.restart();
                    }
                }

                SettingsPillButton {
                    enabled: page.backupFolder.length > 0
                    opacity: enabled ? 1.0 : 0.45
                    label: "Open Folder"
                    onTriggered: {
                        if (page.backupFolder.length > 0) {
                            Quickshell.execDetached(["xdg-open", page.backupFolder]);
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

        // 3. Diagnostics & Repository
        SettingsRow {
            title: "Diagnostics & Repository"
            settingKey: "system-tools"
            subtitle: page.repoPath.length > 0 ? page.repoPath : "Validate live Hyprland configuration or inspect Reticle source"

            RowLayout {
                spacing: 8

                SettingsPillButton {
                    enabled: !page.configErrorsLoading
                    opacity: enabled ? 1.0 : 0.55
                    label: page.configErrorsLoading ? "Checking..." : "Check hyprctl configerrors"
                    onTriggered: page.runConfigErrors()
                }

                SettingsPillButton {
                    enabled: page.repoPath.length > 0
                    opacity: enabled ? 1.0 : 0.45
                    label: "Open Repo"
                    onTriggered: {
                        if (page.repoPath.length > 0) {
                            Quickshell.execDetached(["xdg-open", page.repoPath]);
                        }
                    }
                }
            }
        }

        // Inline hyprctl configerrors output
        Item {
            visible: page.configErrorsChecked || page.configErrorsError.length > 0
            Layout.fillWidth: true
            implicitHeight: visible ? (cfgErrCol.implicitHeight + 18) : 0

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                anchors.top: parent.top
                height: 1
                color: Qt.rgba(1, 1, 1, 0.07)
            }

            ColumnLayout {
                id: cfgErrCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                anchors.topMargin: 10
                spacing: 6

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    visible: page.configErrorsError.length === 0

                    Rectangle {
                        Layout.preferredWidth: cfgErrPillTxt.implicitWidth + 16
                        Layout.preferredHeight: 22
                        radius: 11
                        color: page.hasConfigErrors
                            ? Theme.accentSurface(Theme.critical, 0.18)
                            : Theme.accentSurface(Theme.positive, 0.18)
                        antialiasing: true

                        Text {
                            id: cfgErrPillTxt
                            anchors.centerIn: parent
                            text: page.hasConfigErrors
                                ? (page.configErrorLines.length + (page.configErrorLines.length === 1 ? " config error" : " config errors"))
                                : "Zero config errors"
                            color: page.hasConfigErrors ? Theme.critical : Theme.positive
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            font.features: ({ "tnum": 1 })
                            textFormat: Text.PlainText
                        }
                    }
                }

                Text {
                    visible: page.configErrorsError.length > 0
                    Layout.fillWidth: true
                    text: page.configErrorsError
                    color: Theme.amber
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    wrapMode: Text.WordWrap
                    textFormat: Text.PlainText
                }

                Repeater {
                    model: page.hasConfigErrors ? page.configErrorLines : []

                    delegate: Text {
                        required property string modelData
                        Layout.fillWidth: true
                        text: modelData
                        color: Theme.critical
                        font.family: Theme.monoFontFamily
                        font.pixelSize: 11
                        wrapMode: Text.WordWrap
                        textFormat: Text.PlainText
                    }
                }
            }
        }
    }
}
