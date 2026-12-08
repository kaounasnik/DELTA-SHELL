//@ pragma StateDir $BASE/delta

import QtQuick
import Quickshell
import "./core"
import "./services"
import "./controlcenter"
import "./launcher"

ShellRoot {
    id: root

    // Eagerly instantiate PolkitService at boot so PolkitAgent claims the D-Bus slot immediately
    readonly property bool _polkitReady: PolkitService.isRegistered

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

    DetachedHost {
        id: detachedHost
    }

    IpcRouter {
        id: ipcRouter
    }
}
