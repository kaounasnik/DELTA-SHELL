import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import "../../core"
import "../../services"
import "../components"

ColumnLayout {
    id: page

    property Item overlayHost: null
    property bool copiedSpec: false

    readonly property var info: SettingsService.systemAbout
    readonly property bool hasData: info !== null && info !== undefined
    readonly property var bat: (hasData && info.battery && info.battery.present) ? info.battery : null

    Layout.fillWidth: true
    spacing: 20

    Timer {
        id: copySpecResetTimer
        interval: 1600
        repeat: false
        onTriggered: page.copiedSpec = false
    }

    function formatNumber(n) {
        const val = Number(n);
        if (!isFinite(val)) return "--";
        return Math.round(val).toString().replace(/\B(?=(\d{3})+(?!\d))/g, ",");
    }

    function formatSpecMarkdown() {
        if (!hasData) return "";
        const lines = [
            "Device: " + (info.hostname || SettingsService.hostname) + " (" + (info.deviceModel || "Linux PC") + ")",
            "OS: " + (info.osName || "Linux") + " (" + (info.arch || "") + ")",
            "Kernel: " + (info.kernel || "--"),
            "Compositor: " + (info.desktop || "Hyprland"),
            "Shell: " + (info.quickshellVersion || "Quickshell") + " / " + (info.shell || ""),
            "CPU: " + (info.cpuModel || "--") + " (" + info.cpuCores + "C/" + info.cpuThreads + "T @ " + (info.cpuMaxMhz / 1000.0).toFixed(2) + " GHz)",
            "GPU: " + (Array.isArray(info.gpus) && info.gpus.length > 0 ? info.gpus.join(", ") : "--"),
            "Memory: " + info.memoryUsedGb + " / " + info.memoryTotalGb + " GiB (" + info.memoryPercent + "%)",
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

    function batteryHealthColor(pct) {
        const v = Number(pct);
        if (!isFinite(v) || v < 0) return Theme.textMuted;
        if (v >= 80) return Theme.positive;
        if (v >= 60) return Theme.amber;
        return Theme.critical;
    }

    // =========================================================================
    // HERO DEVICE HEADER CARD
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

            // Stylized Laptop / Workstation Vector Glyph
            Rectangle {
                Layout.preferredWidth: 68
                Layout.preferredHeight: 68
                radius: 16
                color: Qt.rgba(1, 1, 1, 0.06)
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.10)
                antialiasing: true

                Shape {
                    anchors.centerIn: parent
                    width: 44
                    height: 44
                    preferredRendererType: Shape.CurveRenderer
                    antialiasing: true

                    // Display screen fill (subtle deep slate)
                    ShapePath {
                        fillColor: Qt.rgba(0.04, 0.52, 1.0, 0.16)
                        strokeColor: "#E5E5EA"
                        strokeWidth: 2.0
                        joinStyle: ShapePath.RoundJoin
                        startX: 7; startY: 8
                        PathLine { x: 37; y: 8 }
                        PathLine { x: 37; y: 29 }
                        PathLine { x: 7; y: 29 }
                        PathLine { x: 7; y: 8 }
                    }

                    // Dynamic Island miniature pill inside laptop screen
                    ShapePath {
                        fillColor: "#000000"
                        strokeColor: "transparent"
                        startX: 17; startY: 11
                        PathLine { x: 27; y: 11 }
                        PathLine { x: 27; y: 13.4 }
                        PathLine { x: 17; y: 13.4 }
                        PathLine { x: 17; y: 11 }
                    }

                    // Laptop base deck OR desktop monitor stand
                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: "#AEAEB2"
                        strokeWidth: 2.5
                        capStyle: ShapePath.RoundCap
                        startX: (page.hasData && page.info.isLaptop === false) ? 16 : 3
                        startY: (page.hasData && page.info.isLaptop === false) ? 36 : 34
                        PathLine {
                            x: (page.hasData && page.info.isLaptop === false) ? 28 : 41
                            y: (page.hasData && page.info.isLaptop === false) ? 36 : 34
                        }
                    }

                    // Stand stem for desktop workstation
                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: (page.hasData && page.info.isLaptop === false) ? "#AEAEB2" : "transparent"
                        strokeWidth: 2.4
                        startX: 22; startY: 29
                        PathLine { x: 22; y: 36 }
                    }
                }
            }

            // Hostname + Device Model + OS/Hyprland Pills
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 5

                Text {
                    Layout.fillWidth: true
                    text: page.hasData ? (page.info.hostname || SettingsService.hostname) : SettingsService.hostname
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
                        : (SettingsService.aboutLoading ? "Inspecting hardware..." : "Hardware telemetry unavailable")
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
                        color: Theme.accentSurface(Theme.toggleActiveBlue, 0.18)
                        antialiasing: true

                        Text {
                            id: hyprPillTxt
                            anchors.centerIn: parent
                            text: page.hasData ? (page.info.desktop || "Hyprland") : "Hyprland"
                            color: "#64D2FF"
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            textFormat: Text.PlainText
                        }
                    }
                }
            }

            // 1-Click Copy System Spec + Refresh
            ColumnLayout {
                Layout.alignment: Qt.AlignVCenter
                spacing: 6

                Rectangle {
                    Layout.preferredWidth: copySpecLabel.implicitWidth + 24
                    Layout.preferredHeight: 30
                    radius: 8
                    color: page.copiedSpec
                        ? Theme.positive
                        : (copySpecArea.pressed
                            ? Qt.darker(Theme.toggleActiveBlue, 1.1)
                            : (copySpecArea.containsMouse ? Qt.lighter(Theme.toggleActiveBlue, 1.08) : Theme.toggleActiveBlue))
                    opacity: page.hasData ? 1.0 : 0.45
                    antialiasing: true

                    Behavior on color {
                        ColorAnimation { duration: Theme.scaledDuration(140); easing.type: Easing.OutCubic }
                    }

                    Text {
                        id: copySpecLabel
                        anchors.centerIn: parent
                        text: page.copiedSpec ? "Spec Copied" : "Copy System Spec"
                        color: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        textFormat: Text.PlainText
                    }

                    MouseArea {
                        id: copySpecArea
                        anchors.fill: parent
                        enabled: page.hasData
                        hoverEnabled: true
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: {
                            SettingsService.copyToClipboard(page.formatSpecMarkdown());
                            page.copiedSpec = true;
                            copySpecResetTimer.restart();
                        }
                    }
                }

                Rectangle {
                    Layout.alignment: Qt.AlignRight
                    Layout.preferredWidth: refreshAboutTxt.implicitWidth + 20
                    Layout.preferredHeight: 24
                    radius: 6
                    color: refreshAboutArea.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.06)
                    antialiasing: true

                    Text {
                        id: refreshAboutTxt
                        anchors.centerIn: parent
                        text: SettingsService.aboutLoading ? "Refreshing..." : "Refresh"
                        color: Qt.rgba(1, 1, 1, 0.72)
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.weight: Font.Medium
                        textFormat: Text.PlainText
                    }

                    MouseArea {
                        id: refreshAboutArea
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: !SettingsService.aboutLoading
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: SettingsService.refreshSystemAbout()
                    }
                }
            }
        }
    }

    // =========================================================================
    // HARDWARE GROUP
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

        // Memory row with crisp inline utilization bar
        SettingsRow {
            title: "Memory"
            settingKey: "about-memory"
            subtitle: (page.hasData && page.info.swapTotalGb > 0)
                ? ("Swap: " + page.info.swapUsedGb.toFixed(1) + " / " + page.info.swapTotalGb.toFixed(1) + " GiB")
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
                            ? (page.info.memoryUsedGb.toFixed(1) + " / " + page.info.memoryTotalGb.toFixed(1) + " GiB")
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
    // STORAGE GROUP
    // =========================================================================
    SettingsGroup {
        title: "Storage"
        visible: page.hasData && Array.isArray(page.info.disks) && page.info.disks.length > 0

        Repeater {
            model: (page.hasData && Array.isArray(page.info.disks)) ? page.info.disks : []

            delegate: SettingsRow {
                required property var modelData
                required property int index
                readonly property real pctFrac: Math.max(0.0, Math.min(1.0, (Number(modelData.percent) || 0) / 100.0))
                readonly property color barColor: (Number(modelData.percent) || 0) >= 88
                    ? Theme.critical
                    : ((Number(modelData.percent) || 0) >= 72 ? Theme.amber : Theme.diskTeal)

                title: modelData.mount === "/" ? "System Volume (/)" : modelData.mount
                settingKey: index === 0 ? "about-storage" : ""
                subtitle: (modelData.device || "") + " · " + String(modelData.fs || "").toUpperCase()

                ColumnLayout {
                    spacing: 5
                    Layout.preferredWidth: 210

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Text {
                            Layout.fillWidth: true
                            text: Number(modelData.usedGb).toFixed(1) + " / " + Number(modelData.totalGb).toFixed(1) + " GiB"
                            color: Qt.rgba(1, 1, 1, 0.86)
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.features: ({ "tnum": 1 })
                            horizontalAlignment: Text.AlignRight
                            textFormat: Text.PlainText
                        }

                        Text {
                            text: modelData.percent + "%"
                            color: barColor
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
                            width: Math.max(4, Math.round(parent.width * pctFrac))
                            radius: 2.5
                            color: barColor
                            antialiasing: true
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // BATTERY HEALTH GROUP (SHOWN STRICTLY WHEN BAT* EXISTS)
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
    // SOFTWARE & ENVIRONMENT GROUP
    // =========================================================================
    SettingsGroup {
        title: "Software & Environment"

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
            title: "Compositor"
            valueText: page.hasData ? (page.info.desktop || "--") : "--"
        }

        SettingsRow {
            title: "Quickshell"
            valueText: page.hasData ? (page.info.quickshellVersion || "--") : "--"
        }

        SettingsRow {
            title: "User Shell"
            valueText: page.hasData ? (page.info.shell || "--") : "--"
        }

        SettingsRow {
            title: "Installed Packages"
            valueText: (page.hasData && page.info.packagesCount > 0)
                ? (page.formatNumber(page.info.packagesCount) + " (pacman)")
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
}
