import QtQuick
import "../core"

Text {
    id: glyphItem

    property string glyph: ""
    property int size: Theme.fontMd

    text: glyph
    color: Theme.textPrimary
    font.family: Theme.fontFamily
    font.pixelSize: size
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter
    renderType: Text.NativeRendering
    textFormat: Text.PlainText
}
