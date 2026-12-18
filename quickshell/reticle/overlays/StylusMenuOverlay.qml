import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "../core"
import "../services"

Scope {
    id: menuRoot

    property string activeScreenName: ""

    readonly property int ringSize: 224
    readonly property int hubDiameter: 66
    readonly property int outerRadius: ringSize / 2
    readonly property int innerRadius: hubDiameter / 2
    readonly property int iconOrbitRadius: Math.round((outerRadius + innerRadius) / 2)

    readonly property var wedges: [
        { id: "screenshot_region", label: "Screenshot",   shortLabel: "Snap" },
        { id: "undo",              label: "Undo (Ctrl+Z)", shortLabel: "Undo" },
        { id: "clipboard",         label: "Clipboard",    shortLabel: "Clip" },
        { id: "right_click",       label: "Right Click",  shortLabel: "R-Click" },
        { id: "osk",               label: "Keyboard",     shortLabel: "OSK" },
        { id: "passthrough",       label: TabletService.stylusPassthroughOverride ? "Resume Map" : "Pass-Through", shortLabel: "Pass" }
    ]

    function resolveFocusedScreenName() {
        const screens = Quickshell.screens;
        if (!screens || screens.length === 0) {
            return "";
        }
        const mx = TabletService.stylusMenuX;
        const my = TabletService.stylusMenuY;
        if (mx >= 0 && my >= 0) {
            for (let i = 0; i < screens.length; ++i) {
                const s = screens[i];
                if (s && mx >= s.x && mx < (s.x + s.width) && my >= s.y && my < (s.y + s.height)) {
                    return s.name;
                }
            }
        }
        const focused = Hyprland.focusedMonitor;
        if (focused && focused.name && focused.name.length > 0) {
            for (let j = 0; j < screens.length; ++j) {
                if (screens[j] && screens[j].name === focused.name) {
                    return focused.name;
                }
            }
        }
        return screens[0] ? screens[0].name : "";
    }

    Connections {
        target: TabletService
        function onStylusMenuOpenChanged() {
            if (TabletService.stylusMenuOpen) {
                menuRoot.activeScreenName = menuRoot.resolveFocusedScreenName();
            }
        }
    }

    Component.onCompleted: {
        activeScreenName = resolveFocusedScreenName();
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: menuWin

            required property var modelData
            screen: modelData

            property real popProgress: 0.0
            property int hoveredWedge: -1
            property int pressedWedge: -1
            property string pendingInjectAction: ""

            readonly property bool isTargetScreen: {
                const screens = Quickshell.screens;
                if (!modelData || !screens || screens.length === 0) {
                    return false;
                }
                if (menuRoot.activeScreenName.length > 0) {
                    return modelData.name === menuRoot.activeScreenName;
                }
                return modelData === screens[0];
            }

            readonly property bool wantVisible: TabletService.stylusMenuOpen
                && !ShellState.screenLocked
                && isTargetScreen

            readonly property real screenW: (screen && screen.width > 0) ? screen.width : 1920
            readonly property real screenH: (screen && screen.height > 0) ? screen.height : 1200
            readonly property real localTargetX: (TabletService.stylusMenuX >= 0 && screen)
                ? (TabletService.stylusMenuX - screen.x)
                : (screenW * 0.5)
            readonly property real localTargetY: (TabletService.stylusMenuY >= 0 && screen)
                ? (TabletService.stylusMenuY - screen.y)
                : (screenH * 0.5)
            readonly property real clampedCenterX: Math.max(
                menuRoot.outerRadius + 16,
                Math.min(screenW - menuRoot.outerRadius - 16, localTargetX)
            )
            readonly property real clampedCenterY: Math.max(
                menuRoot.outerRadius + 16,
                Math.min(screenH - menuRoot.outerRadius - 16, localTargetY)
            )

            visible: wantVisible || popAnim.running || popProgress > 0.001
            color: "transparent"

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "reticle-stylus-menu"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: wantVisible ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

            HyprlandFocusGrab {
                active: menuWin.wantVisible
                windows: [menuWin]
                onCleared: {
                    if (TabletService.stylusMenuOpen) {
                        TabletService.closeStylusMenu();
                    }
                }
            }

            NumberAnimation {
                id: popAnim
                target: menuWin
                property: "popProgress"
            }

            Timer {
                id: injectDelayTimer
                interval: 55
                repeat: false
                onTriggered: {
                    const act = menuWin.pendingInjectAction;
                    menuWin.pendingInjectAction = "";
                    if (act.length > 0) {
                        TabletService.injectStylusAction(act);
                    }
                }
            }

            onWantVisibleChanged: {
                popAnim.stop();
                if (wantVisible) {
                    hoveredWedge = -1;
                    pressedWedge = -1;
                    popAnim.to = 1.0;
                    popAnim.duration = Theme.scaledDuration(140);
                    popAnim.easing.type = Easing.OutCubic;
                    popAnim.start();
                    Qt.callLater(() => menuKeyScope.forceActiveFocus());
                } else {
                    popAnim.to = 0.0;
                    popAnim.duration = Theme.scaledDuration(110);
                    popAnim.easing.type = Easing.InCubic;
                    popAnim.start();
                }
            }

            function triggerWedge(idx) {
                if (idx < 0 || idx >= menuRoot.wedges.length) {
                    return;
                }
                const id = menuRoot.wedges[idx].id;
                if (id === "screenshot_region") {
                    TabletService.closeStylusMenu();
                    ScreenshotService.captureRegion();
                } else if (id === "undo") {
                    pendingInjectAction = "undo";
                    TabletService.closeStylusMenu();
                    injectDelayTimer.restart();
                } else if (id === "clipboard") {
                    TabletService.closeStylusMenu();
                    ClipboardService.open();
                } else if (id === "right_click") {
                    pendingInjectAction = "right_click";
                    TabletService.closeStylusMenu();
                    injectDelayTimer.restart();
                } else if (id === "osk") {
                    TabletService.closeStylusMenu();
                    TabletService.toggleOsk();
                } else if (id === "passthrough") {
                    TabletService.toggleStylusPassthrough();
                    TabletService.closeStylusMenu();
                }
            }

            function wedgeForPoint(px, py) {
                const dx = px - (menuRoot.ringSize * 0.5);
                const dy = py - (menuRoot.ringSize * 0.5);
                const dist = Math.hypot(dx, dy);
                if (dist < (menuRoot.innerRadius + 2) || dist > menuRoot.outerRadius) {
                    return -1;
                }
                // Wedge 0 starts centered at top (-90 deg) and sweeps clockwise 60 deg per wedge
                let deg = (Math.atan2(dy, dx) * 180.0 / Math.PI) + 120.0;
                while (deg < 0) deg += 360.0;
                while (deg >= 360.0) deg -= 360.0;
                return Math.min(5, Math.max(0, Math.floor(deg / 60.0)));
            }

            FocusScope {
                id: menuKeyScope
                anchors.fill: parent
                focus: menuWin.wantVisible

                Keys.onEscapePressed: event => {
                    TabletService.closeStylusMenu();
                    event.accepted = true;
                }
            }

            // Click anywhere outside the circular wheel to dismiss
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                onPressed: TabletService.closeStylusMenu()
            }

            // Floating Frosted Circular Radial Ring (~224px)
            Item {
                id: ringContainer
                width: menuRoot.ringSize
                height: menuRoot.ringSize
                x: Math.round(menuWin.clampedCenterX - width * 0.5)
                y: Math.round(menuWin.clampedCenterY - height * 0.5)
                opacity: menuWin.popProgress
                scale: SettingsService.reduceMotion ? 1.0 : (0.88 + 0.12 * menuWin.popProgress)
                transformOrigin: Item.Center

                // Outer frosted disc
                Rectangle {
                    id: outerDisc
                    anchors.fill: parent
                    radius: width / 2
                    color: Theme.shadeBg
                    border.width: 1
                    border.color: Theme.shadeBorder
                    antialiasing: true
                }

                // Subtle wedge separator lines + active wedge sector fill
                Canvas {
                    id: wedgeCanvas
                    anchors.fill: parent
                    antialiasing: true

                    readonly property int activeIdx: menuWin.hoveredWedge
                    readonly property bool pressedState: menuWin.pressedWedge >= 0
                    readonly property bool ptActive: TabletService.stylusPassthroughOverride
                    readonly property color fillAccent: Theme.accentSurface(
                        Theme.systemAccent,
                        pressedState ? 0.34 : 0.22
                    )
                    readonly property color ptFill: Theme.accentSurface(
                        Theme.toggleActiveBlue,
                        pressedState ? 0.42 : 0.28
                    )
                    readonly property color dividerColor: Theme.isLight
                        ? Qt.rgba(0, 0, 0, 0.10)
                        : Qt.rgba(1, 1, 1, 0.08)

                    onActiveIdxChanged: requestPaint()
                    onPressedStateChanged: requestPaint()
                    onPtActiveChanged: requestPaint()
                    onVisibleChanged: if (visible) requestPaint()

                    onPaint: {
                        const ctx = getContext("2d");
                        ctx.clearRect(0, 0, width, height);
                        const cx = width * 0.5;
                        const cy = height * 0.5;
                        const rIn = menuRoot.innerRadius + 2;
                        const rOut = menuRoot.outerRadius - 2;

                        // Active or passthrough wedge sector fill
                        for (let i = 0; i < 6; ++i) {
                            const isHov = (i === activeIdx);
                            const isPt = (i === 5 && ptActive);
                            if (!isHov && !isPt) continue;
                            const a0 = ((-120 + i * 60) * Math.PI) / 180.0;
                            const a1 = ((-60 + i * 60) * Math.PI) / 180.0;
                            ctx.beginPath();
                            ctx.arc(cx, cy, rOut, a0, a1, false);
                            ctx.arc(cx, cy, rIn, a1, a0, true);
                            ctx.closePath();
                            ctx.fillStyle = isPt ? ptFill : fillAccent;
                            ctx.fill();
                        }

                        // Subtle 60-degree radial dividers
                        ctx.strokeStyle = dividerColor;
                        ctx.lineWidth = 1;
                        for (let s = 0; s < 6; ++s) {
                            const ang = ((-120 + s * 60) * Math.PI) / 180.0;
                            ctx.beginPath();
                            ctx.moveTo(cx + Math.cos(ang) * rIn, cy + Math.sin(ang) * rIn);
                            ctx.lineTo(cx + Math.cos(ang) * rOut, cy + Math.sin(ang) * rOut);
                            ctx.stroke();
                        }
                    }
                }

                // 6 Crisp SF-Symbol Style Vector Icons
                Repeater {
                    model: menuRoot.wedges

                    delegate: Item {
                        id: wedgeIconHost
                        required property var modelData
                        required property int index

                        readonly property real midAngleRad: ((-90.0 + index * 60.0) * Math.PI) / 180.0
                        readonly property bool isHovered: menuWin.hoveredWedge === index
                        readonly property bool isPressed: menuWin.pressedWedge === index
                        readonly property bool isPassthroughActive: index === 5 && TabletService.stylusPassthroughOverride
                        readonly property color iconColor: (isHovered || isPassthroughActive)
                            ? "#FFFFFF"
                            : Theme.textPrimary

                        width: 30
                        height: 30
                        x: Math.round(menuRoot.ringSize * 0.5 + Math.cos(midAngleRad) * menuRoot.iconOrbitRadius - width * 0.5)
                        y: Math.round(menuRoot.ringSize * 0.5 + Math.sin(midAngleRad) * menuRoot.iconOrbitRadius - height * 0.5)
                        scale: isPressed ? 0.92 : (isHovered ? 1.08 : 1.0)

                        Behavior on scale {
                            NumberAnimation { duration: Theme.scaledDuration(120); easing.type: Easing.OutCubic }
                        }

                        // 0: Region Screenshot (dashed viewfinder + center dot)
                        Shape {
                            visible: wedgeIconHost.index === 0
                            anchors.centerIn: parent
                            width: 22; height: 22
                            preferredRendererType: Shape.CurveRenderer
                            antialiasing: true
                            ShapePath {
                                fillColor: "transparent"
                                strokeColor: wedgeIconHost.iconColor
                                strokeWidth: 2.1
                                capStyle: ShapePath.RoundCap
                                joinStyle: ShapePath.RoundJoin
                                startX: 4; startY: 8
                                PathLine { x: 4; y: 4 }
                                PathLine { x: 8; y: 4 }
                                PathMove { x: 14; y: 4 }
                                PathLine { x: 18; y: 4 }
                                PathLine { x: 18; y: 8 }
                                PathMove { x: 18; y: 14 }
                                PathLine { x: 18; y: 18 }
                                PathLine { x: 14; y: 18 }
                                PathMove { x: 8; y: 18 }
                                PathLine { x: 4; y: 18 }
                                PathLine { x: 4; y: 14 }
                            }
                            ShapePath {
                                fillColor: wedgeIconHost.iconColor
                                strokeColor: "transparent"
                                PathAngleArc { centerX: 11; centerY: 11; radiusX: 2.4; radiusY: 2.4; startAngle: 0; sweepAngle: 360 }
                            }
                        }

                        // 1: Undo (curved return arrow)
                        Shape {
                            visible: wedgeIconHost.index === 1
                            anchors.centerIn: parent
                            width: 22; height: 22
                            preferredRendererType: Shape.CurveRenderer
                            antialiasing: true
                            ShapePath {
                                fillColor: "transparent"
                                strokeColor: wedgeIconHost.iconColor
                                strokeWidth: 2.2
                                capStyle: ShapePath.RoundCap
                                joinStyle: ShapePath.RoundJoin
                                startX: 8; startY: 4.5
                                PathLine { x: 4; y: 8.5 }
                                PathLine { x: 8; y: 12.5 }
                            }
                            ShapePath {
                                fillColor: "transparent"
                                strokeColor: wedgeIconHost.iconColor
                                strokeWidth: 2.2
                                capStyle: ShapePath.RoundCap
                                startX: 4.5; startY: 8.5
                                PathLine { x: 13.5; y: 8.5 }
                                PathAngleArc { centerX: 13.5; centerY: 13.0; radiusX: 4.5; radiusY: 4.5; startAngle: -90; sweepAngle: 180 }
                                PathLine { x: 8.0; y: 17.5 }
                            }
                        }

                        // 2: Clipboard (board + top clip)
                        Shape {
                            visible: wedgeIconHost.index === 2
                            anchors.centerIn: parent
                            width: 22; height: 22
                            preferredRendererType: Shape.CurveRenderer
                            antialiasing: true
                            ShapePath {
                                fillColor: "transparent"
                                strokeColor: wedgeIconHost.iconColor
                                strokeWidth: 2.1
                                capStyle: ShapePath.RoundCap
                                joinStyle: ShapePath.RoundJoin
                                startX: 7.5; startY: 5.5
                                PathLine { x: 5.5; y: 5.5 }
                                PathLine { x: 5.5; y: 18.5 }
                                PathLine { x: 16.5; y: 18.5 }
                                PathLine { x: 16.5; y: 5.5 }
                                PathLine { x: 14.5; y: 5.5 }
                            }
                            ShapePath {
                                fillColor: "transparent"
                                strokeColor: wedgeIconHost.iconColor
                                strokeWidth: 2.1
                                capStyle: ShapePath.RoundCap
                                joinStyle: ShapePath.RoundJoin
                                startX: 8; startY: 3.5
                                PathLine { x: 14; y: 3.5 }
                                PathLine { x: 14; y: 7.0 }
                                PathLine { x: 8; y: 7.0 }
                                PathLine { x: 8; y: 3.5 }
                            }
                        }

                        // 3: Right Click (mouse silhouette with highlighted right button)
                        Shape {
                            visible: wedgeIconHost.index === 3
                            anchors.centerIn: parent
                            width: 22; height: 22
                            preferredRendererType: Shape.CurveRenderer
                            antialiasing: true
                            ShapePath {
                                fillColor: "transparent"
                                strokeColor: wedgeIconHost.iconColor
                                strokeWidth: 2.1
                                capStyle: ShapePath.RoundCap
                                joinStyle: ShapePath.RoundJoin
                                startX: 11; startY: 3.5
                                PathLine { x: 15.5; y: 3.5 }
                                PathLine { x: 16.5; y: 6.5 }
                                PathLine { x: 16.5; y: 15.5 }
                                PathLine { x: 14.0; y: 18.5 }
                                PathLine { x: 8.0; y: 18.5 }
                                PathLine { x: 5.5; y: 15.5 }
                                PathLine { x: 5.5; y: 6.5 }
                                PathLine { x: 6.5; y: 3.5 }
                                PathLine { x: 11; y: 3.5 }
                            }
                            ShapePath {
                                fillColor: wedgeIconHost.iconColor
                                strokeColor: wedgeIconHost.iconColor
                                strokeWidth: 1.2
                                joinStyle: ShapePath.RoundJoin
                                startX: 11.4; startY: 4.0
                                PathLine { x: 15.8; y: 4.0 }
                                PathLine { x: 15.8; y: 10.2 }
                                PathLine { x: 11.4; y: 10.2 }
                                PathLine { x: 11.4; y: 4.0 }
                            }
                        }

                        // 4: Keyboard (OSK outline + key dots)
                        Shape {
                            visible: wedgeIconHost.index === 4
                            anchors.centerIn: parent
                            width: 22; height: 22
                            preferredRendererType: Shape.CurveRenderer
                            antialiasing: true
                            ShapePath {
                                fillColor: "transparent"
                                strokeColor: wedgeIconHost.iconColor
                                strokeWidth: 2.1
                                capStyle: ShapePath.RoundCap
                                joinStyle: ShapePath.RoundJoin
                                startX: 3.0; startY: 6.0
                                PathLine { x: 19.0; y: 6.0 }
                                PathLine { x: 19.0; y: 16.0 }
                                PathLine { x: 3.0; y: 16.0 }
                                PathLine { x: 3.0; y: 6.0 }
                            }
                            ShapePath {
                                fillColor: "transparent"
                                strokeColor: wedgeIconHost.iconColor
                                strokeWidth: 2.0
                                capStyle: ShapePath.RoundCap
                                startX: 6.5; startY: 9.5
                                PathLine { x: 7.2; y: 9.5 }
                                PathMove { x: 10.6; y: 9.5 }
                                PathLine { x: 11.4; y: 9.5 }
                                PathMove { x: 14.8; y: 9.5 }
                                PathLine { x: 15.5; y: 9.5 }
                                PathMove { x: 7.5; y: 13.0 }
                                PathLine { x: 14.5; y: 13.0 }
                            }
                        }

                        // 5: Toggle Pass-Through (stylus nib with slash/bypass arc)
                        Shape {
                            visible: wedgeIconHost.index === 5
                            anchors.centerIn: parent
                            width: 22; height: 22
                            preferredRendererType: Shape.CurveRenderer
                            antialiasing: true
                            ShapePath {
                                fillColor: "transparent"
                                strokeColor: wedgeIconHost.iconColor
                                strokeWidth: 2.1
                                capStyle: ShapePath.RoundCap
                                joinStyle: ShapePath.RoundJoin
                                startX: 5.0; startY: 17.0
                                PathLine { x: 6.2; y: 12.6 }
                                PathLine { x: 14.2; y: 4.6 }
                                PathLine { x: 17.4; y: 7.8 }
                                PathLine { x: 9.4; y: 15.8 }
                                PathLine { x: 5.0; y: 17.0 }
                            }
                            ShapePath {
                                fillColor: "transparent"
                                strokeColor: wedgeIconHost.isPassthroughActive ? "#FFFFFF" : wedgeIconHost.iconColor
                                strokeWidth: 1.9
                                capStyle: ShapePath.RoundCap
                                startX: 13.0; startY: 14.5
                                PathAngleArc { centerX: 15.5; centerY: 14.5; radiusX: 3.0; radiusY: 3.0; startAngle: -160; sweepAngle: 220 }
                            }
                        }
                    }
                }

                // Inner Center Glass Hub (shows hovered caption or quiet stylus glyph)
                Rectangle {
                    id: centerHub
                    anchors.centerIn: parent
                    width: menuRoot.hubDiameter
                    height: menuRoot.hubDiameter
                    radius: width / 2
                    color: Theme.bgPill
                    border.width: 1
                    border.color: Theme.borderHairline
                    antialiasing: true

                    Text {
                        visible: menuWin.hoveredWedge >= 0
                        anchors.centerIn: parent
                        width: parent.width - 10
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                        text: (menuWin.hoveredWedge >= 0 && menuWin.hoveredWedge < menuRoot.wedges.length)
                            ? menuRoot.wedges[menuWin.hoveredWedge].shortLabel
                            : ""
                        color: Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        textFormat: Text.PlainText
                    }

                    // Quiet central dot/stylus mark at rest
                    Shape {
                        visible: menuWin.hoveredWedge < 0
                        anchors.centerIn: parent
                        width: 18
                        height: 18
                        preferredRendererType: Shape.CurveRenderer
                        antialiasing: true

                        ShapePath {
                            fillColor: "transparent"
                            strokeColor: Theme.textMuted
                            strokeWidth: 2.0
                            capStyle: ShapePath.RoundCap
                            joinStyle: ShapePath.RoundJoin
                            startX: 4; startY: 14
                            PathLine { x: 5.5; y: 10 }
                            PathLine { x: 12.5; y: 3 }
                            PathLine { x: 15; y: 5.5 }
                            PathLine { x: 8; y: 12.5 }
                            PathLine { x: 4; y: 14 }
                        }
                    }
                }

                // Single pointer handler over the circular wheel
                MouseArea {
                    id: wheelMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: menuWin.hoveredWedge >= 0 ? Qt.PointingHandCursor : Qt.ArrowCursor

                    onPositionChanged: mouse => {
                        menuWin.hoveredWedge = menuWin.wedgeForPoint(mouse.x, mouse.y);
                    }
                    onExited: {
                        menuWin.hoveredWedge = -1;
                        menuWin.pressedWedge = -1;
                    }
                    onPressed: mouse => {
                        const idx = menuWin.wedgeForPoint(mouse.x, mouse.y);
                        if (idx >= 0) {
                            menuWin.pressedWedge = idx;
                        } else if (Math.hypot(mouse.x - width * 0.5, mouse.y - height * 0.5) <= menuRoot.innerRadius) {
                            TabletService.closeStylusMenu();
                        }
                    }
                    onReleased: mouse => {
                        const idx = menuWin.wedgeForPoint(mouse.x, mouse.y);
                        const wasPressed = menuWin.pressedWedge;
                        menuWin.pressedWedge = -1;
                        if (idx >= 0 && idx === wasPressed) {
                            menuWin.triggerWedge(idx);
                        }
                    }
                }
            }
        }
    }
}
