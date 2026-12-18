import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"
import "../components"
import "../services"

Scope {
    id: interactiveWallpaperScope

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: bgWindow

            required property var modelData
            screen: modelData

            visible: WallpaperService.isTouchGrid
            color: ThemeEngineService.themeMode === "light" ? "#F3F2EE" : "#121212"
            exclusionMode: ExclusionMode.Ignore

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            WlrLayershell.layer: WlrLayer.Background
            WlrLayershell.namespace: "reticle-interactive-wallpaper"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            TouchGridWallpaper {
                anchors.fill: parent
                spacing: WallpaperService.touchGridSpacing
                dotSize: WallpaperService.touchGridDotSize
                radius: WallpaperService.touchGridRadius
                baseOpacity: WallpaperService.touchGridBaseOpacity
                ripplesEnabled: WallpaperService.touchGridRipplesEnabled
                hoverReactive: WallpaperService.touchGridHoverReactive
                reduceMotion: SettingsService.reduceMotion
                styleId: WallpaperService.touchGridStyleId
                darkMode: ThemeEngineService.themeMode !== "light"
                interactive: true
                activeWindow: bgWindow.visible && !ShellState.screenLocked && !ScreensaverService.overlayActive
            }
        }
    }
}
