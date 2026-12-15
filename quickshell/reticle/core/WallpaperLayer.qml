import QtQuick
import Quickshell
import Quickshell.Wayland
import "."

Scope {
    id: wallpaperScope

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: bgWindow

            required property var modelData
            screen: modelData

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

            // Ping-pong crossfade state: 0 = layerA is currently visible, 1 = layerB is visible
            property int activeSlot: 0
            property string displayedPath: ""
            property string loadingPath: ""
            property int pendingSlot: -1

            function requestWallpaper(path) {
                const target = (typeof path === "string") ? path.trim() : "";

                if (target.length === 0) {
                    fadeAnim.stop();
                    loadingPath = "";
                    pendingSlot = -1;
                    displayedPath = "";
                    layerA.opacity = 0;
                    layerB.opacity = 0;
                    layerA.source = "";
                    layerB.source = "";
                    return;
                }

                if (target === displayedPath && !fadeAnim.running) {
                    return;
                }

                // If a crossfade is currently mid-flight, let it finish cleanly;
                // onFinished will immediately pick up ShellState.currentWallpaper.
                if (fadeAnim.running) {
                    return;
                }

                const nextSlot = (displayedPath.length === 0) ? activeSlot : (1 - activeSlot);
                const nextImg = (nextSlot === 0) ? layerA : layerB;
                const prevImg = (nextSlot === 0) ? layerB : layerA;
                const url = ShellState.toFileUrl(target);

                loadingPath = target;
                pendingSlot = nextSlot;

                // Keep the currently visible image pinned underneath while the new one decodes
                prevImg.z = 1;
                nextImg.z = 2;
                nextImg.opacity = 0;

                if (nextImg.source.toString() === url && nextImg.status === Image.Ready) {
                    beginCrossfade(nextSlot, target);
                } else {
                    nextImg.source = url;
                }
            }

            function beginCrossfade(slotIndex, loadedTarget) {
                const nextImg = (slotIndex === 0) ? layerA : layerB;
                fadeAnim.stop();
                fadeAnim.target = nextImg;
                fadeAnim.from = 0.0;
                fadeAnim.to = 1.0;
                fadeAnim.duration = (displayedPath.length === 0) ? Theme.scaledDuration(180) : Theme.scaledDuration(280);
                fadeAnim.start();
            }

            function handleSlotStatus(slotIndex, imgItem) {
                if (pendingSlot !== slotIndex) {
                    return;
                }
                if (imgItem.status === Image.Ready) {
                    beginCrossfade(slotIndex, loadingPath);
                } else if (imgItem.status === Image.Error) {
                    console.warn("[Reticle:Wallpaper] Failed to load wallpaper:", loadingPath);
                    pendingSlot = -1;
                    loadingPath = "";
                }
            }

            Component.onCompleted: {
                if (ShellState.currentWallpaper.length > 0) {
                    requestWallpaper(ShellState.currentWallpaper);
                }
            }

            Connections {
                target: ShellState
                function onCurrentWallpaperChanged() {
                    bgWindow.requestWallpaper(ShellState.currentWallpaper);
                }
            }

            NumberAnimation {
                id: fadeAnim
                property: "opacity"
                easing.type: Easing.OutCubic

                onFinished: {
                    if (bgWindow.pendingSlot === -1) {
                        return;
                    }
                    const prevSlot = 1 - bgWindow.pendingSlot;
                    const prevImg = (prevSlot === 0) ? layerA : layerB;
                    const currImg = (bgWindow.pendingSlot === 0) ? layerA : layerB;

                    bgWindow.activeSlot = bgWindow.pendingSlot;
                    bgWindow.displayedPath = bgWindow.loadingPath;
                    bgWindow.pendingSlot = -1;
                    bgWindow.loadingPath = "";

                    currImg.z = 1;
                    prevImg.z = 0;
                    prevImg.opacity = 0;
                    prevImg.source = "";

                    // If user scrolled to another wallpaper during the crossfade, catch up now
                    if (ShellState.currentWallpaper !== bgWindow.displayedPath) {
                        bgWindow.requestWallpaper(ShellState.currentWallpaper);
                    }
                }
            }

            // Pure black fallback backdrop when no wallpaper is set
            Rectangle {
                anchors.fill: parent
                color: "#000000"
                z: 0
            }

            Image {
                id: layerA
                anchors.fill: parent
                asynchronous: true
                cache: false
                smooth: true
                mipmap: true
                fillMode: Image.PreserveAspectCrop
                opacity: 0
                z: 1
                onStatusChanged: bgWindow.handleSlotStatus(0, layerA)
            }

            Image {
                id: layerB
                anchors.fill: parent
                asynchronous: true
                cache: false
                smooth: true
                mipmap: true
                fillMode: Image.PreserveAspectCrop
                opacity: 0
                z: 0
                onStatusChanged: bgWindow.handleSlotStatus(1, layerB)
            }
        }
    }
}
