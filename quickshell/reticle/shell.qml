//@ pragma StateDir $BASE/reticle

import QtQuick
import Quickshell
import "./core"
import "./services"
import "./controlcenter"
import "./launcher"
import "./overlays"

ShellRoot {
    id: root

    // Reusable async window loader: 0ms at startup, keeps alive briefly on close so exit animation finishes,
    // then unloads completely for 0 scene-graph overhead while closed.
    component LazyWindowLoader: Scope {
        id: winLoader
        property bool wantActive: false
        property int unloadDelayMs: 280
        property url source: ""
        property bool _keepAlive: false

        onWantActiveChanged: {
            if (wantActive) {
                unloadTimer.stop();
                _keepAlive = true;
            } else if (_keepAlive) {
                unloadTimer.restart();
            }
        }

        Timer {
            id: unloadTimer
            interval: winLoader.unloadDelayMs
            repeat: false
            onTriggered: {
                if (!winLoader.wantActive) {
                    winLoader._keepAlive = false;
                }
            }
        }

        LazyLoader {
            id: innerLoader
            activeAsync: winLoader.wantActive || winLoader._keepAlive
            source: winLoader.source
        }
    }

    // Eagerly instantiate D-Bus / event-driven core services at boot
    readonly property bool _polkitReady: PolkitService.isRegistered
    readonly property bool _networkReady: NetworkService.hasWiredDevice || NetworkService.hasWifiDevice
    readonly property bool _notifReady: NotifService.serverReady
    readonly property bool _audioReady: AudioService.hasOutput || AudioService.hasInput
    readonly property bool _powerReady: PowerService.hasBattery || PowerService.hasKeyboardBacklight
    readonly property bool _airplaneReady: AirplaneService.enabled || !AirplaneService.enabled
    readonly property bool _autoRotateReady: AutoRotateService.available || AutoRotateService.enabled
    readonly property bool _tabletReady: TabletService.tabletMode || !TabletService.tabletMode
    readonly property bool _bluetoothReady: BluetoothService.hasAdapter || BluetoothService.enabled
    readonly property int _productivityReady: ProductivityService.dataRevision
    readonly property bool _downloadsReady: DownloadService.hasActiveDownloads || !DownloadService.hasActiveDownloads
    readonly property bool _waterReady: WaterService.hydrated || !WaterService.hydrated
    readonly property bool _pomodoroReady: PomodoroService.hydrated || !PomodoroService.hydrated
    readonly property bool _captureToolsReady: CaptureToolsService.busy || !CaptureToolsService.busy
    readonly property bool _idleInhibitorReady: IdleInhibitorService.active || !IdleInhibitorService.active
    readonly property bool _settingsReady: SettingsService.windowOpen || !SettingsService.windowOpen
    readonly property bool _homeProfilesReady: HomeProfilesService.hydrated || !HomeProfilesService.hydrated
    readonly property bool _centerReady: CenterService.windowOpen || !CenterService.windowOpen
    readonly property bool _wallpaperReady: WallpaperService.hydrated || !WallpaperService.hydrated
    readonly property bool _themeEngineReady: ThemeEngineService.hydrated || !ThemeEngineService.hydrated
    readonly property bool _screensaverReady: ScreensaverService.hydrated || !ScreensaverService.hydrated
    readonly property bool _clipboardReady: ClipboardService.hydrated || !ClipboardService.hydrated
    readonly property bool _screenshotReady: ScreenshotService.busy || !ScreenshotService.busy

    // Native multi-monitor background wallpaper renderer (WlrLayer.Background)
    WallpaperLayer {
        id: wallpaperLayer
    }

    // Interactive QML live wallpaper surface (0 RAM / 0 CPU when standard image/GIF wallpaper is active)
    LazyLoader {
        id: interactiveWallpaperLoader
        activeAsync: WallpaperService.wallpaperMode === "touchgrid"
        source: Qt.resolvedUrl("./overlays/InteractiveWallpaperLayer.qml")
    }

    // Eagerly instantiated primary PanelWindow avoids the LazyLoader bootstrap deadlock
    IslandHost {
        id: islandHost
    }

    // Flush Android-style Control Center shade (eager so Super never stalls; stays visible: false when closed)
    ControlCenter {
        id: controlCenter
    }

    // Native Super + Space Pill Launcher + '>' Hot Settings (lightweight shell, HotSettingsMode is lazy)
    LauncherPill {
        id: launcherPill
    }

    // Native Polkit Authentication Privacy Overlay (stays visible: false when inactive)
    PolkitOverlay {
        id: polkitOverlay
    }

    // Action-triggered Brightness & Keyboard Backlight Overlay (stays visible: false when inactive)
    BrightnessOverlay {
        id: brightnessOverlay
    }

    // Native Apple-style Wayland Session Lock Screen (WlSessionLock + local PamContext)
    LockScreen {
        id: lockScreen
    }

    // Phase 10 Batch 1: Bottom-center Tablet Home Indicator Pill & Built-In Touch OSK (never behind LazyLoader)
    HomeIndicatorPill {
        id: homeIndicatorPill
    }

    TouchKeyboardOverlay {
        id: touchKeyboardOverlay
    }

    StylusMenuOverlay {
        id: stylusMenuOverlay
    }

    DetachedHost {
        id: detachedHost
    }

    // Lazily loaded heavy / infrequently opened windows (0ms at startup, 0 scene-graph overhead while closed)
    LazyWindowLoader {
        id: wallpaperCarouselLoader
        wantActive: ShellState.wallpaperCarouselOpen
        source: Qt.resolvedUrl("./launcher/WallpaperCarousel.qml")
    }

    LazyWindowLoader {
        id: powerOverlayLoader
        wantActive: ShellState.powerOverlayOpen
        source: Qt.resolvedUrl("./core/PowerOverlay.qml")
    }

    LazyWindowLoader {
        id: reticleSettingsLoader
        wantActive: SettingsService.windowOpen
        unloadDelayMs: 120
        source: Qt.resolvedUrl("./settings/ReticleSettingsWindow.qml")
    }

    LazyWindowLoader {
        id: reticleCenterLoader
        wantActive: CenterService.windowOpen
        unloadDelayMs: 120
        source: Qt.resolvedUrl("./center/ReticleCenterWindow.qml")
    }

    LazyWindowLoader {
        id: clipboardOverlayLoader
        wantActive: ShellState.clipboardOverlayOpen
        source: Qt.resolvedUrl("./overlays/ClipboardOverlay.qml")
    }

    LazyWindowLoader {
        id: screenshotOverlayLoader
        wantActive: ShellState.screenshotHudOpen || ScreenshotService.previewOpen || ScreenshotService.countdownActive
        source: Qt.resolvedUrl("./overlays/ScreenshotOverlay.qml")
    }

    LazyWindowLoader {
        id: emojiOverlayLoader
        wantActive: ShellState.emojiOverlayOpen
        source: Qt.resolvedUrl("./overlays/EmojiOverlay.qml")
    }

    LazyWindowLoader {
        id: screensaverOverlayLoader
        wantActive: ScreensaverService.overlayActive && !ShellState.screenLocked
        unloadDelayMs: 120
        source: Qt.resolvedUrl("./overlays/ScreensaverOverlay.qml")
    }

    IpcRouter {
        id: ipcRouter
    }
}
