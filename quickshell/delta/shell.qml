//@ pragma StateDir $BASE/delta

import QtQuick
import Quickshell
import "./core"
import "./services"
import "./controlcenter"
import "./launcher"

ShellRoot {
    id: root

    // Eagerly instantiate D-Bus / event-driven core services at boot
    readonly property bool _polkitReady: PolkitService.isRegistered
    readonly property bool _networkReady: NetworkService.hasWiredDevice || NetworkService.hasWifiDevice
    readonly property bool _notifReady: NotifService.serverReady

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

    DetachedHost {
        id: detachedHost
    }

    IpcRouter {
        id: ipcRouter
    }
}
