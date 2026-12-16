import QtQuick
import QtQuick.Layouts
import "../../core"
import "../../components"
import "../../services"

ColumnLayout {
    id: page

    Layout.fillWidth: true
    spacing: 16

    KeybindsReferenceView {
        Layout.fillWidth: true
        showOpenConfigButton: true
        highlightedKey: SettingsService.highlightedSettingKey
    }
}
