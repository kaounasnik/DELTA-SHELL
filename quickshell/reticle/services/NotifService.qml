pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Notifications
import "../core"

Singleton {
    id: notifService

    readonly property int maxStored: 50
    readonly property bool serverReady: true

    // Stored notifications (newest first, capped at 50)
    property var notifications: []
    readonly property int unreadCount: notifications.length

    readonly property bool hasCritical: {
        for (let i = 0; i < notifications.length; ++i) {
            const n = notifications[i];
            if (n && n.urgency === NotificationUrgency.Critical) {
                return true;
            }
        }
        return false;
    }

    // Persisted via ShellState (~/.local/state/reticle/state.json)
    readonly property bool dndEnabled: ShellState.dndEnabled

    // Active live toast state (visibility & auto-hide unified via ShellState.hotIslandId)
    property var activeToast: null
    readonly property bool toastVisible: ShellState.hotIslandId === "notifications" && activeToast !== null

    function setDnd(enabled) {
        ShellState.setDndEnabled(enabled);
        if (enabled && activeToast && activeToast.urgency !== NotificationUrgency.Critical) {
            dismissToast();
        }
    }

    function toggleDnd() {
        setDnd(!dndEnabled);
        return dndEnabled;
    }

    function removeFromList(notif) {
        if (!notif) {
            return;
        }
        const next = [];
        let removed = false;
        for (let i = 0; i < notifications.length; ++i) {
            const item = notifications[i];
            if (item === notif || (item && notif.id !== undefined && item.id === notif.id)) {
                removed = true;
            } else if (item) {
                next.push(item);
            }
        }
        if (removed) {
            notifications = next;
        }
        if (activeToast === notif || (activeToast && notif.id !== undefined && activeToast.id === notif.id)) {
            activeToast = null;
            if (ShellState.hotIslandId === "notifications") {
                ShellState.clearHotIsland();
            }
        }
    }

    function handleIncoming(notif) {
        if (!notif) {
            return;
        }

        // Keep notification alive until explicitly dismissed
        notif.tracked = true;

        // Clean up automatically if the sending app closes/replaces the notification
        notif.closed.connect(function() {
            notifService.removeFromList(notif);
        });

        const next = [notif];
        for (let i = 0; i < notifications.length; ++i) {
            const existing = notifications[i];
            if (!existing || existing === notif) {
                continue;
            }
            if (notif.id !== undefined && existing.id === notif.id) {
                continue;
            }
            next.push(existing);
        }

        // Enforce 50-item cap, cleanly dismissing overflowed oldest notifications
        while (next.length > maxStored) {
            const dropped = next.pop();
            if (dropped) {
                try {
                    dropped.dismiss();
                } catch (e) {}
            }
        }

        notifications = next;

        // Trigger 4s Hot Notification Toast unless DND is active (Critical always breaks through DND)
        const isCritical = notif.urgency === NotificationUrgency.Critical;
        if (!dndEnabled || isCritical) {
            activeToast = notif;
            ShellState.triggerHotIsland("notifications", 4000);
        }
    }

    function dismissNotification(notif) {
        if (!notif) {
            return;
        }
        removeFromList(notif);
        try {
            notif.dismiss();
        } catch (e) {}
    }

    function clearAll() {
        activeToast = null;
        if (ShellState.hotIslandId === "notifications") {
            ShellState.clearHotIsland();
        }

        const copy = notifications.slice();
        notifications = [];
        for (let i = 0; i < copy.length; ++i) {
            if (copy[i]) {
                try {
                    copy[i].dismiss();
                } catch (e) {}
            }
        }
    }

    function dismissToast() {
        activeToast = null;
        if (ShellState.hotIslandId === "notifications") {
            ShellState.clearHotIsland();
        }
    }

    function invokeAction(action) {
        if (!action) {
            return;
        }
        try {
            action.invoke();
        } catch (e) {
            console.warn("[Reticle:Notif] Failed to invoke notification action:", e);
        }
    }

    NotificationServer {
        id: notifServer
        keepOnReload: true
        actionsSupported: true
        bodySupported: true
        bodyMarkupSupported: false
        imageSupported: true

        onNotification: notif => notifService.handleIncoming(notif)
    }
}
