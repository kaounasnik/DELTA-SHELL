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
            SystemService.lock();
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
            return SettingsService.openSettings(cat);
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
}
