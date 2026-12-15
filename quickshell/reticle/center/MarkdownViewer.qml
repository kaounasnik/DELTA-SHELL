import QtQuick
import QtQuick.Layouts
import "../core"
import "../services"

// Clean scrollable frosted Markdown block renderer (headings, lists, inline code,
// fenced code blocks, blockquotes, horizontal rules, and clickable external links).
ColumnLayout {
    id: mdRoot

    property string markdownText: ""
    readonly property var blocks: parseBlocks(markdownText)

    spacing: 10

    function escapeHtml(raw) {
        return String(raw || "")
            .replace(/&/g, "&amp;")
            .replace(/</g, "&lt;")
            .replace(/>/g, "&gt;")
            .replace(/"/g, "&quot;");
    }

    function formatInline(raw) {
        let s = escapeHtml(raw);

        // Protect inline code spans first so inner markdown characters are untouched
        const codeTokens = [];
        s = s.replace(/`([^`]+)`/g, (_, inner) => {
            const idx = codeTokens.length;
            codeTokens.push(
                "<span style=\"background-color:rgba(255,255,255,0.11);color:#64D2FF;font-family:'"
                + Theme.fontFamily + "';\">&nbsp;" + inner + "&nbsp;</span>"
            );
            return "@@CODE" + idx + "@@";
        });

        // Links: [label](url)
        s = s.replace(/\[([^\]]+)\]\((https?:\/\/[^\s)]+|mailto:[^\s)]+)\)/g, (_, label, url) => {
            return "<a href=\"" + url + "\" style=\"color:#0A84FF;text-decoration:none;\">" + label + "</a>";
        });

        // Bold **text** and __text__
        s = s.replace(/\*\*([^*]+)\*\*/g, "<b style=\"color:#FFFFFF;\">$1</b>");
        s = s.replace(/__([^_]+)__/g, "<b style=\"color:#FFFFFF;\">$1</b>");

        // Italic *text*
        s = s.replace(/(^|[\s(])\*([^*\n]+)\*(?=[\s).,!?:;]|$)/g, "$1<i>$2</i>");

        // Restore inline code spans
        for (let i = 0; i < codeTokens.length; ++i) {
            s = s.replace("@@CODE" + i + "@@", codeTokens[i]);
        }
        return s;
    }

    function parseBlocks(src) {
        const lines = String(src || "").replace(/\r\n/g, "\n").split("\n");
        const out = [];
        let i = 0;
        let paraBuf = [];

        function flushPara() {
            if (paraBuf.length === 0) return;
            const joined = paraBuf.join(" ").trim();
            if (joined.length > 0) {
                out.push({ type: "p", text: joined });
            }
            paraBuf = [];
        }

        while (i < lines.length) {
            const raw = lines[i];
            const trimmed = raw.trim();

            // Fenced code block
            if (trimmed.indexOf("```") === 0) {
                flushPara();
                const lang = trimmed.slice(3).trim();
                const codeLines = [];
                i++;
                while (i < lines.length && lines[i].trim().indexOf("```") !== 0) {
                    codeLines.push(lines[i]);
                    i++;
                }
                if (i < lines.length) i++;
                out.push({ type: "code", lang: lang, text: codeLines.join("\n") });
                continue;
            }

            if (trimmed.length === 0) {
                flushPara();
                i++;
                continue;
            }

            // Horizontal rule
            if (/^(-{3,}|\*{3,}|_{3,})$/.test(trimmed)) {
                flushPara();
                out.push({ type: "hr", text: "" });
                i++;
                continue;
            }

            // Headings (#, ##, ###)
            const hMatch = trimmed.match(/^(#{1,3})\s+(.+)$/);
            if (hMatch) {
                flushPara();
                out.push({ type: "h" + hMatch[1].length, text: hMatch[2].trim() });
                i++;
                continue;
            }

            // Blockquote
            if (trimmed.indexOf("> ") === 0) {
                flushPara();
                out.push({ type: "quote", text: trimmed.slice(2).trim() });
                i++;
                continue;
            }

            // Bullet or numbered list item
            const bulletMatch = raw.match(/^(\s*)[-*+]\s+(.+)$/);
            if (bulletMatch) {
                flushPara();
                out.push({
                    type: "bullet",
                    indent: Math.min(2, Math.floor(bulletMatch[1].length / 2)),
                    marker: "•",
                    text: bulletMatch[2].trim()
                });
                i++;
                continue;
            }

            const numMatch = raw.match(/^(\s*)(\d+)\.\s+(.+)$/);
            if (numMatch) {
                flushPara();
                out.push({
                    type: "bullet",
                    indent: Math.min(2, Math.floor(numMatch[1].length / 2)),
                    marker: numMatch[2] + ".",
                    text: numMatch[3].trim()
                });
                i++;
                continue;
            }

            paraBuf.push(trimmed);
            i++;
        }
        flushPara();
        return out;
    }

    Repeater {
        model: mdRoot.blocks

        delegate: Item {
            id: blockWrap
            required property var modelData

            Layout.fillWidth: true
            Layout.preferredHeight: blockLoader.item ? blockLoader.item.implicitHeight : 0

            Loader {
                id: blockLoader
                width: parent.width
                sourceComponent: {
                    switch (blockWrap.modelData.type) {
                    case "h1": return h1Comp;
                    case "h2": return h2Comp;
                    case "h3": return h3Comp;
                    case "code": return codeComp;
                    case "bullet": return bulletComp;
                    case "quote": return quoteComp;
                    case "hr": return hrComp;
                    default: return paraComp;
                    }
                }
                onLoaded: {
                    if (item && item.hasOwnProperty("block")) {
                        item.block = blockWrap.modelData;
                    }
                }
            }
        }
    }

    Component {
        id: h1Comp
        ColumnLayout {
            property var block: ({})
            spacing: 6
            Text {
                Layout.fillWidth: true
                Layout.topMargin: 4
                text: mdRoot.formatInline(block.text)
                textFormat: Text.RichText
                color: "#FFFFFF"
                font.family: Theme.fontFamily
                font.pixelSize: 20
                font.weight: Font.Bold
                wrapMode: Text.WordWrap
                onLinkActivated: link => CenterService.openUrl(link)
            }
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: Qt.rgba(1, 1, 1, 0.10)
            }
        }
    }

    Component {
        id: h2Comp
        Text {
            property var block: ({})
            topPadding: 8
            text: mdRoot.formatInline(block.text)
            textFormat: Text.RichText
            color: "#FFFFFF"
            font.family: Theme.fontFamily
            font.pixelSize: 15
            font.weight: Font.DemiBold
            wrapMode: Text.WordWrap
            onLinkActivated: link => CenterService.openUrl(link)
        }
    }

    Component {
        id: h3Comp
        Text {
            property var block: ({})
            topPadding: 4
            text: mdRoot.formatInline(block.text)
            textFormat: Text.RichText
            color: Qt.rgba(1, 1, 1, 0.90)
            font.family: Theme.fontFamily
            font.pixelSize: 13
            font.weight: Font.DemiBold
            wrapMode: Text.WordWrap
            onLinkActivated: link => CenterService.openUrl(link)
        }
    }

    Component {
        id: paraComp
        Text {
            property var block: ({})
            text: mdRoot.formatInline(block.text)
            textFormat: Text.RichText
            color: Qt.rgba(1, 1, 1, 0.78)
            font.family: Theme.fontFamily
            font.pixelSize: 12
            lineHeight: 1.45
            wrapMode: Text.WordWrap
            onLinkActivated: link => CenterService.openUrl(link)
        }
    }

    Component {
        id: bulletComp
        RowLayout {
            property var block: ({})
            spacing: 8

            Item {
                Layout.preferredWidth: (block.indent || 0) * 14
                Layout.preferredHeight: 1
                visible: (block.indent || 0) > 0
            }

            Text {
                Layout.alignment: Qt.AlignTop
                Layout.topMargin: 1
                text: block.marker || "•"
                color: Theme.toggleActiveBlue
                font.family: Theme.fontFamily
                font.pixelSize: 12
                font.weight: Font.DemiBold
                textFormat: Text.PlainText
            }

            Text {
                Layout.fillWidth: true
                text: mdRoot.formatInline(block.text)
                textFormat: Text.RichText
                color: Qt.rgba(1, 1, 1, 0.80)
                font.family: Theme.fontFamily
                font.pixelSize: 12
                lineHeight: 1.42
                wrapMode: Text.WordWrap
                onLinkActivated: link => CenterService.openUrl(link)
            }
        }
    }

    Component {
        id: quoteComp
        Rectangle {
            property var block: ({})
            implicitHeight: quoteTxt.implicitHeight + 16
            radius: 8
            color: Qt.rgba(1, 1, 1, 0.045)
            antialiasing: true

            Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.margins: 4
                width: 3
                radius: 1.5
                color: Theme.toggleActiveBlue
            }

            Text {
                id: quoteTxt
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 16
                anchors.rightMargin: 12
                text: mdRoot.formatInline(block.text)
                textFormat: Text.RichText
                color: Qt.rgba(1, 1, 1, 0.74)
                font.family: Theme.fontFamily
                font.pixelSize: 12
                lineHeight: 1.4
                wrapMode: Text.WordWrap
                onLinkActivated: link => CenterService.openUrl(link)
            }
        }
    }

    Component {
        id: codeComp
        Rectangle {
            id: codeCard
            property var block: ({})
            property bool copied: false

            implicitHeight: codeCol.implicitHeight + 20
            radius: 10
            color: Qt.rgba(0, 0, 0, 0.62)
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.09)
            antialiasing: true

            Timer {
                id: copyReset
                interval: 1600
                repeat: false
                onTriggered: codeCard.copied = false
            }

            ColumnLayout {
                id: codeCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 10
                spacing: 6

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        Layout.fillWidth: true
                        text: (block.lang && block.lang.length > 0) ? block.lang.toUpperCase() : "CODE"
                        color: Qt.rgba(1, 1, 1, 0.38)
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        font.letterSpacing: 0.8
                        textFormat: Text.PlainText
                    }

                    Rectangle {
                        Layout.preferredWidth: copyLbl.implicitWidth + 14
                        Layout.preferredHeight: 20
                        radius: 10
                        color: codeCard.copied
                            ? Theme.accentSurface(Theme.positive, 0.24)
                            : (copyCodeArea.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.07))
                        antialiasing: true

                        Text {
                            id: copyLbl
                            anchors.centerIn: parent
                            text: codeCard.copied ? "Copied" : "Copy"
                            color: codeCard.copied ? Theme.positive : Qt.rgba(1, 1, 1, 0.72)
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.weight: Font.Medium
                            textFormat: Text.PlainText
                        }

                        MouseArea {
                            id: copyCodeArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                CenterService.copyToClipboard(block.text || "");
                                codeCard.copied = true;
                                copyReset.restart();
                            }
                        }
                    }
                }

                Text {
                    Layout.fillWidth: true
                    text: block.text || ""
                    color: Qt.rgba(1, 1, 1, 0.88)
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    lineHeight: 1.42
                    wrapMode: Text.WrapAnywhere
                    textFormat: Text.PlainText
                }
            }
        }
    }

    Component {
        id: hrComp
        Item {
            implicitHeight: 10
            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                height: 1
                color: Qt.rgba(1, 1, 1, 0.09)
            }
        }
    }
}
