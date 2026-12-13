import QtQuick
import QtQuick.Layouts
import "../../core"
import "../../services"
import "../components"

ColumnLayout {
    id: page

    property Item overlayHost: null

    readonly property var appCategories: [
        { key: "browser", label: "Web Browser", settingKey: "app-browser" },
        { key: "terminal", label: "Terminal", settingKey: "app-terminal" },
        { key: "fileManager", label: "File Manager", settingKey: "app-filemanager" },
        { key: "editor", label: "Code & Text Editor", settingKey: "app-editor" },
        { key: "imageViewer", label: "Image Viewer", settingKey: "app-image" },
        { key: "videoPlayer", label: "Video Player", settingKey: "app-video" },
        { key: "audioPlayer", label: "Audio Player", settingKey: "app-audio" },
        { key: "pdfViewer", label: "PDF Viewer", settingKey: "app-pdf" }
    ]

    Layout.fillWidth: true
    spacing: 20

    function optionsFor(catKey) {
        const list = (SettingsService.defaultAppCategories && SettingsService.defaultAppCategories[catKey])
            ? SettingsService.defaultAppCategories[catKey]
            : [];
        const opts = [];
        for (let i = 0; i < list.length; ++i) {
            opts.push({
                value: list[i].id,
                label: list[i].name
            });
        }
        return opts;
    }

    function currentIdFor(catKey) {
        const entry = SettingsService.resolvedDefaultApps ? SettingsService.resolvedDefaultApps[catKey] : null;
        return (entry && entry.id) ? String(entry.id) : "";
    }

    function currentExecFor(catKey) {
        const entry = SettingsService.resolvedDefaultApps ? SettingsService.resolvedDefaultApps[catKey] : null;
        return (entry && entry.exec) ? String(entry.exec) : "";
    }

    SettingsGroup {
        title: "Core Applications"
        footerText: "Individual file extension associations remain managed by Dolphin."

        headerAction: [
            Rectangle {
                Layout.preferredWidth: rescanTxt.implicitWidth + 16
                Layout.preferredHeight: 22
                radius: 6
                color: rescanArea.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.06)
                antialiasing: true

                Text {
                    id: rescanTxt
                    anchors.centerIn: parent
                    text: SettingsService.defaultAppsLoading ? "Scanning..." : "Rescan Apps"
                    color: Qt.rgba(1, 1, 1, 0.72)
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.weight: Font.Medium
                    textFormat: Text.PlainText
                }

                MouseArea {
                    id: rescanArea
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: !SettingsService.defaultAppsLoading
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: SettingsService.refreshDefaultApps()
                }
            }
        ]

        Repeater {
            model: page.appCategories

            delegate: SettingsRow {
                required property var modelData
                required property int index

                readonly property var opts: page.optionsFor(modelData.key)
                readonly property string curId: page.currentIdFor(modelData.key)
                readonly property string curExec: page.currentExecFor(modelData.key)

                title: modelData.label
                settingKey: modelData.settingKey
                subtitle: curExec.length > 0 ? curExec : (opts.length === 0 ? "No installed apps detected" : "")
                isLastInGroup: index === page.appCategories.length - 1

                leading: [
                    SettingsCategoryIcon {
                        kind: modelData.key
                        badgeSize: 26
                    }
                ]

                SettingsDropdown {
                    overlayHost: page.overlayHost
                    options: opts
                    currentValue: curId
                    placeholder: SettingsService.defaultAppsLoading ? "Scanning..." : "Not Set"
                    enabled: opts.length > 0 && !SettingsService.defaultAppsLoading
                    buttonWidth: 214
                    onActivated: desktopId => SettingsService.setDefaultApp(modelData.key, desktopId)
                }
            }
        }
    }
}
