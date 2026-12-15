import QtQuick
import QtQuick.Layouts
import "../../core"

ColumnLayout {
    id: group

    property string title: ""
    property string footerText: ""
    default property alias content: rowsColumn.data
    property alias headerAction: headerActionSlot.data

    Layout.fillWidth: true
    spacing: 8

    function _syncDividers() {
        const kids = rowsColumn.children;
        let lastVisible = null;
        for (let i = 0; i < kids.length; ++i) {
            const child = kids[i];
            if (child && child.visible && child.hasOwnProperty("isLastInGroup")) {
                child.isLastInGroup = false;
                lastVisible = child;
            }
        }
        if (lastVisible) {
            lastVisible.isLastInGroup = true;
        }
    }

    // Section title + optional right-side header action (clean macOS Sequoia style)
    RowLayout {
        visible: group.title.length > 0 || headerActionSlot.children.length > 0
        Layout.fillWidth: true
        Layout.leftMargin: 4
        Layout.rightMargin: 4
        spacing: 8

        Text {
            visible: group.title.length > 0
            text: group.title
            color: Qt.rgba(1, 1, 1, 0.58)
            font.family: Theme.fontFamily
            font.pixelSize: 12
            font.weight: Font.DemiBold
            textFormat: Text.PlainText
        }

        Item { Layout.fillWidth: true }

        RowLayout {
            id: headerActionSlot
            spacing: 8
        }
    }

    // Frosted grouped inset container (rgba(255,255,255,0.045) + 1px hairline border)
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: rowsColumn.implicitHeight
        radius: 12
        color: Qt.rgba(1, 1, 1, 0.045)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.07)
        antialiasing: true

        ColumnLayout {
            id: rowsColumn
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            spacing: 0

            onChildrenChanged: Qt.callLater(group._syncDividers)
            Component.onCompleted: Qt.callLater(group._syncDividers)
        }
    }

    // Quiet optional footer caption
    Text {
        visible: group.footerText.length > 0
        Layout.fillWidth: true
        Layout.leftMargin: 4
        Layout.rightMargin: 4
        text: group.footerText
        color: Qt.rgba(1, 1, 1, 0.42)
        font.family: Theme.fontFamily
        font.pixelSize: 11
        font.weight: Font.Normal
        wrapMode: Text.WordWrap
        textFormat: Text.PlainText
    }
}
