import QtQuick
import QtQuick.Layouts
import "../../core"
import "../../services"
import "../components"

ColumnLayout {
    id: page

    property Item overlayHost: null

    Layout.fillWidth: true
    spacing: 20

    // =========================================================================
    // LIVE FORMAT PREVIEW CARD (UPDATES IMMEDIATELY ON EVERY CHANGE)
    // =========================================================================
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: previewRow.implicitHeight + 32
        radius: 14
        color: Qt.rgba(1, 1, 1, 0.045)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.08)
        antialiasing: true

        RowLayout {
            id: previewRow
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: 20
            anchors.rightMargin: 20
            spacing: 16

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 3

                Text {
                    text: SystemService.timeMinimal
                    color: "#FFFFFF"
                    font.family: Theme.fontFamily
                    font.pixelSize: 28
                    font.weight: Font.Bold
                    font.features: ({ "tnum": 1 })
                    textFormat: Text.PlainText
                }

                Text {
                    text: SystemService.dateLong + "  ·  " + SystemService.dateShort
                    color: Qt.rgba(1, 1, 1, 0.58)
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    font.features: ({ "tnum": 1 })
                    textFormat: Text.PlainText
                }
            }

            // Live sample measurement chips
            ColumnLayout {
                Layout.alignment: Qt.AlignVCenter
                spacing: 6

                Rectangle {
                    Layout.alignment: Qt.AlignRight
                    implicitWidth: sampleTempTxt.implicitWidth + 18
                    implicitHeight: 24
                    radius: 12
                    color: Qt.rgba(1, 1, 1, 0.07)
                    antialiasing: true

                    Text {
                        id: sampleTempTxt
                        anchors.centerIn: parent
                        text: "Sample: " + SettingsService.formatTemp(21, true) + " · " + SettingsService.formatWind(18)
                        color: Qt.rgba(1, 1, 1, 0.84)
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        font.features: ({ "tnum": 1 })
                        textFormat: Text.PlainText
                    }
                }

                Text {
                    Layout.alignment: Qt.AlignRight
                    text: SettingsService.unitSystem === "imperial" ? "Imperial Units" : "Metric Units"
                    color: Qt.rgba(1, 1, 1, 0.44)
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    textFormat: Text.PlainText
                }
            }
        }
    }

    // =========================================================================
    // TIME & DATE GROUP
    // =========================================================================
    SettingsGroup {
        title: "Time & Date"
        footerText: "Changes apply immediately to the Dynamic Island Clock and Weather forecast."

        SettingsRow {
            title: "24-Hour Time"
            settingKey: "region-24h"
            subtitle: "Display clock in 24-hour format (e.g. 17:45 instead of 5:45 PM)"

            SettingsToggle {
                checked: SettingsService.use24HourClock
                onToggled: next => SettingsService.setUse24HourClock(next)
            }
        }

        SettingsRow {
            title: "Show Seconds"
            settingKey: "region-seconds"
            subtitle: "Include live seconds in the minimal Dynamic Island clock pill"

            SettingsToggle {
                checked: SettingsService.showClockSeconds
                onToggled: next => SettingsService.setShowClockSeconds(next)
            }
        }

        SettingsRow {
            title: "Date Format"
            settingKey: "region-date-format"
            subtitle: "Short numeric date order"

            SettingsDropdown {
                overlayHost: page.overlayHost
                buttonWidth: 196
                currentValue: SettingsService.dateFormat
                options: [
                    { value: "dmy", label: "DD/MM/YYYY" },
                    { value: "mdy", label: "MM/DD/YYYY" },
                    { value: "iso", label: "YYYY-MM-DD (ISO)" }
                ]
                onActivated: val => SettingsService.setDateFormat(val)
            }
        }

        SettingsRow {
            title: "Timezone"
            settingKey: "region-timezone"
            subtitle: SettingsService.timezone.length > 0 ? SettingsService.timezone : "Detecting timezone..."

            Rectangle {
                implicitWidth: ntpBadgeTxt.implicitWidth + 16
                implicitHeight: 22
                radius: 11
                color: SettingsService.ntpSynchronized
                    ? Theme.accentSurface(Theme.positive, 0.18)
                    : Qt.rgba(1, 1, 1, 0.08)
                antialiasing: true

                Text {
                    id: ntpBadgeTxt
                    anchors.centerIn: parent
                    text: SettingsService.ntpSynchronized ? "NTP Synced" : "Local Clock"
                    color: SettingsService.ntpSynchronized ? Theme.positive : Qt.rgba(1, 1, 1, 0.62)
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.weight: Font.DemiBold
                    textFormat: Text.PlainText
                }
            }
        }
    }

    // =========================================================================
    // MEASUREMENT UNITS GROUP
    // =========================================================================
    SettingsGroup {
        title: "Measurement Units"

        SettingsRow {
            title: "Unit System"
            settingKey: "region-unit-system"
            subtitle: "Switches default temperature and wind speed presets together"

            SettingsSegmentedControl {
                options: [
                    { value: "metric", label: "Metric" },
                    { value: "imperial", label: "Imperial" }
                ]
                currentValue: SettingsService.unitSystem
                segmentMinWidth: 82
                onSelected: val => SettingsService.setUnitSystem(val)
            }
        }

        SettingsRow {
            title: "Temperature"
            settingKey: "region-temp-unit"
            subtitle: "Used by Weather island and system forecasts"

            SettingsSegmentedControl {
                options: [
                    { value: "C", label: "°C" },
                    { value: "F", label: "°F" }
                ]
                currentValue: SettingsService.tempUnit
                segmentMinWidth: 64
                onSelected: val => SettingsService.setTempUnit(val)
            }
        }

        SettingsRow {
            title: "Wind Speed"
            settingKey: "region-wind-unit"
            subtitle: "Override wind speed unit independently"

            SettingsSegmentedControl {
                options: [
                    { value: "km/h", label: "km/h" },
                    { value: "m/s", label: "m/s" },
                    { value: "mph", label: "mph" }
                ]
                currentValue: SettingsService.windUnit
                segmentMinWidth: 56
                onSelected: val => SettingsService.setWindUnit(val)
            }
        }
    }
}
