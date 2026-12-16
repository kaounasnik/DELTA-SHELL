//@ pragma StateDir $BASE/reticle

import QtQuick
import Quickshell
import "./core"
import "./services"
import "./controlcenter"
import "./launcher"
import "./settings"
import "./center"
import "./overlays"

ShellRoot {
    id: root

    // Eagerly instantiate D-Bus / event-driven core services at boot
    readonly property bool _polkitReady: PolkitService.isRegistered
    readonly property bool _networkReady: NetworkService.hasWiredDevice || NetworkService.hasWifiDevice
    readonly property bool _notifReady: NotifService.serverReady
    readonly property bool _audioReady: AudioService.hasOutput || AudioService.hasInput
    readonly property bool _powerReady: PowerService.hasBattery || PowerService.hasKeyboardBacklight
    readonly property bool _airplaneReady: AirplaneService.enabled || !AirplaneService.enabled
    readonly property bool _autoRotateReady: AutoRotateService.available || AutoRotateService.enabled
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
    readonly property bool _emojiReady: EmojiService.catalog.length > 0

    // Native multi-monitor background wallpaper renderer (WlrLayer.Background)
    WallpaperLayer {
        id: wallpaperLayer
    }

    // Eagerly instantiated primary PanelWindow avoids the LazyLoader bootstrap deadlock
    IslandHost {
        id: islandHost
    }

    // Flush Android-style Control Center shade (stays visible: false when closed)
    ControlCenter {
        id: controlCenter
    }

    // Native Super + Space Pill Launcher + '>' Hot Settings (stays visible: false when closed)
    LauncherPill {
        id: launcherPill
    }

    // Standalone Caelestia-style Wallpaper Carousel (stays visible: false when closed)
    WallpaperCarousel {
        id: wallpaperCarousel
    }

    // Native Polkit Authentication Privacy Overlay (stays visible: false when inactive)
    PolkitOverlay {
        id: polkitOverlay
    }

    // Action-triggered Session Power Overlay (stays visible: false when inactive)
    PowerOverlay {
        id: powerOverlay
    }

    // Action-triggered Brightness & Keyboard Backlight Overlay (stays visible: false when inactive)
    BrightnessOverlay {
        id: brightnessOverlay
    }

    // Native Apple-style Wayland Session Lock Screen (WlSessionLock + local PamContext)
    LockScreen {
        id: lockScreen
    }

    DetachedHost {
        id: detachedHost
    }

    // Phase 5: Translucent macOS Sequoia-style Reticle Settings App (visible: false when closed)
    ReticleSettingsWindow {
        id: reticleSettingsWindow
    }

    // Phase 6: Translucent obsidian Reticle Shell Center welcome & command hub (visible: false when closed)
    ReticleCenterWindow {
        id: reticleCenterWindow
    }

    // Phase 8: Caelestia-style Clipboard Manager & Screenshot Utility overlays (visible: false when closed)
    ClipboardOverlay {
        id: clipboardOverlay
    }

    ScreenshotOverlay {
        id: screenshotOverlay
    }

    EmojiOverlay {
        id: emojiOverlay
    }

    // Phase 9: Full-screen Screensaver Overlay with configurable pre-lock grace period (visible: false when idle)
    ScreensaverOverlay {
        id: screensaverOverlay
    }

    IpcRouter {
        id: ipcRouter
    }
}
