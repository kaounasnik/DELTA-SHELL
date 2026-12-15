pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Polkit
import "../core"

Singleton {
    id: service

    readonly property bool isRegistered: polkitAgent.isRegistered
    readonly property bool agentActive: polkitAgent.isActive
    readonly property var flow: polkitAgent.flow

    property bool previewMode: false
    property string previewError: ""
    property string previewPassword: ""

    readonly property bool isActive: agentActive || previewMode
    readonly property bool overlayActive: isActive

    property bool authenticating: false
    property string errorMessage: ""
    property string infoMessage: ""

    readonly property string actionId: {
        if (agentActive && flow) {
            return flow.actionId || "";
        }
        return previewMode ? "org.reticle.shell.preview.auth" : "";
    }

    readonly property string message: {
        if (agentActive && flow) {
            return flow.message || "Authentication is required to perform this action.";
        }
        if (previewMode) {
            return "Authentication is required to run the GParted Partition Editor (Reticle UI Preview).";
        }
        return "";
    }

    readonly property string inputPrompt: {
        if (agentActive && flow && flow.inputPrompt && flow.inputPrompt.length > 0) {
            return flow.inputPrompt.replace(/:?\s*$/, "");
        }
        return "Password";
    }

    readonly property bool responseVisible: {
        if (agentActive && flow) {
            return flow.responseVisible === true;
        }
        return false;
    }

    readonly property bool isResponseRequired: {
        if (agentActive && flow) {
            return flow.isResponseRequired === true;
        }
        return previewMode;
    }

    readonly property var identities: {
        if (agentActive && flow && flow.identities) {
            return flow.identities;
        }
        if (previewMode) {
            const user = Quickshell.env("USER") || "root";
            return ["unix-user:" + user];
        }
        return [];
    }

    readonly property string selectedIdentity: {
        if (agentActive && flow && flow.selectedIdentity !== undefined && flow.selectedIdentity !== null) {
            return formatIdentity(flow.selectedIdentity);
        }
        if (previewMode) {
            return Quickshell.env("USER") || "root";
        }
        return "";
    }

    signal authFailed(string reason)
    signal readyForInput()

    function formatIdentity(rawIdentity) {
        if (rawIdentity === null || rawIdentity === undefined) {
            return "";
        }
        const text = (typeof rawIdentity === "string")
            ? rawIdentity
            : (rawIdentity.displayName || rawIdentity.name || String(rawIdentity));
        return text.replace(/^unix-user:/, "").replace(/^unix-group:/, "group:");
    }

    function clearCompetingOverlays() {
        ShellState.controlCenterOpen = false;
        ShellState.closeLauncher();
        ShellState.closeWallpaperCarousel();
        ShellState.closePowerOverlay();
        ShellState.closeBrightnessOverlay();
        ShellState.collapseAll();
    }

    function submit(responseText) {
        if (authenticating) {
            return false;
        }

        if (previewMode && !agentActive) {
            previewError = "";
            errorMessage = "";
            infoMessage = "";
            previewPassword = responseText || "";
            authenticating = true;
            previewVerifyTimer.restart();
            return true;
        }

        if (!agentActive || !flow || !flow.isResponseRequired) {
            return false;
        }

        errorMessage = "";
        infoMessage = "";
        authenticating = true;
        flow.submit(responseText || "");
        return true;
    }

    function cancel() {
        previewVerifyTimer.stop();
        previewMode = false;
        previewError = "";
        previewPassword = "";
        authenticating = false;
        errorMessage = "";
        infoMessage = "";

        if (polkitAgent.isActive && polkitAgent.flow) {
            polkitAgent.flow.cancelAuthenticationRequest();
        }
    }

    function cycleIdentity() {
        if (!agentActive || !flow || !flow.identities || flow.identities.length < 2 || authenticating) {
            return;
        }
        const list = flow.identities;
        let idx = -1;
        for (let i = 0; i < list.length; ++i) {
            if (list[i] === flow.selectedIdentity) {
                idx = i;
                break;
            }
        }
        const nextIdx = (idx + 1) % list.length;
        flow.selectedIdentity = list[nextIdx];
        errorMessage = "";
        infoMessage = "";
    }

    function startPreview() {
        if (agentActive) {
            return true;
        }
        clearCompetingOverlays();
        authenticating = false;
        previewError = "";
        errorMessage = "";
        infoMessage = "Preview mode · Type 'reticle' to succeed, click backdrop or press Esc to exit.";
        previewMode = true;
        readyForInput();
        return true;
    }

    function stopPreview() {
        previewVerifyTimer.stop();
        previewMode = false;
        previewError = "";
        previewPassword = "";
        if (!agentActive) {
            authenticating = false;
            errorMessage = "";
            infoMessage = "";
        }
        return false;
    }

    function togglePreview() {
        if (agentActive) {
            return true;
        }
        return previewMode ? stopPreview() : startPreview();
    }

    onIsActiveChanged: {
        ShellState.polkitOpen = isActive;
        if (isActive) {
            clearCompetingOverlays();
        } else {
            previewVerifyTimer.stop();
            authenticating = false;
            errorMessage = "";
            infoMessage = "";
        }
    }

    Component.onCompleted: {
        ShellState.polkitOpen = isActive;
    }

    PolkitAgent {
        id: polkitAgent

        onIsRegisteredChanged: {
            if (isRegistered) {
                console.info("[Reticle:Polkit] Native PolkitAgent registered on D-Bus.");
            }
        }

        onAuthenticationRequestStarted: {
            service.previewMode = false;
            service.previewError = "";
            service.authenticating = false;
            service.errorMessage = "";
            service.infoMessage = "";
            service.clearCompetingOverlays();
            service.readyForInput();
        }
    }

    Connections {
        target: polkitAgent.flow

        function onSupplementaryMessageChanged() {
            const f = polkitAgent.flow;
            if (!f) {
                return;
            }
            const msg = (f.supplementaryMessage || "").trim();
            if (msg.length === 0) {
                return;
            }
            if (f.supplementaryIsError) {
                service.errorMessage = msg;
                service.infoMessage = "";
            } else {
                service.infoMessage = msg;
            }
        }

        function onIsResponseRequiredChanged() {
            const f = polkitAgent.flow;
            if (f && f.isResponseRequired) {
                service.authenticating = false;
                service.readyForInput();
            }
        }

        function onAuthenticationFailed() {
            const f = polkitAgent.flow;
            const msg = (f && f.supplementaryMessage && f.supplementaryMessage.trim().length > 0)
                ? f.supplementaryMessage.trim()
                : "Authentication failed. Please try again.";
            service.authenticating = false;
            service.infoMessage = "";
            service.errorMessage = msg;
            service.authFailed(msg);
        }

        function onAuthenticationSucceeded() {
            service.authenticating = false;
            service.errorMessage = "";
            service.infoMessage = "";
        }

        function onAuthenticationRequestCancelled() {
            console.info("[Reticle:Polkit] Authentication request cancelled by polkit daemon.");
            service.authenticating = false;
            service.errorMessage = "";
            service.infoMessage = "";
        }
    }

    Timer {
        id: registerCheckTimer
        interval: 1200
        repeat: false
        running: true
        onTriggered: {
            if (!polkitAgent.isRegistered) {
                console.warn(
                    "[Reticle:Polkit] PolkitAgent is NOT registered on D-Bus! "
                    + "Another polkit agent (e.g. hyprpolkitagent, polkit-kde-agent, or polkit-gnome) "
                    + "is likely already holding the session slot. Disable/stop it and reload Reticle Shell."
                );
            }
        }
    }

    Timer {
        id: previewVerifyTimer
        interval: 420
        repeat: false
        onTriggered: {
            if (!service.previewMode) {
                return;
            }
            service.authenticating = false;
            if (service.previewPassword === "reticle") {
                service.stopPreview();
            } else {
                const msg = "Authentication failed. Incorrect password.";
                service.previewError = msg;
                service.infoMessage = "";
                service.errorMessage = msg;
                service.authFailed(msg);
            }
        }
    }
}
