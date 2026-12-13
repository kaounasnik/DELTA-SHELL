import QtQuick
import Quickshell
import Quickshell.Io
import "."
import "../services"

Scope {
    id: router

    IpcHandler {
        target: "delta"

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
    }
}
