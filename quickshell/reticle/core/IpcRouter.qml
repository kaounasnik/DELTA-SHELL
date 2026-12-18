import QtQuick
import Quickshell
import Quickshell.Io
import "."
import "../services"

Scope {
    id: router

    IpcHandler {
        target: "reticle"

        function toggleControlCenter(): bool {
            return ShellState.toggleControlCenter();
        }

        function toggleLauncher(): bool {
            return ShellState.toggleLauncher();
        }

        function openHotSettings(): bool {
            return ShellState.openHotSettings();
        }

        function toggleWallpaperCarousel(): bool {
            return ShellState.toggleWallpaperCarousel();
        }

        function togglePowerOverlay(): bool {
            return ShellState.togglePowerOverlay();
        }

        function toggleBrightnessOverlay(): bool {
            return ShellState.toggleBrightnessOverlay();
        }

        function hotBrightness(): bool {
            PowerService.refreshBrightness();
            return ShellState.triggerHotIsland("brightness", 2200);
        }

        function lock(): bool {
            SystemService.lock(false);
            return ShellState.screenLocked;
        }

        function testPolkitPreview(): bool {
            return PolkitService.togglePreview();
        }

        function cancelPolkit(): void {
            PolkitService.cancel();
        }

        function activate(id: string): bool {
            return ShellState.activateIsland(id);
        }

        function close(id: string): void {
            ShellState.closeIsland(id);
        }

        function detach(id: string, mode: string): bool {
            return ShellState.detachIsland(id, mode);
        }

        function redock(id: string): bool {
            return ShellState.redockIsland(id);
        }

        function reorder(id: string, targetIndex: int): bool {
            return ShellState.reorderIsland(id, targetIndex);
        }

        function toggleCaffeine(): bool {
            return IdleInhibitorService.toggle();
        }

        function toggleAutoHideBar(): bool {
            return ShellState.toggleAutoHideBar();
        }

        function toggleSettings(): bool {
            return SettingsService.toggleSettings();
        }

        function openSettings(categoryId: string): bool {
            return SettingsService.openSettings(categoryId);
        }

        function toggleCenter(): bool {
            return CenterService.toggleCenter();
        }

        function openCenter(tab: string): bool {
            return CenterService.openCenter(tab);
        }
    }

    // Dedicated IPC target for Reticle Settings desktop launcher & CLI control
    IpcHandler {
        target: "settings"

        function open(): bool {
            return SettingsService.openSettings("");
        }

        function close(): void {
            SettingsService.closeSettings();
        }

        function toggle(): bool {
            return SettingsService.toggleSettings();
        }

        function openCategory(cat: string): bool {
            const norm = String(cat || "").trim().toLowerCase();
            return SettingsService.openSettings(norm === "display" ? "appearance" : cat);
        }

        function applyScale(scale: real): void {
            SettingsService.applyUiScale(scale, true);
        }

        function confirmScale(): void {
            SettingsService.confirmPendingUiScale();
        }

        function revertScale(): void {
            SettingsService.revertPendingUiScale(SettingsService.windowOpen);
        }

        function scaleStatus(): string {
            return JSON.stringify({
                activeUiScale: SettingsService.activeUiScale,
                uiScale: SettingsService.uiScale,
                lastConfirmedScale: SettingsService.lastConfirmedScale,
                pendingScale: SettingsService.pendingScale,
                scaleConfirmPending: SettingsService.scaleConfirmPending,
                scaleConfirmSecondsLeft: SettingsService.scaleConfirmSecondsLeft,
                monitorScale: SettingsService.monitorScale,
                monitorName: SettingsService.monitorName
            });
        }
    }

    // Dedicated IPC target for Reticle Shell Center desktop launcher, startup hook & CLI control
    IpcHandler {
        target: "center"

        function open(): bool {
            return CenterService.openCenter("");
        }

        function close(): void {
            CenterService.closeCenter();
        }

        function toggle(): bool {
            return CenterService.toggleCenter();
        }

        function openTab(tab: string): bool {
            return CenterService.openCenter(tab);
        }
    }

    // Phase 7: Dedicated IPC targets for Wallpaper Engine & Dynamic Theme Engine
    IpcHandler {
        target: "wallpaper"

        function set(path: string): bool {
            return WallpaperService.setWallpaper(path, true);
        }

        function setPath(path: string): bool {
            return WallpaperService.setWallpaper(path, true);
        }

        function setByIndex(idx: int): bool {
            return WallpaperService.setWallpaperByIndex(idx);
        }

        function setFirstGif(): bool {
            return WallpaperService.setFirstGifWallpaper();
        }

        function next(): bool {
            return WallpaperService.nextWallpaper();
        }

        function openCarousel(): bool {
            return ShellState.openWallpaperCarousel();
        }

        function closeCarousel(): void {
            ShellState.closeWallpaperCarousel();
        }

        function list(): string {
            const src = Array.isArray(WallpaperService.wallpapers) ? WallpaperService.wallpapers : [];
            const out = [];
            for (let i = 0; i < src.length; ++i) {
                out.push({
                    index: i,
                    path: src[i].path,
                    name: src[i].name,
                    isGif: !!src[i].isGif,
                    isStock: !!src[i].isStock
                });
            }
            return JSON.stringify(out);
        }

        function refresh(): void {
            WallpaperService.refresh();
        }

        function status(): string {
            return JSON.stringify({
                wallpaperPath: WallpaperService.wallpaperPath,
                isGif: WallpaperService.isGif,
                transition: WallpaperService.transition,
                backend: WallpaperService.backend,
                daemonAvailable: WallpaperService.daemonAvailable,
                daemonActive: WallpaperService.daemonActive,
                daemonHandlingDesktop: WallpaperService.daemonHandlingDesktop,
                swwwActive: WallpaperService.swwwActive,
                count: Array.isArray(WallpaperService.wallpapers) ? WallpaperService.wallpapers.length : 0,
                stockDir: WallpaperService.stockDir,
                userDir: WallpaperService.userDir
            });
        }
    }

    IpcHandler {
        target: "theme"

        function setDynamic(enabled: bool): bool {
            return ThemeEngineService.setDynamicThemeEnabled(enabled);
        }

        function setMode(mode: string): string {
            return ThemeEngineService.setThemeMode(mode);
        }

        function setAccent(hexColor: string): bool {
            return ThemeEngineService.setManualAccent(hexColor);
        }

        function reapply(): void {
            ThemeEngineService.reapply();
        }

        function status(): string {
            return JSON.stringify({
                dynamicThemeEnabled: ThemeEngineService.dynamicThemeEnabled,
                themeMode: ThemeEngineService.themeMode,
                manualAccent: ThemeEngineService.manualAccent,
                paletteSource: ThemeEngineService.paletteSource,
                extracting: ThemeEngineService.extracting,
                systemAccent: String(Theme.systemAccent),
                dynamicBorderActive: String(Theme.dynamicBorderActive),
                dynamicSurfaceTint: String(Theme.dynamicSurfaceTint)
            });
        }
    }

    IpcHandler {
        target: "screensaver"

        function start(): bool {
            return ScreensaverService.startScreensaver();
        }

        function stop(): void {
            ScreensaverService.stopScreensaver();
        }

        function preview(): bool {
            return ScreensaverService.previewScreensaver();
        }

        function toggle(): bool {
            return ScreensaverService.toggleScreensaver();
        }

        function select(id: string): bool {
            return ScreensaverService.selectScreensaver(id);
        }

        function refresh(): void {
            ScreensaverService.scanScreensavers();
        }

        function importFile(path: string): bool {
            return ScreensaverService.importScreensaver(path);
        }

        function createTemplate(): bool {
            return ScreensaverService.createTemplateQml();
        }

        function status(): string {
            return JSON.stringify({
                overlayActive: ScreensaverService.overlayActive,
                previewMode: ScreensaverService.previewMode,
                lockScreensaverMode: ShellState.lockScreensaverMode,
                selectedId: ScreensaverService.selectedId,
                selected: ScreensaverService.selectedScreensaver,
                count: Array.isArray(ScreensaverService.screensavers) ? ScreensaverService.screensavers.length : 0,
                screensavers: ScreensaverService.screensavers,
                builtinDir: ScreensaverService.builtinDir,
                userDir: ScreensaverService.userDir,
                errorMessage: ScreensaverService.errorMessage
            });
        }
    }

    // Phase 8: Caelestia-style Clipboard Manager IPC target
    IpcHandler {
        target: "clipboard"

        function open(): bool {
            return ClipboardService.open();
        }

        function close(): void {
            ClipboardService.close();
        }

        function toggle(): bool {
            return ClipboardService.toggle();
        }
    }

    // Phase 8: Caelestia-style Screenshot Utility IPC target
    IpcHandler {
        target: "screenshot"

        function open(): bool {
            return ScreenshotService.openHud();
        }

        function close(): void {
            ScreenshotService.closeHud();
        }

        function region(): bool {
            return ScreenshotService.captureRegion();
        }

        function window(): bool {
            return ScreenshotService.captureWindow(false);
        }

        function activeWindow(): bool {
            return ScreenshotService.captureWindow(true);
        }

        function full(): bool {
            return ScreenshotService.captureFull(false);
        }
    }

    // Dedicated IPC target for direct island pinning, stage control & floating window choreography
    IpcHandler {
        target: "island"

        function unpinAll(): void {
            ShellState.unpinAllIslands();
        }

        function pin(id: string): bool {
            return ShellState.activateIsland(id);
        }

        function unpin(id: string): bool {
            return ShellState.closeIsland(id);
        }

        function extend(id: string): bool {
            ShellState.setStagedExtended(id);
            return ShellState.stagedExtendedId === id;
        }

        function expand(id: string): bool {
            return ShellState.expandIsland(id);
        }

        function collapse(id: string): void {
            if (!id || id.length === 0
                || ShellState.expandedId === id
                || ShellState.stagedExtendedId === id
                || ShellState.hoveredId === id) {
                ShellState.collapseAll();
            }
        }

        function setFloating(id: string, floating: bool): bool {
            if (floating) {
                return ShellState.detachIsland(id, "expanded");
            }
            if (ShellState.isDetached(id)) {
                return ShellState.redockIsland(id);
            }
            return true;
        }

        function floatAllPinned(): int {
            return ShellState.floatAllPinnedIslands();
        }

        function closeAllFloating(): int {
            return ShellState.closeAllFloatingIslands();
        }

        function status(): string {
            return JSON.stringify({
                dockedIds: ShellState.dockedIds,
                detachedIds: ShellState.detachedIds,
                expandedId: ShellState.expandedId,
                stagedExtendedId: ShellState.stagedExtendedId
            });
        }
    }

    // Phase 8 Batch 2: Ergonomic top-level IPC targets for managed Hyprland keybinds
    IpcHandler {
        target: "controlcenter"

        function toggle(): bool {
            return ShellState.toggleControlCenter();
        }

        function open(): bool {
            if (ShellState.screenLocked) return false;
            if (!ShellState.controlCenterOpen) {
                return ShellState.toggleControlCenter();
            }
            return true;
        }

        function close(): void {
            if (ShellState.controlCenterOpen) {
                ShellState.controlCenterOpen = false;
            }
        }

        function setTab(name: string): bool {
            return ShellState.setControlCenterTab(name);
        }
    }

    IpcHandler {
        target: "launcher"

        function toggle(): bool {
            return ShellState.toggleLauncher();
        }

        function open(): bool {
            return ShellState.openLauncher("");
        }

        function close(): void {
            ShellState.closeLauncher();
        }

        function setQuery(text: string): bool {
            return ShellState.openLauncher(text);
        }
    }

    IpcHandler {
        target: "power"

        function toggle(): bool {
            return ShellState.togglePowerOverlay();
        }

        function open(): bool {
            return ShellState.openPowerOverlay();
        }

        function close(): void {
            ShellState.closePowerOverlay();
        }
    }

    IpcHandler {
        target: "lock"

        function lock(): bool {
            SystemService.lock(false);
            return ShellState.screenLocked;
        }

        function lockSilent(): bool {
            return SystemService.lockSilent();
        }

        function status(): string {
            return JSON.stringify({
                locked: ShellState.screenLocked,
                screensaverMode: ShellState.lockScreensaverMode
            });
        }
    }

    IpcHandler {
        target: "colorpicker"

        function pick(): bool {
            return ShellState.launchColorPicker();
        }
    }

    IpcHandler {
        target: "emoji"

        function open(): bool {
            return EmojiService.open();
        }

        function close(): void {
            EmojiService.close();
        }

        function toggle(): bool {
            return EmojiService.toggle();
        }
    }

    // Phase 10 Batch 1: On-Screen Keyboard & 2-in-1 Tablet Mode IPC targets
    IpcHandler {
        target: "osk"

        function show(): bool {
            return TabletService.showOsk();
        }

        function open(): bool {
            return TabletService.showOsk();
        }

        function showAuto(): bool {
            return TabletService.showOskAuto();
        }

        function hide(): void {
            TabletService.hideOsk(false);
        }

        function toggle(): bool {
            return TabletService.toggleOsk();
        }

        function status(): string {
            return JSON.stringify({
                visible: TabletService.oskVisible,
                layout: TabletService.oskLayout,
                autoOskEnabled: SettingsService.autoOskEnabled,
                focusBackend: TabletService.oskFocusBackend,
                uinputWritable: TabletService.uinputWritable,
                wvkbdBin: TabletService.wvkbdBin
            });
        }
    }

    IpcHandler {
        target: "tablet"

        function toggle(): bool {
            return TabletService.toggleTabletMode();
        }

        function setMode(active: bool): bool {
            return TabletService.setTabletModeManual(active);
        }

        function toggleRotationLock(): bool {
            return TabletService.toggleRotationLock();
        }

        function rotate(transform: int): bool {
            return TabletService.rotateTo(transform);
        }

        function status(): string {
            return JSON.stringify({
                tabletMode: TabletService.tabletMode,
                hardwareTabletMode: TabletService.hardwareTabletMode,
                tabletModeManual: TabletService.tabletModeManual,
                rotationLocked: TabletService.rotationLocked,
                autoRotatePolicy: TabletService.autoRotatePolicy,
                autoRotateActive: TabletService.autoRotateActive,
                orientation: TabletService.orientation,
                transform: TabletService.transform,
                homePillMode: TabletService.homePillMode,
                homePillVisible: TabletService.homePillVisible,
                hasAccelerometer: TabletService.hasAccelerometer,
                evdevAvailable: TabletService.evdevAvailable,
                panelName: TabletService.panelName
            });
        }
    }

    // Phase 10 Batch 2: Floating Stylus Radial Menu, Stylus & Touch Gesture IPC targets
    IpcHandler {
        target: "stylusmenu"

        function toggleAt(x: real, y: real): bool {
            return TabletService.toggleStylusMenuAt(x, y);
        }

        function toggle(): bool {
            return TabletService.toggleStylusMenu();
        }

        function open(): bool {
            return TabletService.openStylusMenu();
        }

        function close(): void {
            TabletService.closeStylusMenu();
        }
    }

    IpcHandler {
        target: "stylus"

        function status(): string {
            return JSON.stringify({
                deviceName: TabletService.stylusDeviceName,
                menuOpen: TabletService.stylusMenuOpen,
                passthroughOverride: TabletService.stylusPassthroughOverride,
                diagnosticActive: TabletService.stylusDiagnosticActive,
                hardwareProfile: SettingsService.stylusHardwareProfile,
                hasTailEraser: SettingsService.stylusHasTailEraser,
                lowerKeyCode: SettingsService.stylusLowerKeyCode,
                upperKeyCode: SettingsService.stylusUpperKeyCode,
                penIslandAutoShow: SettingsService.penIslandAutoShow,
                inProximity: TabletService.stylusInProximity,
                batteryAvailable: TabletService.stylusBatteryAvailable,
                batteryPct: TabletService.stylusBatteryPct,
                batteryStage: TabletService.stylusBatteryStage,
                batteryCharging: TabletService.stylusBatteryCharging,
                lowerShort: SettingsService.stylusLowerShort,
                lowerLong: SettingsService.stylusLowerLong,
                upperShort: SettingsService.stylusUpperShort,
                upperLong: SettingsService.stylusUpperLong,
                leftHanded: SettingsService.stylusLeftHanded,
                disableTouchNearPen: SettingsService.stylusDisableTouchNearPen,
                mapToInternal: SettingsService.stylusMapToInternal,
                passthroughApps: SettingsService.stylusPassthroughApps,
                uinputWritable: TabletService.uinputWritable
            });
        }

        function togglePassthrough(): bool {
            return TabletService.toggleStylusPassthrough();
        }

        function setDiagnostic(active: bool): bool {
            return TabletService.setStylusDiagnostic(active);
        }

        function reloadConfig(): bool {
            return TabletService.reloadStylusDaemon();
        }
    }

    IpcHandler {
        target: "touch"

        function status(): string {
            return JSON.stringify({
                enabled: SettingsService.touchGesturesEnabled,
                sensitivity: SettingsService.touchGestureSensitivity,
                topRightAction: SettingsService.touchTopRightAction,
                topLeftAction: SettingsService.touchTopLeftAction,
                topCenterAction: SettingsService.touchTopCenterAction,
                bottomAction: SettingsService.touchBottomAction,
                sideEdgeAction: SettingsService.touchSideEdgeAction,
                threeFingerSwipe: SettingsService.touchThreeFingerSwipe,
                threeFingerVertical: SettingsService.touchThreeFingerVertical,
                threeFingerHoldDrag: SettingsService.touchThreeFingerHoldDrag,
                fourFingerSwipe: SettingsService.touchFourFingerSwipe,
                fourFingerUp: SettingsService.touchFourFingerUp,
                fourFingerDown: SettingsService.touchFourFingerDown,
                twoFingerPinch: SettingsService.touchTwoFingerPinch,
                gestureActive: TabletService.gestureActive,
                orientation: TabletService.orientation,
                transform: TabletService.transform
            });
        }

        function reloadConfig(): bool {
            return TabletService.reloadTouchDaemon();
        }
    }
}
