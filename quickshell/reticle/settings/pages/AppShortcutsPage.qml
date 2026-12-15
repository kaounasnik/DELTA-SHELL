import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import QtQuick.Dialogs
import Quickshell
import "../../core"
import "../../services"
import "../components"

ColumnLayout {
    id: page

    property Item overlayHost: null
    property var hostWindowRef: null

    // View mode: false = Library (View 1), true = Creator / Editor (View 2)
    property bool editorMode: false
    property bool isEditingExisting: false
    property string originalFilename: ""

    // Library view state
    property string searchQuery: ""
    property string libraryFilter: "all" // "all" | "reticle"
    property string confirmDeleteFilename: ""

    // Editor disclosure & UI state
    property bool advancedExpanded: false
    property bool rawPreviewExpanded: false
    property bool rawCopied: false
    property bool filenameManuallyEdited: false
    property string validationError: ""
    property bool previewConvertedFromIco: false
    property string previewIconUrl: ""
    property int iconBustCounter: 0

    // Editor form fields
    property string fieldName: ""
    property string fieldExec: ""
    property string fieldUrl: ""
    property string fieldIcon: ""
    property bool fieldImportIcon: true
    property string fieldComment: ""
    property bool fieldTerminal: false
    property var fieldCategories: ["Utility"]
    property string fieldFilename: ""
    property string fieldType: "Application" // "Application" | "Link"
    property string fieldGenericName: ""
    property string fieldKeywords: ""
    property string fieldPath: ""
    property string fieldEnvVars: ""
    property string fieldStartupWMClass: ""
    property string fieldTryExec: ""
    property string fieldMimeTypes: ""
    property bool fieldStartupNotify: false
    property bool fieldPrefersNonDefaultGPU: false
    property bool fieldNoDisplay: false
    property bool fieldSingleMainWindow: false
    property bool fieldIsReticleCreated: true

    readonly property var standardCategories: [
        "Utility",
        "Development",
        "Network",
        "Graphics",
        "AudioVideo",
        "Office",
        "Game",
        "System",
        "Settings",
        "Education",
        "Science"
    ]

    readonly property var displayedCategories: {
        const out = standardCategories.slice();
        const cur = Array.isArray(fieldCategories) ? fieldCategories : [];
        for (let i = 0; i < cur.length; ++i) {
            const c = String(cur[i] || "").trim();
            if (c.length > 0 && out.indexOf(c) === -1) {
                out.push(c);
            }
        }
        return out;
    }

    readonly property int totalCount: Array.isArray(DesktopShortcutsService.entries)
        ? DesktopShortcutsService.entries.length
        : 0

    readonly property int reticleCreatedCount: {
        const list = Array.isArray(DesktopShortcutsService.entries) ? DesktopShortcutsService.entries : [];
        let c = 0;
        for (let i = 0; i < list.length; ++i) {
            if (list[i] && list[i].isReticleCreated === true) {
                c += 1;
            }
        }
        return c;
    }

    readonly property var filteredEntries: {
        const list = Array.isArray(DesktopShortcutsService.entries) ? DesktopShortcutsService.entries : [];
        const q = searchQuery.trim().toLowerCase();
        const out = [];
        for (let i = 0; i < list.length; ++i) {
            const item = list[i];
            if (!item) continue;
            if (libraryFilter === "reticle" && item.isReticleCreated !== true) {
                continue;
            }
            if (q.length > 0) {
                const hay = (
                    String(item.name || "") + " " +
                    String(item.exec || "") + " " +
                    String(item.url || "") + " " +
                    String(item.comment || "") + " " +
                    String(item.filename || "") + " " +
                    (Array.isArray(item.keywords) ? item.keywords.join(" ") : "")
                ).toLowerCase();
                if (hay.indexOf(q) === -1) {
                    continue;
                }
            }
            out.push(item);
        }
        return out;
    }

    readonly property var openWindowDropdownOptions: {
        const list = Array.isArray(DesktopShortcutsService.runningWindowClasses)
            ? DesktopShortcutsService.runningWindowClasses
            : [];
        const out = [];
        for (let i = 0; i < list.length; ++i) {
            const w = list[i];
            if (!w || !w.class) continue;
            const cls = String(w.class);
            const title = String(w.title || "").trim();
            const shortTitle = title.length > 26 ? (title.slice(0, 25) + "…") : title;
            out.push({
                value: cls,
                label: shortTitle.length > 0 ? (cls + " — " + shortTitle) : cls
            });
        }
        return out;
    }

    readonly property string resolvedSlugFilename: {
        const raw = fieldFilename.trim();
        if (raw.length > 0) {
            if (isEditingExisting && raw === originalFilename) {
                return raw;
            }
            return DesktopShortcutsService.slugifyName(raw) + ".desktop";
        }
        if (fieldName.trim().length > 0) {
            return DesktopShortcutsService.slugifyName(fieldName) + ".desktop";
        }
        return "custom-app.desktop";
    }

    readonly property string liveRawDesktopText: {
        const lines = [];
        lines.push("[Desktop Entry]");
        lines.push("Version=1.5");
        lines.push("Type=" + fieldType);
        lines.push("Name=" + (fieldName.trim().length > 0 ? fieldName.trim() : "Untitled App"));
        if (fieldGenericName.trim().length > 0) {
            lines.push("GenericName=" + fieldGenericName.trim());
        }
        if (fieldComment.trim().length > 0) {
            lines.push("Comment=" + fieldComment.trim());
        }
        if (fieldType === "Link") {
            lines.push("URL=" + fieldUrl.trim());
        } else {
            lines.push("Exec=" + _previewFullExec());
        }
        if (fieldIcon.trim().length > 0) {
            lines.push("Icon=" + fieldIcon.trim());
        }
        if (fieldType === "Application" && fieldPath.trim().length > 0) {
            lines.push("Path=" + fieldPath.trim());
        }
        if (fieldType === "Application" && fieldTryExec.trim().length > 0) {
            lines.push("TryExec=" + fieldTryExec.trim());
        }
        if (fieldType === "Application") {
            lines.push("Terminal=" + (fieldTerminal ? "true" : "false"));
        }
        if (Array.isArray(fieldCategories) && fieldCategories.length > 0) {
            lines.push("Categories=" + fieldCategories.join(";") + ";");
        }
        const kwList = _splitUserList(fieldKeywords);
        if (kwList.length > 0) {
            lines.push("Keywords=" + kwList.join(";") + ";");
        }
        const mimeList = _splitUserList(fieldMimeTypes);
        if (fieldType === "Application" && mimeList.length > 0) {
            lines.push("MimeType=" + mimeList.join(";") + ";");
        }
        if (fieldType === "Application" && fieldStartupWMClass.trim().length > 0) {
            lines.push("StartupWMClass=" + fieldStartupWMClass.trim());
        }
        if (fieldType === "Application" && fieldStartupNotify) {
            lines.push("StartupNotify=true");
        }
        if (fieldType === "Application" && fieldPrefersNonDefaultGPU) {
            lines.push("PrefersNonDefaultGPU=true");
        }
        if (fieldType === "Application" && fieldSingleMainWindow) {
            lines.push("SingleMainWindow=true");
        }
        if (fieldNoDisplay) {
            lines.push("NoDisplay=true");
        }
        if (!isEditingExisting || fieldIsReticleCreated) {
            lines.push("X-Reticle-Created=true");
        }
        return lines.join("\n") + "\n";
    }

    Layout.fillWidth: true
    spacing: 16

    Component.onCompleted: {
        DesktopShortcutsService.refresh();
        if (SettingsService.highlightedSettingKey === "shortcuts-create") {
            openNewEditor();
        }
    }

    Connections {
        target: SettingsService
        function onHighlightedSettingKeyChanged() {
            if (SettingsService.highlightedSettingKey === "shortcuts-create" && !page.editorMode) {
                page.openNewEditor();
            }
        }
    }

    Connections {
        target: DesktopShortcutsService

        function onSaveCompleted(ok, result) {
            if (ok) {
                page.validationError = "";
                page.editorMode = false;
                page.confirmDeleteFilename = "";
            }
        }

        function onIconPrepared(result) {
            if (!result) return;
            if (result.ok === true) {
                page.previewConvertedFromIco = result.convertedFromIco === true;
                page.previewIconUrl = String(result.previewUrl || "");
                page.iconBustCounter += 1;
                if (result.convertedFromIco === true && result.resolvedPath) {
                    page.fieldIcon = String(result.resolvedPath);
                }
            }
        }
    }

    Timer {
        id: rawCopiedResetTimer
        interval: 1400
        repeat: false
        onTriggered: page.rawCopied = false
    }

    Timer {
        id: iconDebounceTimer
        interval: 260
        repeat: false
        onTriggered: {
            const val = page.fieldIcon.trim();
            if (val.length === 0) {
                page.previewIconUrl = "";
                page.previewConvertedFromIco = false;
                return;
            }
            const lower = val.toLowerCase();
            if (lower.endsWith(".ico")) {
                const slug = DesktopShortcutsService.slugifyName(page.fieldFilename || page.fieldName || "app-icon");
                DesktopShortcutsService.prepareIcon(val, true, slug);
            } else if (val.startsWith("/") || val.startsWith("~") || val.startsWith("file://")) {
                const clean = DesktopShortcutsService.stripFileUri(val);
                page.previewConvertedFromIco = false;
                page.previewIconUrl = clean.startsWith("/") ? ("file://" + clean) : "";
            } else {
                page.previewConvertedFromIco = false;
                page.previewIconUrl = "";
            }
        }
    }

    // =========================================================================
    // NATIVE XDG PORTAL FILE / FOLDER DIALOGS
    // =========================================================================
    FileDialog {
        id: execFileDialog
        title: "Choose Executable or Script"
        nameFilters: [
            "All files (*)",
            "Scripts & AppImages (*.sh *.py *.AppImage *.bin)"
        ]
        onAccepted: {
            const picked = DesktopShortcutsService.stripFileUri(selectedFile);
            if (picked.length > 0) {
                page.fieldExec = picked.indexOf(" ") !== -1 ? ("\"" + picked.replace(/"/g, "\\\"") + "\"") : picked;
            }
        }
    }

    FileDialog {
        id: iconFileDialog
        title: "Choose Shortcut Icon"
        nameFilters: [
            "Icons (*.png *.svg *.ico)",
            "PNG Images (*.png)",
            "SVG Vector Icons (*.svg)",
            "Windows Icons (*.ico)",
            "All files (*)"
        ]
        onAccepted: {
            const picked = DesktopShortcutsService.stripFileUri(selectedFile);
            if (picked.length > 0) {
                page.fieldIcon = picked;
                const slug = DesktopShortcutsService.slugifyName(page.fieldFilename || page.fieldName || "app-icon");
                if (picked.toLowerCase().endsWith(".ico")) {
                    DesktopShortcutsService.prepareIcon(picked, true, slug);
                } else {
                    page.previewConvertedFromIco = false;
                    page.previewIconUrl = "file://" + picked;
                    page.iconBustCounter += 1;
                }
            }
        }
    }

    FolderDialog {
        id: workDirDialog
        title: "Choose Working Directory"
        onAccepted: {
            const picked = DesktopShortcutsService.stripFileUri(selectedFolder);
            if (picked.length > 0) {
                page.fieldPath = picked;
            }
        }
    }

    // =========================================================================
    // HELPERS
    // =========================================================================
    function _splitUserList(str) {
        const parts = String(str || "").split(/[,;]+/);
        const out = [];
        for (let i = 0; i < parts.length; ++i) {
            const p = parts[i].trim();
            if (p.length > 0 && out.indexOf(p) === -1) {
                out.push(p);
            }
        }
        return out;
    }

    function _previewFullExec() {
        const cmd = fieldExec.trim();
        const rawLines = String(fieldEnvVars || "").split("\n");
        const envs = [];
        for (let i = 0; i < rawLines.length; ++i) {
            const ln = rawLines[i].trim();
            const eq = ln.indexOf("=");
            if (eq > 0) {
                const k = ln.slice(0, eq).trim();
                const v = ln.slice(eq + 1);
                if (/^[A-Za-z_][A-Za-z0-9_]*$/.test(k)) {
                    const qv = (v.indexOf(" ") !== -1 || v.indexOf("\"") !== -1)
                        ? ("\"" + v.replace(/\\/g, "\\\\").replace(/"/g, "\\\"") + "\"")
                        : v;
                    envs.push(k + "=" + qv);
                }
            }
        }
        if (envs.length > 0) {
            return ("env " + envs.join(" ") + " " + cmd).trim();
        }
        return cmd;
    }

    function hasCategory(cat) {
        return Array.isArray(fieldCategories) && fieldCategories.indexOf(cat) !== -1;
    }

    function toggleCategory(cat) {
        const list = Array.isArray(fieldCategories) ? fieldCategories.slice() : [];
        const idx = list.indexOf(cat);
        if (idx !== -1) {
            list.splice(idx, 1);
        } else {
            list.push(cat);
        }
        fieldCategories = list;
    }

    function appendExecToken(tok) {
        const cur = fieldExec.trim();
        if (cur.indexOf(tok) !== -1) {
            return;
        }
        fieldExec = cur.length > 0 ? (cur + " " + tok) : tok;
    }

    function openNewEditor() {
        DesktopShortcutsService.clearFeedback();
        validationError = "";
        confirmDeleteFilename = "";
        isEditingExisting = false;
        originalFilename = "";
        filenameManuallyEdited = false;
        advancedExpanded = false;
        rawPreviewExpanded = false;
        previewConvertedFromIco = false;
        previewIconUrl = "";

        fieldName = "";
        fieldExec = "";
        fieldUrl = "";
        fieldIcon = "";
        fieldImportIcon = true;
        fieldComment = "";
        fieldTerminal = false;
        fieldCategories = ["Utility"];
        fieldFilename = "";
        fieldType = "Application";
        fieldGenericName = "";
        fieldKeywords = "";
        fieldPath = "";
        fieldEnvVars = "";
        fieldStartupWMClass = "";
        fieldTryExec = "";
        fieldMimeTypes = "";
        fieldStartupNotify = false;
        fieldPrefersNonDefaultGPU = false;
        fieldNoDisplay = false;
        fieldSingleMainWindow = false;
        fieldIsReticleCreated = true;

        editorMode = true;
        DesktopShortcutsService.refreshWindowClasses();
    }

    function openEditorForEntry(entry, asDuplicate) {
        if (!entry) return;
        DesktopShortcutsService.clearFeedback();
        validationError = "";
        confirmDeleteFilename = "";

        const src = asDuplicate ? DesktopShortcutsService.duplicateEntry(entry) : entry;
        if (!src) return;

        isEditingExisting = !asDuplicate;
        originalFilename = asDuplicate ? "" : String(src.filename || "");
        filenameManuallyEdited = true;
        advancedExpanded = false;
        rawPreviewExpanded = false;
        previewConvertedFromIco = false;

        fieldName = String(src.name || "");
        fieldExec = String(src.exec || "");
        fieldUrl = String(src.url || "");
        fieldIcon = String(src.icon || "");
        fieldImportIcon = true;
        fieldComment = String(src.comment || "");
        fieldTerminal = src.terminal === true;
        fieldCategories = Array.isArray(src.categories) ? src.categories.slice() : [];
        fieldFilename = String(src.filename || "");
        fieldType = (src.type === "Link") ? "Link" : "Application";
        fieldGenericName = String(src.genericName || "");
        fieldKeywords = Array.isArray(src.keywords) ? src.keywords.join(", ") : "";
        fieldPath = String(src.path || "");
        fieldEnvVars = Array.isArray(src.envVars) ? src.envVars.join("\n") : "";
        fieldStartupWMClass = String(src.startupWMClass || "");
        fieldTryExec = String(src.tryExec || "");
        fieldMimeTypes = Array.isArray(src.mimeTypes) ? src.mimeTypes.join("; ") : "";
        fieldStartupNotify = src.startupNotify === true;
        fieldPrefersNonDefaultGPU = src.prefersNonDefaultGPU === true;
        fieldNoDisplay = src.noDisplay === true;
        fieldSingleMainWindow = src.singleMainWindow === true;
        fieldIsReticleCreated = asDuplicate ? true : (src.isReticleCreated === true);

        const prevPath = String(src.iconPreviewPath || "");
        previewIconUrl = prevPath.length > 0 ? ("file://" + prevPath) : "";
        iconBustCounter += 1;

        editorMode = true;
        DesktopShortcutsService.refreshWindowClasses();
    }

    function submitEditor() {
        validationError = "";
        const trimmedName = fieldName.trim();
        if (trimmedName.length === 0) {
            validationError = "App Name is required.";
            return;
        }
        if (fieldType === "Application" && fieldExec.trim().length === 0) {
            validationError = "Command / Script Path (Exec) is required.";
            return;
        }
        if (fieldType === "Link" && fieldUrl.trim().length === 0) {
            validationError = "Target URL is required for Link entries.";
            return;
        }

        const payload = {
            originalFilename: isEditingExisting ? originalFilename : "",
            filename: resolvedSlugFilename,
            type: fieldType,
            name: trimmedName,
            genericName: fieldGenericName.trim(),
            comment: fieldComment.trim(),
            exec: fieldExec.trim(),
            url: fieldUrl.trim(),
            envVars: fieldEnvVars,
            icon: fieldIcon.trim(),
            importIcon: fieldImportIcon,
            categories: Array.isArray(fieldCategories) ? fieldCategories : [],
            keywords: _splitUserList(fieldKeywords),
            path: fieldPath.trim(),
            terminal: fieldTerminal,
            startupWMClass: fieldStartupWMClass.trim(),
            tryExec: fieldTryExec.trim(),
            mimeTypes: _splitUserList(fieldMimeTypes),
            startupNotify: fieldStartupNotify,
            prefersNonDefaultGPU: fieldPrefersNonDefaultGPU,
            noDisplay: fieldNoDisplay,
            singleMainWindow: fieldSingleMainWindow,
            isReticleCreated: isEditingExisting ? fieldIsReticleCreated : true
        };

        DesktopShortcutsService.saveEntry(payload);
    }

    // =========================================================================
    // ROOT-LEVEL INLINE REUSABLE COMPONENTS (APPLE HIG)
    // =========================================================================
    component ShortcutIconBadge: Rectangle {
        id: iconBadge

        property string iconValue: ""
        property string previewUrl: ""
        property string fallbackName: "A"
        property int badgeSize: 36
        property int bustToken: 0

        readonly property string resolvedSource: {
            if (previewUrl && previewUrl.length > 0) {
                return previewUrl;
            }
            const v = String(iconValue || "").trim();
            if (v.length === 0) {
                return "";
            }
            if (v.startsWith("file://")) {
                return v;
            }
            if (v.startsWith("/")) {
                if (v.toLowerCase().endsWith(".ico")) {
                    return "";
                }
                return "file://" + v;
            }
            return Quickshell.iconPath(v, true);
        }

        readonly property string monogram: {
            const s = String(fallbackName || "").trim();
            return s.length > 0 ? s.slice(0, 1).toUpperCase() : "A";
        }

        Layout.preferredWidth: badgeSize
        Layout.preferredHeight: badgeSize
        implicitWidth: badgeSize
        implicitHeight: badgeSize
        width: badgeSize
        height: badgeSize
        radius: Math.round(badgeSize * 0.25)
        color: img.status === Image.Ready ? Qt.rgba(1, 1, 1, 0.05) : Qt.rgba(88 / 255.0, 86 / 255.0, 214 / 255.0, 0.22)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.09)
        clip: true
        antialiasing: true

        onBustTokenChanged: {
            if (resolvedSource.length > 0) {
                img.source = "";
                Qt.callLater(() => {
                    img.source = iconBadge.resolvedSource;
                });
            }
        }

        Image {
            id: img
            anchors.fill: parent
            anchors.margins: iconBadge.badgeSize >= 40 ? 4 : 3
            source: iconBadge.resolvedSource
            fillMode: Image.PreserveAspectFit
            smooth: true
            mipmap: true
            asynchronous: true
            cache: false
            sourceSize.width: iconBadge.badgeSize * 2
            sourceSize.height: iconBadge.badgeSize * 2
        }

        Text {
            visible: img.status !== Image.Ready
            anchors.centerIn: parent
            text: iconBadge.monogram
            color: "#F5F5F7"
            font.family: Theme.fontFamily
            font.pixelSize: Math.round(iconBadge.badgeSize * 0.44)
            font.weight: Font.Bold
            textFormat: Text.PlainText
        }
    }

    component FrostedTextField: Rectangle {
        id: fieldRect

        property string value: ""
        property string placeholder: ""
        property bool monospace: false
        property bool readOnly: false

        signal textEdited(string nextText)
        signal accepted()

        onValueChanged: {
            if (input.text !== value) {
                input.text = value;
            }
        }

        Layout.fillWidth: true
        Layout.preferredHeight: 34
        implicitHeight: 34
        radius: 8
        color: input.activeFocus
            ? Qt.rgba(1, 1, 1, 0.11)
            : (fieldHover.containsMouse ? Qt.rgba(1, 1, 1, 0.085) : Qt.rgba(1, 1, 1, 0.065))
        border.width: 1
        border.color: input.activeFocus
            ? Theme.accentSurface(Theme.toggleActiveBlue, 0.78)
            : Qt.rgba(1, 1, 1, 0.10)
        antialiasing: true

        Behavior on color {
            ColorAnimation { duration: Theme.scaledDuration(130); easing.type: Easing.OutCubic }
        }
        Behavior on border.color {
            ColorAnimation { duration: Theme.scaledDuration(130); easing.type: Easing.OutCubic }
        }

        MouseArea {
            id: fieldHover
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.IBeamCursor
            onClicked: input.forceActiveFocus()
        }

        Text {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            visible: input.text.length === 0
            text: fieldRect.placeholder
            color: Qt.rgba(1, 1, 1, 0.36)
            font.family: Theme.fontFamily
            font.pixelSize: fieldRect.monospace ? 11 : 12
            elide: Text.ElideRight
            textFormat: Text.PlainText
        }

        TextInput {
            id: input
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            verticalAlignment: TextInput.AlignVCenter
            readOnly: fieldRect.readOnly
            color: "#FFFFFF"
            selectionColor: Theme.accentSurface(Theme.toggleActiveBlue, 0.42)
            selectedTextColor: "#FFFFFF"
            font.family: Theme.fontFamily
            font.pixelSize: fieldRect.monospace ? 11 : 12
            clip: true
            selectByMouse: true

            Component.onCompleted: text = fieldRect.value
            onTextEdited: fieldRect.textEdited(text)
            onAccepted: fieldRect.accepted()
        }
    }

    component ActionGlyphButton: Rectangle {
        id: actBtn

        property string kind: "play" // "play" | "edit" | "duplicate" | "delete"
        property bool destructive: kind === "delete"
        property bool highlightPositive: kind === "play"

        signal triggered()

        readonly property color fg: {
            if (destructive && actArea.containsMouse) return Theme.critical;
            if (highlightPositive && actArea.containsMouse) return Theme.positive;
            return actArea.containsMouse ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.74);
        }

        Layout.preferredWidth: 28
        Layout.preferredHeight: 28
        implicitWidth: 28
        implicitHeight: 28
        radius: 8
        scale: actArea.pressed ? 0.93 : 1.0
        color: {
            if (destructive && actArea.containsMouse) return Theme.accentSurface(Theme.critical, 0.22);
            if (highlightPositive && actArea.containsMouse) return Theme.accentSurface(Theme.positive, 0.20);
            if (actArea.pressed) return Qt.rgba(1, 1, 1, 0.18);
            return actArea.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.075);
        }
        antialiasing: true

        Behavior on color {
            ColorAnimation { duration: Theme.scaledDuration(130); easing.type: Easing.OutCubic }
        }
        Behavior on scale {
            NumberAnimation { duration: Theme.scaledDuration(90); easing.type: Easing.OutCubic }
        }

        Shape {
            anchors.centerIn: parent
            width: 14
            height: 14
            preferredRendererType: Shape.CurveRenderer
            antialiasing: true

            // Play triangle (solid silhouette)
            ShapePath {
                fillColor: actBtn.kind === "play" ? actBtn.fg : "transparent"
                strokeColor: actBtn.kind === "play" ? actBtn.fg : "transparent"
                strokeWidth: 1.2
                joinStyle: ShapePath.RoundJoin
                startX: 4.5; startY: 3.0
                PathLine { x: 11.2; y: 7.0 }
                PathLine { x: 4.5; y: 11.0 }
                PathLine { x: 4.5; y: 3.0 }
            }

            // Edit pencil
            ShapePath {
                fillColor: "transparent"
                strokeColor: actBtn.kind === "edit" ? actBtn.fg : "transparent"
                strokeWidth: 1.65
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin
                startX: 3.0; startY: 11.0
                PathLine { x: 3.8; y: 8.2 }
                PathLine { x: 9.2; y: 2.8 }
                PathLine { x: 11.2; y: 4.8 }
                PathLine { x: 5.8; y: 10.2 }
                PathLine { x: 3.0; y: 11.0 }
            }

            // Duplicate overlapping squares
            ShapePath {
                fillColor: "transparent"
                strokeColor: actBtn.kind === "duplicate" ? actBtn.fg : "transparent"
                strokeWidth: 1.55
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin
                startX: 5.2; startY: 5.2
                PathLine { x: 11.2; y: 5.2 }
                PathLine { x: 11.2; y: 11.2 }
                PathLine { x: 5.2; y: 11.2 }
                PathLine { x: 5.2; y: 5.2 }
            }
            ShapePath {
                fillColor: "transparent"
                strokeColor: actBtn.kind === "duplicate" ? actBtn.fg : "transparent"
                strokeWidth: 1.55
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin
                startX: 8.8; startY: 5.0
                PathLine { x: 8.8; y: 2.8 }
                PathLine { x: 2.8; y: 2.8 }
                PathLine { x: 2.8; y: 8.8 }
                PathLine { x: 5.0; y: 8.8 }
            }

            // Delete trash can
            ShapePath {
                fillColor: "transparent"
                strokeColor: actBtn.kind === "delete" ? actBtn.fg : "transparent"
                strokeWidth: 1.55
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin
                startX: 2.6; startY: 4.2
                PathLine { x: 11.4; y: 4.2 }
            }
            ShapePath {
                fillColor: "transparent"
                strokeColor: actBtn.kind === "delete" ? actBtn.fg : "transparent"
                strokeWidth: 1.55
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin
                startX: 5.2; startY: 4.0
                PathLine { x: 5.7; y: 2.4 }
                PathLine { x: 8.3; y: 2.4 }
                PathLine { x: 8.8; y: 4.0 }
            }
            ShapePath {
                fillColor: "transparent"
                strokeColor: actBtn.kind === "delete" ? actBtn.fg : "transparent"
                strokeWidth: 1.55
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin
                startX: 3.9; startY: 4.4
                PathLine { x: 4.5; y: 11.4 }
                PathLine { x: 9.5; y: 11.4 }
                PathLine { x: 10.1; y: 4.4 }
            }
        }

        MouseArea {
            id: actArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: actBtn.triggered()
        }
    }

    component MetaBadge: Rectangle {
        id: metaBadge

        property string text: ""
        property color badgeBg: Qt.rgba(1, 1, 1, 0.09)
        property color badgeFg: Qt.rgba(1, 1, 1, 0.72)

        Layout.preferredWidth: badgeLbl.implicitWidth + 12
        Layout.preferredHeight: 18
        implicitWidth: badgeLbl.implicitWidth + 12
        implicitHeight: 18
        radius: 6
        color: badgeBg
        antialiasing: true

        Text {
            id: badgeLbl
            anchors.centerIn: parent
            text: metaBadge.text
            color: metaBadge.badgeFg
            font.family: Theme.fontFamily
            font.pixelSize: 10
            font.weight: Font.DemiBold
            textFormat: Text.PlainText
        }
    }

    // =========================================================================
    // STATUS / ERROR BANNER (QUIET, INLINE, DISMISSIBLE)
    // =========================================================================
    Rectangle {
        visible: DesktopShortcutsService.lastError.length > 0 || DesktopShortcutsService.lastStatus.length > 0
        Layout.fillWidth: true
        Layout.preferredHeight: statusCol.implicitHeight + 18
        radius: 10
        color: DesktopShortcutsService.lastError.length > 0
            ? Theme.accentSurface(Theme.critical, 0.16)
            : Theme.accentSurface(Theme.positive, 0.15)
        antialiasing: true

        ColumnLayout {
            id: statusCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: 14
            anchors.rightMargin: 12
            spacing: 4

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    Layout.fillWidth: true
                    text: DesktopShortcutsService.lastError.length > 0
                        ? DesktopShortcutsService.lastError
                        : DesktopShortcutsService.lastStatus
                    color: DesktopShortcutsService.lastError.length > 0 ? Theme.critical : Theme.positive
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    wrapMode: Text.WordWrap
                    textFormat: Text.PlainText
                }

                Rectangle {
                    Layout.preferredWidth: 20
                    Layout.preferredHeight: 20
                    radius: 10
                    color: dismissBannerArea.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.08)
                    antialiasing: true

                    Text {
                        anchors.centerIn: parent
                        text: "×"
                        color: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.weight: Font.Bold
                        textFormat: Text.PlainText
                    }

                    MouseArea {
                        id: dismissBannerArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: DesktopShortcutsService.clearFeedback()
                    }
                }
            }

            Text {
                visible: DesktopShortcutsService.lastError.length === 0
                    && Array.isArray(DesktopShortcutsService.lastValidationWarnings)
                    && DesktopShortcutsService.lastValidationWarnings.length > 0
                Layout.fillWidth: true
                text: Array.isArray(DesktopShortcutsService.lastValidationWarnings)
                    ? DesktopShortcutsService.lastValidationWarnings.join("\n")
                    : ""
                color: Qt.rgba(1, 1, 1, 0.68)
                font.family: Theme.fontFamily
                font.pixelSize: 10
                wrapMode: Text.WordWrap
                textFormat: Text.PlainText
            }
        }
    }

    // =========================================================================
    // VIEW 1 — USER .desktop LIBRARY (DEFAULT VIEW)
    // =========================================================================
    ColumnLayout {
        visible: !page.editorMode
        Layout.fillWidth: true
        spacing: 16

        // Top Bar: Search + Segmented Filter + Primary "+ New Shortcut"
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 10

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                // Search pill
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 34
                    radius: 10
                    color: libSearchInput.activeFocus
                        ? Qt.rgba(1, 1, 1, 0.11)
                        : (libSearchHover.containsMouse ? Qt.rgba(1, 1, 1, 0.085) : Qt.rgba(1, 1, 1, 0.065))
                    border.width: 1
                    border.color: libSearchInput.activeFocus
                        ? Theme.accentSurface(Theme.toggleActiveBlue, 0.75)
                        : Qt.rgba(1, 1, 1, 0.09)
                    antialiasing: true

                    MouseArea {
                        id: libSearchHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.IBeamCursor
                        onClicked: libSearchInput.forceActiveFocus()
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 8
                        spacing: 8

                        Shape {
                            Layout.preferredWidth: 13
                            Layout.preferredHeight: 13
                            preferredRendererType: Shape.CurveRenderer
                            antialiasing: true

                            ShapePath {
                                fillColor: "transparent"
                                strokeColor: libSearchInput.activeFocus ? Theme.toggleActiveBlue : Qt.rgba(1, 1, 1, 0.48)
                                strokeWidth: 1.7
                                PathAngleArc {
                                    centerX: 5.4; centerY: 5.4
                                    radiusX: 4.1; radiusY: 4.1
                                    startAngle: 0; sweepAngle: 360
                                }
                            }
                            ShapePath {
                                fillColor: "transparent"
                                strokeColor: libSearchInput.activeFocus ? Theme.toggleActiveBlue : Qt.rgba(1, 1, 1, 0.48)
                                strokeWidth: 1.8
                                capStyle: ShapePath.RoundCap
                                startX: 8.6; startY: 8.6
                                PathLine { x: 11.8; y: 11.8 }
                            }
                        }

                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: libSearchInput.text.length === 0
                                text: "Filter by name, command, comment, or keyword..."
                                color: Qt.rgba(1, 1, 1, 0.38)
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                textFormat: Text.PlainText
                            }

                            TextInput {
                                id: libSearchInput
                                anchors.fill: parent
                                verticalAlignment: TextInput.AlignVCenter
                                color: "#FFFFFF"
                                selectionColor: Theme.accentSurface(Theme.toggleActiveBlue, 0.42)
                                selectedTextColor: "#FFFFFF"
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                clip: true
                                selectByMouse: true
                                onTextChanged: page.searchQuery = text
                            }
                        }

                        Rectangle {
                            visible: libSearchInput.text.length > 0
                            Layout.preferredWidth: 16
                            Layout.preferredHeight: 16
                            radius: 8
                            color: clearLibSearchArea.containsMouse ? Qt.rgba(1, 1, 1, 0.24) : Qt.rgba(1, 1, 1, 0.14)
                            antialiasing: true

                            Text {
                                anchors.centerIn: parent
                                text: "×"
                                color: "#FFFFFF"
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                font.weight: Font.Bold
                                textFormat: Text.PlainText
                            }

                            MouseArea {
                                id: clearLibSearchArea
                                anchors.fill: parent
                                anchors.margins: -3
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    libSearchInput.text = "";
                                    page.searchQuery = "";
                                }
                            }
                        }
                    }
                }

                SettingsPillButton {
                    label: "+ New Shortcut"
                    primary: true
                    Layout.preferredHeight: 34
                    onTriggered: page.openNewEditor()
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                SettingsSegmentedControl {
                    segmentMinWidth: 116
                    options: [
                        { value: "all", label: "All User (" + page.totalCount + ")" },
                        { value: "reticle", label: "Created Here (" + page.reticleCreatedCount + ")" }
                    ]
                    currentValue: page.libraryFilter
                    onSelected: val => {
                        page.libraryFilter = val;
                        page.confirmDeleteFilename = "";
                    }
                }

                Item { Layout.fillWidth: true }

                Rectangle {
                    Layout.preferredWidth: refTxt.implicitWidth + 18
                    Layout.preferredHeight: 26
                    radius: 8
                    color: refArea.containsMouse ? Qt.rgba(1, 1, 1, 0.13) : Qt.rgba(1, 1, 1, 0.065)
                    antialiasing: true

                    Text {
                        id: refTxt
                        anchors.centerIn: parent
                        text: DesktopShortcutsService.loading ? "Scanning..." : "Refresh"
                        color: Qt.rgba(1, 1, 1, 0.74)
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        textFormat: Text.PlainText
                    }

                    MouseArea {
                        id: refArea
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: !DesktopShortcutsService.loading
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: DesktopShortcutsService.refresh()
                    }
                }
            }
        }

        // Library List Group
        SettingsGroup {
            title: "User Applications"
            footerText: "Stored in " + DesktopShortcutsService.applicationsDir + " · Icons imported to ~/.local/share/icons/reticle-apps/"

            // Loading / Empty fallback row
            SettingsRow {
                visible: page.filteredEntries.length === 0
                settingKey: "shortcuts-library"
                minRowHeight: 58
                title: {
                    if (DesktopShortcutsService.loading) return "Scanning user .desktop entries...";
                    if (page.searchQuery.trim().length > 0) return "No shortcuts match \"" + page.searchQuery.trim() + "\"";
                    if (page.libraryFilter === "reticle") return "No shortcuts created here yet";
                    return "No user .desktop files found";
                }
                subtitle: {
                    if (DesktopShortcutsService.loading) return "Reading ~/.local/share/applications/";
                    if (page.searchQuery.trim().length > 0) return "Try a different search term or switch to All User";
                    return "Click + New Shortcut to create a custom app launcher entry";
                }
            }

            Repeater {
                model: page.filteredEntries

                delegate: Item {
                    id: libRow

                    required property var modelData
                    required property int index

                    property bool isLastInGroup: index === page.filteredEntries.length - 1
                    readonly property bool confirmingDelete: page.confirmDeleteFilename === String(modelData.filename || "")
                    readonly property string execCaption: modelData.type === "Link"
                        ? String(modelData.url || "")
                        : String(modelData.rawExec || modelData.exec || "")

                    Layout.fillWidth: true
                    Layout.minimumHeight: 60
                    implicitHeight: Math.max(60, rowInner.implicitHeight + 20)

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 2
                        radius: 10
                        visible: rowHover.containsMouse
                        color: Qt.rgba(1, 1, 1, 0.035)
                        antialiasing: true
                    }

                    MouseArea {
                        id: rowHover
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.NoButton
                    }

                    RowLayout {
                        id: rowInner
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        spacing: 12

                        ShortcutIconBadge {
                            iconValue: String(libRow.modelData.icon || "")
                            previewUrl: String(libRow.modelData.iconPreviewPath || "").length > 0
                                ? ("file://" + String(libRow.modelData.iconPreviewPath))
                                : ""
                            fallbackName: String(libRow.modelData.name || "A")
                            badgeSize: 36
                            bustToken: page.iconBustCounter
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            spacing: 3

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Text {
                                    Layout.maximumWidth: 260
                                    text: String(libRow.modelData.name || libRow.modelData.filename)
                                    color: "#FFFFFF"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 13
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                    textFormat: Text.PlainText
                                }

                                MetaBadge {
                                    visible: libRow.modelData.isReticleCreated === true
                                    text: "Reticle"
                                    badgeBg: Theme.accentSurface(Theme.toggleActiveBlue, 0.22)
                                    badgeFg: Theme.toggleActiveBlue
                                }

                                MetaBadge {
                                    visible: libRow.modelData.terminal === true
                                    text: "Terminal"
                                    badgeBg: Qt.rgba(1, 1, 1, 0.10)
                                    badgeFg: Qt.rgba(1, 1, 1, 0.78)
                                }

                                MetaBadge {
                                    visible: libRow.modelData.noDisplay === true || libRow.modelData.hidden === true
                                    text: "Hidden"
                                    badgeBg: Theme.accentSurface(Theme.amber, 0.20)
                                    badgeFg: Theme.amber
                                }

                                MetaBadge {
                                    visible: libRow.modelData.prefersNonDefaultGPU === true
                                    text: "dGPU"
                                    badgeBg: Theme.accentSurface(Theme.gpuGreen, 0.22)
                                    badgeFg: Theme.gpuGreen
                                }

                                MetaBadge {
                                    visible: libRow.modelData.type === "Link"
                                    text: "Link"
                                    badgeBg: Theme.accentSurface(Theme.telemetry, 0.20)
                                    badgeFg: Theme.telemetry
                                }

                                Item { Layout.fillWidth: true }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: libRow.execCaption.length > 0 ? libRow.execCaption : String(libRow.modelData.filename || "")
                                color: Theme.mutedGrey
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                elide: Text.ElideMiddle
                                textFormat: Text.PlainText
                            }
                        }

                        // Right-side action controls (or inline two-click Confirm Delete)
                        RowLayout {
                            visible: !libRow.confirmingDelete
                            Layout.alignment: Qt.AlignVCenter
                            spacing: 6

                            ActionGlyphButton {
                                kind: "play"
                                onTriggered: DesktopShortcutsService.launchEntry(String(libRow.modelData.filename || ""))
                            }

                            ActionGlyphButton {
                                kind: "edit"
                                onTriggered: page.openEditorForEntry(libRow.modelData, false)
                            }

                            ActionGlyphButton {
                                kind: "duplicate"
                                onTriggered: page.openEditorForEntry(libRow.modelData, true)
                            }

                            ActionGlyphButton {
                                kind: "delete"
                                onTriggered: page.confirmDeleteFilename = String(libRow.modelData.filename || "")
                            }
                        }

                        RowLayout {
                            visible: libRow.confirmingDelete
                            Layout.alignment: Qt.AlignVCenter
                            spacing: 6

                            SettingsPillButton {
                                label: "Cancel"
                                onTriggered: page.confirmDeleteFilename = ""
                            }

                            Rectangle {
                                Layout.preferredWidth: confDelTxt.implicitWidth + 20
                                Layout.preferredHeight: 28
                                radius: 14
                                color: confDelArea.pressed ? Qt.darker(Theme.critical, 1.12) : Theme.critical
                                antialiasing: true

                                Text {
                                    id: confDelTxt
                                    anchors.centerIn: parent
                                    text: "Confirm Delete?"
                                    color: "#FFFFFF"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                    textFormat: Text.PlainText
                                }

                                MouseArea {
                                    id: confDelArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        const fn = String(libRow.modelData.filename || "");
                                        page.confirmDeleteFilename = "";
                                        DesktopShortcutsService.deleteEntry(fn);
                                    }
                                }
                            }
                        }
                    }

                    // Inset hairline divider
                    Rectangle {
                        visible: !libRow.isLastInGroup
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        anchors.bottom: parent.bottom
                        height: 1
                        color: Qt.rgba(1, 1, 1, 0.07)
                    }
                }
            }
        }
    }

    // =========================================================================
    // VIEW 2 — .desktop CREATOR / EDITOR
    // =========================================================================
    ColumnLayout {
        visible: page.editorMode
        Layout.fillWidth: true
        spacing: 16

        // Editor Top Bar: Back to Library + Title
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            SettingsPillButton {
                label: "← Library"
                onTriggered: {
                    page.editorMode = false;
                    page.validationError = "";
                }
            }

            Text {
                Layout.fillWidth: true
                text: page.isEditingExisting ? "Edit App Shortcut" : "New App Shortcut"
                color: "#FFFFFF"
                font.family: Theme.fontFamily
                font.pixelSize: 14
                font.weight: Font.DemiBold
                elide: Text.ElideRight
                textFormat: Text.PlainText
            }

            Text {
                text: page.resolvedSlugFilename
                color: Qt.rgba(1, 1, 1, 0.48)
                font.family: Theme.fontFamily
                font.pixelSize: 11
                textFormat: Text.PlainText
            }
        }

        // ---------------------------------------------------------------------
        // LIVE LAUNCHER CARD PREVIEW BANNER
        // ---------------------------------------------------------------------
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: previewBannerRow.implicitHeight + 28
            radius: 14
            color: Qt.rgba(1, 1, 1, 0.055)
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.09)
            antialiasing: true

            RowLayout {
                id: previewBannerRow
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                spacing: 14

                ShortcutIconBadge {
                    iconValue: page.fieldIcon
                    previewUrl: page.previewIconUrl
                    fallbackName: page.fieldName.trim().length > 0 ? page.fieldName : "A"
                    badgeSize: 44
                    bustToken: page.iconBustCounter
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 3

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Text {
                            Layout.maximumWidth: 320
                            text: page.fieldName.trim().length > 0 ? page.fieldName.trim() : "Untitled App"
                            color: page.fieldName.trim().length > 0 ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.45)
                            font.family: Theme.fontFamily
                            font.pixelSize: 15
                            font.weight: Font.Bold
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                        }

                        MetaBadge {
                            visible: page.previewConvertedFromIco
                            text: "ICO → PNG"
                            badgeBg: Theme.accentSurface(Theme.positive, 0.20)
                            badgeFg: Theme.positive
                        }

                        MetaBadge {
                            visible: page.fieldTerminal && page.fieldType === "Application"
                            text: "Terminal"
                        }

                        MetaBadge {
                            visible: page.fieldPrefersNonDefaultGPU && page.fieldType === "Application"
                            text: "dGPU"
                            badgeBg: Theme.accentSurface(Theme.gpuGreen, 0.22)
                            badgeFg: Theme.gpuGreen
                        }

                        MetaBadge {
                            visible: page.fieldNoDisplay
                            text: "Hidden"
                            badgeBg: Theme.accentSurface(Theme.amber, 0.20)
                            badgeFg: Theme.amber
                        }

                        Item { Layout.fillWidth: true }
                    }

                    Text {
                        Layout.fillWidth: true
                        text: page.fieldComment.trim().length > 0
                            ? page.fieldComment.trim()
                            : (page.fieldType === "Link"
                                ? (page.fieldUrl.trim().length > 0 ? page.fieldUrl.trim() : "Web or URI shortcut")
                                : (page.fieldExec.trim().length > 0 ? page.fieldExec.trim() : "Add a command or script path below"))
                        color: Qt.rgba(1, 1, 1, 0.62)
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }

                    Text {
                        Layout.fillWidth: true
                        text: "~/.local/share/applications/" + page.resolvedSlugFilename
                        color: Theme.mutedGrey
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        elide: Text.ElideMiddle
                        textFormat: Text.PlainText
                    }
                }
            }
        }

        // ---------------------------------------------------------------------
        // GROUP 1 — ESSENTIALS
        // ---------------------------------------------------------------------
        SettingsGroup {
            title: "Essentials"

            // App Name
            Item {
                property bool isLastInGroup: false
                Layout.fillWidth: true
                implicitHeight: nameCol.implicitHeight + 24

                ColumnLayout {
                    id: nameCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    spacing: 6

                    Text {
                        text: "App Name *"
                        color: Qt.rgba(1, 1, 1, 0.88)
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        textFormat: Text.PlainText
                    }

                    FrostedTextField {
                        value: page.fieldName
                        placeholder: "e.g., Local Dev Dashboard"
                        onTextEdited: nextText => {
                            page.fieldName = nextText;
                            if (!page.filenameManuallyEdited && !page.isEditingExisting) {
                                page.fieldFilename = nextText.trim().length > 0
                                    ? (DesktopShortcutsService.slugifyName(nextText) + ".desktop")
                                    : "";
                            }
                        }
                    }
                }

                Rectangle {
                    anchors.left: parent.left; anchors.right: parent.right
                    anchors.leftMargin: 14; anchors.rightMargin: 14
                    anchors.bottom: parent.bottom; height: 1
                    color: Qt.rgba(1, 1, 1, 0.07)
                }
            }

            // Command / Script Path (Exec) OR URL (when Type === "Link")
            Item {
                property bool isLastInGroup: false
                Layout.fillWidth: true
                implicitHeight: execCol.implicitHeight + 24

                ColumnLayout {
                    id: execCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    spacing: 6

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            Layout.fillWidth: true
                            text: page.fieldType === "Link" ? "Target URL *" : "Command / Script Path (Exec) *"
                            color: Qt.rgba(1, 1, 1, 0.88)
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            textFormat: Text.PlainText
                        }

                        // Quick Freedesktop placeholder chips
                        RowLayout {
                            visible: page.fieldType === "Application"
                            spacing: 4

                            Repeater {
                                model: ["%u", "%f", "%U", "%F"]
                                delegate: Rectangle {
                                    required property string modelData
                                    Layout.preferredWidth: tokTxt.implicitWidth + 12
                                    Layout.preferredHeight: 20
                                    radius: 6
                                    color: tokArea.containsMouse ? Theme.accentSurface(Theme.toggleActiveBlue, 0.28) : Qt.rgba(1, 1, 1, 0.08)
                                    antialiasing: true

                                    Text {
                                        id: tokTxt
                                        anchors.centerIn: parent
                                        text: modelData
                                        color: tokArea.containsMouse ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.72)
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 10
                                        font.weight: Font.DemiBold
                                        textFormat: Text.PlainText
                                    }

                                    MouseArea {
                                        id: tokArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: page.appendExecToken(modelData)
                                    }
                                }
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        FrostedTextField {
                            visible: page.fieldType === "Application"
                            value: page.fieldExec
                            monospace: true
                            placeholder: "/home/user/scripts/launch.sh --flag %u"
                            onTextEdited: nextText => page.fieldExec = nextText
                        }

                        FrostedTextField {
                            visible: page.fieldType === "Link"
                            value: page.fieldUrl
                            monospace: true
                            placeholder: "https://example.com"
                            onTextEdited: nextText => page.fieldUrl = nextText
                        }

                        SettingsPillButton {
                            visible: page.fieldType === "Application"
                            label: "Browse…"
                            Layout.preferredHeight: 34
                            onTriggered: execFileDialog.open()
                        }
                    }
                }

                Rectangle {
                    anchors.left: parent.left; anchors.right: parent.right
                    anchors.leftMargin: 14; anchors.rightMargin: 14
                    anchors.bottom: parent.bottom; height: 1
                    color: Qt.rgba(1, 1, 1, 0.07)
                }
            }

            // Icon Picker + Auto-convert badge + Import toggle
            Item {
                property bool isLastInGroup: false
                Layout.fillWidth: true
                implicitHeight: iconCol.implicitHeight + 24

                ColumnLayout {
                    id: iconCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            Layout.fillWidth: true
                            text: "Icon (.png, .svg, .ico, or Theme Name)"
                            color: Qt.rgba(1, 1, 1, 0.88)
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            textFormat: Text.PlainText
                        }

                        MetaBadge {
                            visible: page.previewConvertedFromIco
                            text: "ICO → PNG auto-converted"
                            badgeBg: Theme.accentSurface(Theme.positive, 0.20)
                            badgeFg: Theme.positive
                        }

                        MetaBadge {
                            visible: DesktopShortcutsService.preparingIcon
                            text: "Converting..."
                            badgeBg: Theme.accentSurface(Theme.toggleActiveBlue, 0.20)
                            badgeFg: Theme.toggleActiveBlue
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        ShortcutIconBadge {
                            iconValue: page.fieldIcon
                            previewUrl: page.previewIconUrl
                            fallbackName: page.fieldName.trim().length > 0 ? page.fieldName : "A"
                            badgeSize: 28
                            bustToken: page.iconBustCounter
                        }

                        FrostedTextField {
                            value: page.fieldIcon
                            monospace: true
                            placeholder: "utilities-terminal or /path/to/icon.png|.svg|.ico"
                            onTextEdited: nextText => {
                                page.fieldIcon = nextText;
                                iconDebounceTimer.restart();
                            }
                        }

                        SettingsPillButton {
                            label: "Browse…"
                            Layout.preferredHeight: 34
                            onTriggered: iconFileDialog.open()
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1

                            Text {
                                text: "Copy icon into Reticle icon library"
                                color: Qt.rgba(1, 1, 1, 0.80)
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                font.weight: Font.Medium
                                textFormat: Text.PlainText
                            }

                            Text {
                                text: "Stores local icons in ~/.local/share/icons/reticle-apps/ so removing downloads never breaks shortcuts"
                                color: Qt.rgba(1, 1, 1, 0.44)
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                wrapMode: Text.WordWrap
                                Layout.fillWidth: true
                                textFormat: Text.PlainText
                            }
                        }

                        SettingsToggle {
                            checked: page.fieldImportIcon
                            onToggled: next => page.fieldImportIcon = next
                        }
                    }
                }

                Rectangle {
                    anchors.left: parent.left; anchors.right: parent.right
                    anchors.leftMargin: 14; anchors.rightMargin: 14
                    anchors.bottom: parent.bottom; height: 1
                    color: Qt.rgba(1, 1, 1, 0.07)
                }
            }

            // Description (Comment)
            Item {
                property bool isLastInGroup: false
                Layout.fillWidth: true
                implicitHeight: commentCol.implicitHeight + 24

                ColumnLayout {
                    id: commentCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    spacing: 6

                    Text {
                        text: "Description (Comment)"
                        color: Qt.rgba(1, 1, 1, 0.88)
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        textFormat: Text.PlainText
                    }

                    FrostedTextField {
                        value: page.fieldComment
                        placeholder: "Short subtitle shown in app launchers"
                        onTextEdited: nextText => page.fieldComment = nextText
                    }
                }

                Rectangle {
                    anchors.left: parent.left; anchors.right: parent.right
                    anchors.leftMargin: 14; anchors.rightMargin: 14
                    anchors.bottom: parent.bottom; height: 1
                    color: Qt.rgba(1, 1, 1, 0.07)
                }
            }

            // Run in Terminal toggle
            SettingsRow {
                visible: page.fieldType === "Application"
                title: "Run in Terminal"
                subtitle: "Launch this command inside your terminal emulator (Terminal=true)"

                SettingsToggle {
                    checked: page.fieldTerminal
                    onToggled: next => page.fieldTerminal = next
                }
            }

            // Categories multi-select frosted pill chips
            Item {
                property bool isLastInGroup: true
                Layout.fillWidth: true
                implicitHeight: catsCol.implicitHeight + 24

                ColumnLayout {
                    id: catsCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    spacing: 8

                    Text {
                        text: "Categories"
                        color: Qt.rgba(1, 1, 1, 0.88)
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        textFormat: Text.PlainText
                    }

                    Flow {
                        Layout.fillWidth: true
                        spacing: 6

                        Repeater {
                            model: page.displayedCategories

                            delegate: Rectangle {
                                id: catChip
                                required property string modelData
                                readonly property bool selected: page.hasCategory(modelData)

                                width: chipTxt.implicitWidth + 20
                                height: 26
                                radius: 13
                                scale: chipArea.pressed ? 0.94 : 1.0
                                color: selected
                                    ? Theme.toggleActiveBlue
                                    : (chipArea.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.075))
                                antialiasing: true

                                Behavior on color {
                                    ColorAnimation { duration: Theme.scaledDuration(130); easing.type: Easing.OutCubic }
                                }
                                Behavior on scale {
                                    NumberAnimation { duration: Theme.scaledDuration(90); easing.type: Easing.OutCubic }
                                }

                                Text {
                                    id: chipTxt
                                    anchors.centerIn: parent
                                    text: catChip.modelData
                                    color: catChip.selected ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.78)
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    font.weight: catChip.selected ? Font.DemiBold : Font.Medium
                                    textFormat: Text.PlainText
                                }

                                MouseArea {
                                    id: chipArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: page.toggleCategory(catChip.modelData)
                                }
                            }
                        }
                    }
                }
            }
        }

        // ---------------------------------------------------------------------
        // GROUP 2 — ADVANCED OPTIONS (COLLAPSIBLE, COLLAPSED BY DEFAULT)
        // ---------------------------------------------------------------------
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: advContainerCol.implicitHeight
            radius: 12
            color: Qt.rgba(1, 1, 1, 0.045)
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.07)
            clip: true
            antialiasing: true

            ColumnLayout {
                id: advContainerCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                spacing: 0

                // Disclosure header
                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 46

                    Rectangle {
                        anchors.fill: parent
                        visible: advHeaderArea.containsMouse
                        color: Qt.rgba(1, 1, 1, 0.04)
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        spacing: 10

                        Shape {
                            Layout.preferredWidth: 12
                            Layout.preferredHeight: 12
                            preferredRendererType: Shape.CurveRenderer
                            rotation: page.advancedExpanded ? 90 : 0
                            antialiasing: true

                            Behavior on rotation {
                                NumberAnimation { duration: Theme.scaledDuration(160); easing.type: Easing.OutCubic }
                            }

                            ShapePath {
                                fillColor: "transparent"
                                strokeColor: Qt.rgba(1, 1, 1, 0.64)
                                strokeWidth: 1.9
                                capStyle: ShapePath.RoundCap
                                joinStyle: ShapePath.RoundJoin
                                startX: 4.2; startY: 2.6
                                PathLine { x: 8.2; y: 6.0 }
                                PathLine { x: 4.2; y: 9.4 }
                            }
                        }

                        Text {
                            text: "Advanced Options"
                            color: Qt.rgba(1, 1, 1, 0.92)
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            textFormat: Text.PlainText
                        }

                        Text {
                            Layout.fillWidth: true
                            text: "Filename, Type, Working Dir, Env Vars, WMClass, Flags"
                            color: Qt.rgba(1, 1, 1, 0.44)
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                        }
                    }

                    MouseArea {
                        id: advHeaderArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            page.advancedExpanded = !page.advancedExpanded;
                            if (page.advancedExpanded) {
                                DesktopShortcutsService.refreshWindowClasses();
                            }
                        }
                    }
                }

                // Expanded Advanced Body
                ColumnLayout {
                    visible: page.advancedExpanded
                    Layout.fillWidth: true
                    spacing: 0

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 1
                        color: Qt.rgba(1, 1, 1, 0.07)
                    }

                    // Filename (.desktop ID) & Entry Type
                    Item {
                        Layout.fillWidth: true
                        implicitHeight: idTypeCol.implicitHeight + 24

                        ColumnLayout {
                            id: idTypeCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14
                            spacing: 12

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 12

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 5

                                    Text {
                                        text: "Filename (.desktop ID)"
                                        color: Qt.rgba(1, 1, 1, 0.84)
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                        textFormat: Text.PlainText
                                    }

                                    FrostedTextField {
                                        value: page.fieldFilename
                                        monospace: true
                                        placeholder: page.resolvedSlugFilename
                                        onTextEdited: nextText => {
                                            page.filenameManuallyEdited = true;
                                            page.fieldFilename = nextText;
                                        }
                                    }
                                }

                                ColumnLayout {
                                    spacing: 5

                                    Text {
                                        text: "Entry Type"
                                        color: Qt.rgba(1, 1, 1, 0.84)
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                        textFormat: Text.PlainText
                                    }

                                    SettingsSegmentedControl {
                                        segmentMinWidth: 92
                                        options: [
                                            { value: "Application", label: "Application" },
                                            { value: "Link", label: "Link" }
                                        ]
                                        currentValue: page.fieldType
                                        onSelected: val => page.fieldType = val
                                    }
                                }
                            }

                            // Generic Name & Keywords
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 12

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 5

                                    Text {
                                        text: "Generic Name"
                                        color: Qt.rgba(1, 1, 1, 0.84)
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                        textFormat: Text.PlainText
                                    }

                                    FrostedTextField {
                                        value: page.fieldGenericName
                                        placeholder: "e.g., Text Editor"
                                        onTextEdited: nextText => page.fieldGenericName = nextText
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 5

                                    Text {
                                        text: "Search Keywords (comma-separated)"
                                        color: Qt.rgba(1, 1, 1, 0.84)
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                        textFormat: Text.PlainText
                                    }

                                    FrostedTextField {
                                        value: page.fieldKeywords
                                        placeholder: "tool, script, custom"
                                        onTextEdited: nextText => page.fieldKeywords = nextText
                                    }
                                }
                            }

                            // Working Directory (Path)
                            ColumnLayout {
                                visible: page.fieldType === "Application"
                                Layout.fillWidth: true
                                spacing: 5

                                Text {
                                    text: "Working Directory (Path)"
                                    color: Qt.rgba(1, 1, 1, 0.84)
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    font.weight: Font.Medium
                                    textFormat: Text.PlainText
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    FrostedTextField {
                                        value: page.fieldPath
                                        monospace: true
                                        placeholder: "/home/user/project"
                                        onTextEdited: nextText => page.fieldPath = nextText
                                    }

                                    SettingsPillButton {
                                        label: "Browse…"
                                        Layout.preferredHeight: 34
                                        onTriggered: workDirDialog.open()
                                    }
                                }
                            }

                            // Environment Variables (multi-line KEY=VALUE)
                            ColumnLayout {
                                visible: page.fieldType === "Application"
                                Layout.fillWidth: true
                                spacing: 5

                                Text {
                                    text: "Environment Variables (one KEY=VALUE per line)"
                                    color: Qt.rgba(1, 1, 1, 0.84)
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    font.weight: Font.Medium
                                    textFormat: Text.PlainText
                                }

                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: Math.max(66, Math.min(130, envEdit.contentHeight + 16))
                                    radius: 8
                                    color: envEdit.activeFocus ? Qt.rgba(1, 1, 1, 0.11) : Qt.rgba(1, 1, 1, 0.065)
                                    border.width: 1
                                    border.color: envEdit.activeFocus
                                        ? Theme.accentSurface(Theme.toggleActiveBlue, 0.78)
                                        : Qt.rgba(1, 1, 1, 0.10)
                                    clip: true
                                    antialiasing: true

                                    Text {
                                        anchors.left: parent.left
                                        anchors.top: parent.top
                                        anchors.margins: 10
                                        visible: envEdit.text.length === 0
                                        text: "QT_SCALE_FACTOR=1.25\nELECTRON_OZONE_PLATFORM_HINT=auto"
                                        color: Qt.rgba(1, 1, 1, 0.34)
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                        textFormat: Text.PlainText
                                    }

                                    TextEdit {
                                        id: envEdit
                                        anchors.fill: parent
                                        anchors.margins: 10
                                        color: "#FFFFFF"
                                        selectionColor: Theme.accentSurface(Theme.toggleActiveBlue, 0.42)
                                        selectedTextColor: "#FFFFFF"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                        selectByMouse: true
                                        wrapMode: TextEdit.WrapAnywhere

                                        Component.onCompleted: text = page.fieldEnvVars
                                        Connections {
                                            target: page
                                            function onFieldEnvVarsChanged() {
                                                if (envEdit.text !== page.fieldEnvVars) {
                                                    envEdit.text = page.fieldEnvVars;
                                                }
                                            }
                                        }
                                        onTextChanged: {
                                            if (text !== page.fieldEnvVars) {
                                                page.fieldEnvVars = text;
                                            }
                                        }
                                    }
                                }
                            }

                            // StartupWMClass + Pick Open Window dropdown
                            ColumnLayout {
                                visible: page.fieldType === "Application"
                                Layout.fillWidth: true
                                spacing: 5

                                Text {
                                    text: "Window Class (StartupWMClass)"
                                    color: Qt.rgba(1, 1, 1, 0.84)
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    font.weight: Font.Medium
                                    textFormat: Text.PlainText
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    FrostedTextField {
                                        value: page.fieldStartupWMClass
                                        monospace: true
                                        placeholder: "e.g., firefox or kitty"
                                        onTextEdited: nextText => page.fieldStartupWMClass = nextText
                                    }

                                    SettingsDropdown {
                                        overlayHost: page.overlayHost
                                        options: page.openWindowDropdownOptions
                                        currentValue: page.fieldStartupWMClass
                                        placeholder: page.openWindowDropdownOptions.length > 0 ? "Pick Open Window" : "No Open Windows"
                                        buttonWidth: 196
                                        enabled: page.openWindowDropdownOptions.length > 0
                                        onActivated: cls => page.fieldStartupWMClass = cls
                                    }

                                    SettingsPillButton {
                                        label: "↻"
                                        Layout.preferredHeight: 30
                                        onTriggered: DesktopShortcutsService.refreshWindowClasses()
                                    }
                                }
                            }

                            // TryExec & MimeTypes
                            RowLayout {
                                visible: page.fieldType === "Application"
                                Layout.fillWidth: true
                                spacing: 12

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 5

                                    Text {
                                        text: "Executable Check (TryExec)"
                                        color: Qt.rgba(1, 1, 1, 0.84)
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                        textFormat: Text.PlainText
                                    }

                                    FrostedTextField {
                                        value: page.fieldTryExec
                                        monospace: true
                                        placeholder: "Optional binary path"
                                        onTextEdited: nextText => page.fieldTryExec = nextText
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 5

                                    Text {
                                        text: "MIME Types (MimeType)"
                                        color: Qt.rgba(1, 1, 1, 0.84)
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                        textFormat: Text.PlainText
                                    }

                                    FrostedTextField {
                                        value: page.fieldMimeTypes
                                        monospace: true
                                        placeholder: "text/plain; application/json"
                                        onTextEdited: nextText => page.fieldMimeTypes = nextText
                                    }
                                }
                            }
                        }
                    }

                    // Flags rows
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.leftMargin: 14
                        Layout.rightMargin: 14
                        Layout.preferredHeight: 1
                        color: Qt.rgba(1, 1, 1, 0.07)
                    }

                    SettingsRow {
                        visible: page.fieldType === "Application"
                        title: "Startup Notification"
                        subtitle: "Notify desktop launcher while app initializes (StartupNotify)"

                        SettingsToggle {
                            checked: page.fieldStartupNotify
                            onToggled: next => page.fieldStartupNotify = next
                        }
                    }

                    SettingsRow {
                        visible: page.fieldType === "Application"
                        title: "Prefer Discrete GPU"
                        subtitle: "Request non-default dedicated GPU if available (PrefersNonDefaultGPU)"

                        SettingsToggle {
                            checked: page.fieldPrefersNonDefaultGPU
                            onToggled: next => page.fieldPrefersNonDefaultGPU = next
                        }
                    }

                    SettingsRow {
                        title: "Hide from Launcher"
                        subtitle: "Keep shortcut installed without showing in app menus (NoDisplay)"

                        SettingsToggle {
                            checked: page.fieldNoDisplay
                            onToggled: next => page.fieldNoDisplay = next
                        }
                    }

                    SettingsRow {
                        visible: page.fieldType === "Application"
                        isLastInGroup: true
                        title: "Single Main Window"
                        subtitle: "Signal that this app runs as a single main window (SingleMainWindow)"

                        SettingsToggle {
                            checked: page.fieldSingleMainWindow
                            onToggled: next => page.fieldSingleMainWindow = next
                        }
                    }
                }
            }
        }

        // ---------------------------------------------------------------------
        // GROUP 3 — LIVE RAW .desktop PREVIEW (COLLAPSIBLE MONOSPACE BLOCK)
        // ---------------------------------------------------------------------
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: rawPreviewCol.implicitHeight
            radius: 12
            color: Qt.rgba(1, 1, 1, 0.045)
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.07)
            clip: true
            antialiasing: true

            ColumnLayout {
                id: rawPreviewCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                spacing: 0

                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 44

                    Rectangle {
                        anchors.fill: parent
                        visible: rawHeaderArea.containsMouse
                        color: Qt.rgba(1, 1, 1, 0.04)
                    }

                    MouseArea {
                        id: rawHeaderArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: page.rawPreviewExpanded = !page.rawPreviewExpanded
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 12
                        spacing: 10

                        Shape {
                            Layout.preferredWidth: 12
                            Layout.preferredHeight: 12
                            preferredRendererType: Shape.CurveRenderer
                            rotation: page.rawPreviewExpanded ? 90 : 0
                            antialiasing: true

                            Behavior on rotation {
                                NumberAnimation { duration: Theme.scaledDuration(160); easing.type: Easing.OutCubic }
                            }

                            ShapePath {
                                fillColor: "transparent"
                                strokeColor: Qt.rgba(1, 1, 1, 0.64)
                                strokeWidth: 1.9
                                capStyle: ShapePath.RoundCap
                                joinStyle: ShapePath.RoundJoin
                                startX: 4.2; startY: 2.6
                                PathLine { x: 8.2; y: 6.0 }
                                PathLine { x: 4.2; y: 9.4 }
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: "Live Raw .desktop Preview"
                            color: Qt.rgba(1, 1, 1, 0.90)
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                            textFormat: Text.PlainText
                        }

                        Rectangle {
                            Layout.preferredWidth: copyRawTxt.implicitWidth + 16
                            Layout.preferredHeight: 24
                            radius: 7
                            color: page.rawCopied
                                ? Theme.accentSurface(Theme.positive, 0.24)
                                : (copyRawArea.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.08))
                            antialiasing: true

                            Text {
                                id: copyRawTxt
                                anchors.centerIn: parent
                                text: page.rawCopied ? "Copied" : "Copy Raw"
                                color: page.rawCopied ? Theme.positive : Qt.rgba(1, 1, 1, 0.78)
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                font.weight: Font.Medium
                                textFormat: Text.PlainText
                            }

                            MouseArea {
                                id: copyRawArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    SettingsService.copyToClipboard(page.liveRawDesktopText);
                                    page.rawCopied = true;
                                    rawCopiedResetTimer.restart();
                                }
                            }
                        }
                    }
                }

                Item {
                    visible: page.rawPreviewExpanded
                    Layout.fillWidth: true
                    implicitHeight: rawCodeText.implicitHeight + 24

                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        height: 1
                        color: Qt.rgba(1, 1, 1, 0.07)
                    }

                    Rectangle {
                        anchors.fill: parent
                        anchors.topMargin: 1
                        color: Qt.rgba(0, 0, 0, 0.28)
                    }

                    TextEdit {
                        id: rawCodeText
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 12
                        readOnly: true
                        selectByMouse: true
                        text: page.liveRawDesktopText
                        color: Qt.rgba(1, 1, 1, 0.80)
                        selectionColor: Theme.accentSurface(Theme.toggleActiveBlue, 0.40)
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        wrapMode: TextEdit.WrapAnywhere
                    }
                }
            }
        }

        // Inline validation error (if submit failed local validation)
        Rectangle {
            visible: page.validationError.length > 0
            Layout.fillWidth: true
            Layout.preferredHeight: valErrTxt.implicitHeight + 16
            radius: 10
            color: Theme.accentSurface(Theme.critical, 0.16)
            antialiasing: true

            Text {
                id: valErrTxt
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                text: page.validationError
                color: Theme.critical
                font.family: Theme.fontFamily
                font.pixelSize: 12
                font.weight: Font.Medium
                wrapMode: Text.WordWrap
                textFormat: Text.PlainText
            }
        }

        // ---------------------------------------------------------------------
        // BOTTOM ACTION BAR
        // ---------------------------------------------------------------------
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 54
            radius: 12
            color: Qt.rgba(1, 1, 1, 0.05)
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.08)
            antialiasing: true

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 10

                SettingsPillButton {
                    label: "Cancel"
                    Layout.preferredHeight: 32
                    onTriggered: {
                        page.editorMode = false;
                        page.validationError = "";
                    }
                }

                Item { Layout.fillWidth: true }

                SettingsPillButton {
                    visible: page.isEditingExisting && page.originalFilename.length > 0
                    label: "Test Launch"
                    Layout.preferredHeight: 32
                    onTriggered: DesktopShortcutsService.launchEntry(page.originalFilename)
                }

                SettingsPillButton {
                    label: DesktopShortcutsService.saving
                        ? "Saving..."
                        : (page.isEditingExisting ? "Save Changes" : "Create Shortcut")
                    primary: true
                    enabled: !DesktopShortcutsService.saving
                    Layout.preferredHeight: 32
                    onTriggered: page.submitEditor()
                }
            }
        }
    }
}
