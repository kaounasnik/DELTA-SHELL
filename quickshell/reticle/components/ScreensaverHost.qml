import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import "../core"

// Crash-proof reusable Screensaver renderer (16:9 Settings preview & Phase 9 full-screen overlay).
// Supports:
//   - .qml plugins via async Loader with error boundary (Standard Contract: running, accentColor, isPreview)
//   - .mp4 / .webm videos via isolated dynamic TrailerVideoPlayer.qml (QtMultimedia optional, muted loop)
//   - .gif animated images via AnimatedImage (paused/unloaded when running === false)
//   - .png / .jpg / .jpeg static images via Image (smooth + mipmap)
Item {
    id: host

    property var screensaverItem: null
    property bool running: false
    property bool isPreview: false
    property color accentColor: Theme.systemAccent
    property int reloadRevision: 0

    readonly property string kind: (screensaverItem && screensaverItem.kind)
        ? String(screensaverItem.kind)
        : ""
    readonly property string filePath: (screensaverItem && screensaverItem.path)
        ? String(screensaverItem.path)
        : ""
    readonly property string displayName: (screensaverItem && screensaverItem.name)
        ? String(screensaverItem.name)
        : ""
    readonly property string fileUrl: toFileUrl(filePath)

    readonly property bool shouldLoadQml: running && kind === "qml" && filePath.length > 0
    readonly property bool shouldMountVideo: running && kind === "video" && fileUrl.length > 0 && !videoError

    property bool qmlRuntimeError: false
    property bool videoError: false
    property var _videoComponent: null
    property var _videoInstance: null

    readonly property bool hasError: running && (
        (kind === "qml" && (qmlLoader.status === Loader.Error || qmlRuntimeError))
        || (kind === "video" && videoError)
        || (kind === "gif" && gifImage.status === AnimatedImage.Error)
        || (kind === "image" && staticImage.status === Image.Error)
    )

    readonly property string errorTitle: {
        if (kind === "qml") return "Custom QML Error — Check syntax";
        if (kind === "video") return "Video Playback Error — Check codec";
        if (kind === "gif") return "GIF Load Error — Check file";
        if (kind === "image") return "Image Load Error — Check file";
        return "Screensaver Error";
    }

    function toFileUrl(rawPath) {
        if (!rawPath || typeof rawPath !== "string") {
            return "";
        }
        const trimmed = rawPath.trim();
        if (trimmed.length === 0) {
            return "";
        }
        if (trimmed.indexOf("file://") === 0) {
            return trimmed;
        }
        const segments = trimmed.split("/");
        for (let i = 0; i < segments.length; ++i) {
            segments[i] = encodeURIComponent(segments[i]);
        }
        return "file://" + segments.join("/");
    }

    function _syncQmlProps() {
        const it = qmlLoader.item;
        if (!it) {
            return;
        }
        try {
            if ("running" in it) {
                it.running = host.running;
            }
            if ("accentColor" in it) {
                it.accentColor = host.accentColor;
            }
            if ("isPreview" in it) {
                it.isPreview = host.isPreview;
            }
        } catch (e) {
            console.warn("[Reticle:ScreensaverHost] Custom QML runtime error:", e);
            host.qmlRuntimeError = true;
        }
    }

    function _destroyVideo() {
        if (_videoInstance) {
            _videoInstance.active = false;
            _videoInstance.destroy();
            _videoInstance = null;
        }
    }

    function _syncVideoLoader() {
        if (!shouldMountVideo) {
            _destroyVideo();
            return;
        }
        if (_videoInstance) {
            _videoInstance.sourceUrl = host.fileUrl;
            _videoInstance.muted = true;
            _videoInstance.showControls = false;
            _videoInstance.active = true;
            return;
        }
        if (!_videoComponent) {
            _videoComponent = Qt.createComponent(Qt.resolvedUrl("../center/TrailerVideoPlayer.qml"));
        }
        if (_videoComponent.status === Component.Error) {
            console.warn("[Reticle:ScreensaverHost] QtMultimedia unavailable:", _videoComponent.errorString());
            videoError = true;
            return;
        }
        if (_videoComponent.status === Component.Ready) {
            const obj = _videoComponent.createObject(videoHost, {
                "sourceUrl": host.fileUrl,
                "active": true,
                "muted": true,
                "showControls": false
            });
            if (!obj) {
                videoError = true;
                return;
            }
            obj.loadFailed.connect(() => {
                host.videoError = true;
                host._destroyVideo();
            });
            _videoInstance = obj;
        }
    }

    onFilePathChanged: {
        qmlRuntimeError = false;
        videoError = false;
        _syncVideoLoader();
    }

    onReloadRevisionChanged: {
        qmlRuntimeError = false;
        videoError = false;
    }

    onShouldMountVideoChanged: _syncVideoLoader()

    onRunningChanged: {
        _syncQmlProps();
        if (!running) {
            _destroyVideo();
        } else {
            if (kind === "video" && videoError) {
                videoError = false;
            }
            _syncVideoLoader();
        }
    }

    onAccentColorChanged: _syncQmlProps()
    onIsPreviewChanged: _syncQmlProps()

    Component.onCompleted: _syncVideoLoader()
    Component.onDestruction: _destroyVideo()

    // Pure #000000 OLED backdrop
    Rectangle {
        anchors.fill: parent
        color: "#000000"
    }

    // 1. .qml Plugin Loader (isolated & crash-proof)
    Loader {
        id: qmlLoader
        anchors.fill: parent
        active: host.shouldLoadQml
        asynchronous: true
        visible: status === Loader.Ready && !host.qmlRuntimeError
        source: {
            if (!host.shouldLoadQml) {
                return "";
            }
            // Append query revision so edited custom QML files recompile instead of hitting QQmlEngine cache
            const base = host.fileUrl;
            const rev = host.reloadRevision;
            return rev > 0 ? (base + "?rev=" + rev) : base;
        }

        onStatusChanged: {
            if (status === Loader.Ready) {
                host.qmlRuntimeError = false;
                host._syncQmlProps();
            } else if (status === Loader.Error) {
                console.warn("[Reticle:ScreensaverHost] Failed to load QML screensaver:", host.filePath);
            }
        }

        onItemChanged: {
            if (item) {
                host._syncQmlProps();
            }
        }
    }

    // 2. .mp4 / .webm Dynamic QtMultimedia Host
    Item {
        id: videoHost
        anchors.fill: parent
        visible: host._videoInstance !== null && !host.videoError
    }

    // 3. .gif Animated Image Renderer (0% CPU when running === false)
    AnimatedImage {
        id: gifImage
        anchors.fill: parent
        visible: host.running && host.kind === "gif" && status === AnimatedImage.Ready
        source: (host.running && host.kind === "gif" && host.fileUrl.length > 0) ? host.fileUrl : ""
        playing: host.running && host.kind === "gif"
        paused: !playing
        asynchronous: true
        cache: false
        smooth: true
        fillMode: Image.PreserveAspectCrop
    }

    // 4. .png / .jpg / .jpeg Static Image Renderer
    Image {
        id: staticImage
        anchors.fill: parent
        visible: host.running && host.kind === "image" && status === Image.Ready
        source: (host.running && host.kind === "image" && host.fileUrl.length > 0) ? host.fileUrl : ""
        asynchronous: true
        smooth: true
        mipmap: true
        cache: true
        fillMode: Image.PreserveAspectCrop
    }

    // Frosted Apple-style Error Card (never crashes qs -c reticle)
    Rectangle {
        visible: host.hasError
        anchors.centerIn: parent
        width: Math.min(parent.width - (host.isPreview ? 24 : 64), Math.max(host.isPreview ? 220 : 320, errCol.implicitWidth + 32))
        height: errCol.implicitHeight + (host.isPreview ? 24 : 36)
        radius: host.isPreview ? 10 : 16
        color: Qt.rgba(20 / 255.0, 20 / 255.0, 24 / 255.0, 0.90)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.12)
        antialiasing: true

        ColumnLayout {
            id: errCol
            anchors.centerIn: parent
            spacing: host.isPreview ? 6 : 10

            // SF-style solid warning triangle
            Shape {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: host.isPreview ? 22 : 34
                Layout.preferredHeight: host.isPreview ? 22 : 34
                preferredRendererType: Shape.CurveRenderer
                antialiasing: true

                ShapePath {
                    fillColor: Theme.critical
                    strokeColor: "transparent"
                    startX: host.isPreview ? 11 : 17
                    startY: host.isPreview ? 2.5 : 4.0
                    PathLine { x: host.isPreview ? 20.5 : 31.5; y: host.isPreview ? 19.0 : 29.5 }
                    PathLine { x: host.isPreview ? 1.5 : 2.5; y: host.isPreview ? 19.0 : 29.5 }
                    PathLine { x: host.isPreview ? 11 : 17; y: host.isPreview ? 2.5 : 4.0 }
                }

                ShapePath {
                    fillColor: "transparent"
                    strokeColor: "#000000"
                    strokeWidth: host.isPreview ? 2.0 : 3.0
                    capStyle: ShapePath.RoundCap
                    startX: host.isPreview ? 11 : 17
                    startY: host.isPreview ? 8.2 : 12.5
                    PathLine { x: host.isPreview ? 11 : 17; y: host.isPreview ? 13.0 : 20.0 }
                }

                ShapePath {
                    fillColor: "#000000"
                    strokeColor: "transparent"
                    PathAngleArc {
                        centerX: host.isPreview ? 11 : 17
                        centerY: host.isPreview ? 16.0 : 24.8
                        radiusX: host.isPreview ? 1.15 : 1.75
                        radiusY: host.isPreview ? 1.15 : 1.75
                        startAngle: 0
                        sweepAngle: 360
                    }
                }
            }

            Text {
                Layout.alignment: Qt.AlignHCenter
                Layout.maximumWidth: host.width - 48
                text: host.errorTitle
                color: "#FFFFFF"
                font.family: Theme.fontFamily
                font.pixelSize: host.isPreview ? 11 : 16
                font.weight: Font.DemiBold
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                textFormat: Text.PlainText
            }

            Text {
                visible: host.displayName.length > 0
                Layout.alignment: Qt.AlignHCenter
                Layout.maximumWidth: host.width - 48
                text: host.displayName
                color: Theme.mutedGrey
                font.family: Theme.monoFontFamily
                font.pixelSize: host.isPreview ? 10 : 12
                font.weight: Font.Medium
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideMiddle
                textFormat: Text.PlainText
            }
        }
    }
}
