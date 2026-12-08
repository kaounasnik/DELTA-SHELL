//@ pragma StateDir $BASE/delta

import QtQuick
import Quickshell
import "./core"

ShellRoot {
    id: root

    // Eagerly instantiated primary PanelWindow ensures at least one non-lazy
    // window exists at boot, avoiding the Quickshell LazyLoader bootstrap deadlock.
    IslandHost {
        id: islandHost
    }

    DetachedHost {
        id: detachedHost
    }

    IpcRouter {
        id: ipcRouter
    }
}
