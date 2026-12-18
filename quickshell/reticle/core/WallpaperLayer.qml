import QtQuick
import Quickshell
import Quickshell.Wayland
import "."
import "../services"

Scope {
    id: wallpaperScope

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: bgWindow

            required property var modelData
            screen: modelData

            // Strict single layer ownership: stay completely inactive whenever swww/awww
            // or the interactive TouchGrid live wallpaper owns the desktop.
            // Only activate as a static #000000 fallback when swww/awww is unavailable.
            visible: !WallpaperService.swwwActive && !WallpaperService.isTouchGrid
            color: "#000000"
            exclusionMode: ExclusionMode.Ignore

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            WlrLayershell.layer: WlrLayer.Background
            WlrLayershell.namespace: "reticle-wallpaper"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            // Pure #000000 OLED canvas base
            Rectangle {
                anchors.fill: parent
                color: "#000000"
                z: 0
            }

            // Instant (0ms) static image fallback — NEVER decodes AnimatedImage or raw GIFs in QML.
            // For GIF wallpapers in fallback mode, WallpaperService supplies an extracted frame [0] PNG.
            Image {
                id: fallbackImage
                anchors.fill: parent
                z: 1
                visible: bgWindow.visible && source.toString().length > 0
                source: bgWindow.visible ? WallpaperService.fallbackImageUrl : ""
                asynchronous: true
                cache: false
                smooth: true
                mipmap: true
                fillMode: Image.PreserveAspectCrop

                onStatusChanged: {
                    if (status === Image.Error && source.toString().length > 0) {
                        console.warn("[Reticle:WallpaperLayer] Failed to load fallback wallpaper:", source);
                    }
                }
            }
        }
    }
}
