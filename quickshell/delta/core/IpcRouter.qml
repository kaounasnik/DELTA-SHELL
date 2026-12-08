import QtQuick
import Quickshell
import Quickshell.Io
import "."

Scope {
    id: router

    IpcHandler {
        target: "delta"

        function toggleControlCenter(): bool {
            return ShellState.toggleControlCenter();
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
    }
}
