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

    // Persisted via ShellState (~/.local/state/delta/state.json)
    readonly property bool dndEnabled: ShellState.dndEnabled

    // Active live toast state
    property var activeToast: null
    property bool toastVisible: false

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
            toastTimer.stop();
            toastVisible = false;
            activeToast = null;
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

        // Show 4s live toast unless DND is active (Critical always breaks through DND)
        const isCritical = notif.urgency === NotificationUrgency.Critical;
        if (!dndEnabled || isCritical) {
            activeToast = notif;
            toastVisible = true;
            toastTimer.restart();
        } else {
            toastVisible = false;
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
        toastTimer.stop();
        toastVisible = false;
        activeToast = null;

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
        toastTimer.stop();
        toastVisible = false;
    }

    function invokeAction(action) {
        if (!action) {
            return;
        }
        try {
            action.invoke();
        } catch (e) {
            console.warn("[Delta:Notif] Failed to invoke notification action:", e);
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

    Timer {
        id: toastTimer
        interval: 4000
        repeat: false
        onTriggered: {
            notifService.toastVisible = false;
        }
    }
}
