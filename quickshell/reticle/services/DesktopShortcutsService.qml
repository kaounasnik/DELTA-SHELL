pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: svc

    // =========================================================================
    // REACTIVE STATE (DEMAND-LOADED ONLY WHEN APP SHORTCUTS OPENS — 0% IDLE CPU)
    // =========================================================================
    property var entries: []
    property bool loading: false
    property bool saving: false
    property bool preparingIcon: false
    property string lastStatus: ""
    property string lastError: ""
    property var lastValidationWarnings: []
    property var runningWindowClasses: []
    property var lastPreparedIcon: null

    signal saveCompleted(bool ok, var result)
    signal deleteCompleted(bool ok, string filename)
    signal iconPrepared(var result)

    readonly property string scriptPath: decodeURIComponent(
        Qt.resolvedUrl("../scripts/desktop_creator.py").toString().replace(/^file:\/\//, "")
    )

    readonly property string applicationsDir: {
        const home = Quickshell.env("HOME") || "~";
        return home + "/.local/share/applications/";
    }

    readonly property string managedIconsDir: {
        const home = Quickshell.env("HOME") || "~";
        return home + "/.local/share/icons/reticle-apps/";
    }

    // =========================================================================
    // PUBLIC API
    // =========================================================================
    function clearFeedback() {
        lastStatus = "";
        lastError = "";
        lastValidationWarnings = [];
    }

    function slugifyName(rawName) {
        let s = String(rawName || "").trim().toLowerCase();
        if (s.endsWith(".desktop")) {
            s = s.slice(0, -8);
        }
        s = s.replace(/[^a-z0-9._-]+/g, "-").replace(/-{2,}/g, "-").replace(/^[._-]+|[._-]+$/g, "");
        return s.length > 0 ? s.slice(0, 96) : "custom-app";
    }

    function stripFileUri(urlOrPath) {
        let s = String(urlOrPath || "").trim();
        if (s.startsWith("file://")) {
            try {
                s = decodeURIComponent(s.replace(/^file:\/\//, ""));
            } catch (e) {
                s = s.replace(/^file:\/\//, "");
            }
        }
        return s;
    }

    function refresh() {
        if (listProc.running) {
            return;
        }
        loading = true;
        listProc.command = ["python3", scriptPath, "list"];
        listProc.running = true;
    }

    function saveEntry(payload) {
        if (!payload || saving || saveProc.running) {
            return false;
        }
        saving = true;
        lastError = "";
        lastStatus = "";
        lastValidationWarnings = [];

        const jsonStr = JSON.stringify(payload);
        // Pipe JSON cleanly over stdin with guaranteed EOF
        saveProc.command = [
            "sh", "-c",
            "printf '%s' \"$2\" | python3 \"$1\" save",
            "_",
            scriptPath,
            jsonStr
        ];
        saveProc.running = true;
        return true;
    }

    function deleteEntry(filename) {
        const fname = String(filename || "").trim();
        if (fname.length === 0 || deleteProc.running) {
            return false;
        }
        lastError = "";
        lastStatus = "";
        _pendingDeleteFilename = fname;
        deleteProc.command = ["python3", scriptPath, "delete", fname];
        deleteProc.running = true;
        return true;
    }

    function duplicateEntry(entry) {
        if (!entry) {
            return null;
        }
        const existingSet = {};
        const list = Array.isArray(entries) ? entries : [];
        for (let i = 0; i < list.length; ++i) {
            if (list[i] && list[i].filename) {
                existingSet[String(list[i].filename).toLowerCase()] = true;
            }
        }

        const baseStem = slugifyName(String(entry.filename || entry.name || "custom-app").replace(/\.desktop$/i, ""));
        let candidate = baseStem + "-copy.desktop";
        let counter = 2;
        while (existingSet[candidate.toLowerCase()] && counter < 99) {
            candidate = baseStem + "-copy-" + counter + ".desktop";
            counter += 1;
        }

        const baseName = String(entry.name || "Custom App").trim();
        return {
            originalFilename: "",
            filename: candidate,
            type: String(entry.type || "Application"),
            name: baseName + " Copy",
            genericName: String(entry.genericName || ""),
            comment: String(entry.comment || ""),
            exec: String(entry.exec || ""),
            url: String(entry.url || ""),
            envVars: Array.isArray(entry.envVars) ? entry.envVars.slice() : [],
            icon: String(entry.icon || ""),
            iconPreviewPath: String(entry.iconPreviewPath || ""),
            categories: Array.isArray(entry.categories) ? entry.categories.slice() : [],
            keywords: Array.isArray(entry.keywords) ? entry.keywords.slice() : [],
            path: String(entry.path || ""),
            terminal: !!entry.terminal,
            startupWMClass: String(entry.startupWMClass || ""),
            tryExec: String(entry.tryExec || ""),
            mimeTypes: Array.isArray(entry.mimeTypes) ? entry.mimeTypes.slice() : [],
            startupNotify: !!entry.startupNotify,
            prefersNonDefaultGPU: !!entry.prefersNonDefaultGPU,
            noDisplay: !!entry.noDisplay,
            hidden: !!entry.hidden,
            singleMainWindow: !!entry.singleMainWindow,
            isReticleCreated: true
        };
    }

    function launchEntry(filename) {
        const fname = String(filename || "").trim();
        if (fname.length === 0 || launchProc.running) {
            return false;
        }
        lastError = "";
        launchProc.command = ["python3", scriptPath, "launch", fname];
        launchProc.running = true;
        return true;
    }

    function prepareIcon(pathOrName, importIcon, slug) {
        const cleaned = stripFileUri(pathOrName);
        if (cleaned.length === 0) {
            const emptyRes = { ok: true, resolvedPath: "", previewUrl: "", convertedFromIco: false };
            lastPreparedIcon = emptyRes;
            iconPrepared(emptyRes);
            return true;
        }
        if (prepareIconProc.running) {
            prepareIconProc.running = false;
        }
        preparingIcon = true;
        const shouldImport = (importIcon === undefined || importIcon === null) ? true : !!importIcon;
        const args = ["python3", scriptPath, "prepare-icon", cleaned, "--import", shouldImport ? "true" : "false"];
        const slugStr = String(slug || "").trim();
        if (slugStr.length > 0) {
            args.push("--slug", slugStr);
        }
        prepareIconProc.command = args;
        prepareIconProc.running = true;
        return true;
    }

    function refreshWindowClasses() {
        if (windowClassesProc.running) {
            return;
        }
        windowClassesProc.command = ["python3", scriptPath, "window-classes"];
        windowClassesProc.running = true;
    }

    property string _pendingDeleteFilename: ""

    // =========================================================================
    // PROCESSES (ALL CLEANED UP IN Component.onDestruction)
    // =========================================================================
    Process {
        id: listProc

        stdout: StdioCollector {
            id: listStdout
            onStreamFinished: {
                const raw = String(listStdout.text || "").trim();
                if (raw.length === 0) {
                    svc.entries = [];
                    return;
                }
                try {
                    const parsed = JSON.parse(raw);
                    if (Array.isArray(parsed)) {
                        svc.entries = parsed;
                    } else if (parsed && parsed.error) {
                        svc.lastError = String(parsed.error);
                    }
                } catch (e) {
                    svc.lastError = "Failed to read user .desktop library";
                    console.warn("[Reticle:DesktopShortcutsService] list parse error:", e);
                }
            }
        }

        onExited: (exitCode, exitStatus) => {
            svc.loading = false;
            if (exitCode !== 0 && svc.lastError.length === 0) {
                svc.lastError = "Unable to scan ~/.local/share/applications";
            }
        }
    }

    Process {
        id: saveProc

        stdout: StdioCollector {
            id: saveStdout
            onStreamFinished: {
                const raw = String(saveStdout.text || "").trim();
                if (raw.length === 0) {
                    svc.lastError = "No response received from desktop creator backend";
                    svc.saveCompleted(false, null);
                    return;
                }
                try {
                    const parsed = JSON.parse(raw);
                    if (parsed && parsed.ok === true) {
                        svc.lastError = "";
                        const warnings = Array.isArray(parsed.validationWarnings) ? parsed.validationWarnings : [];
                        svc.lastValidationWarnings = warnings;
                        const fname = String(parsed.filename || "");
                        if (parsed.validationOk === false && warnings.length > 0) {
                            svc.lastStatus = "Saved " + fname + " with validation warnings";
                        } else if (parsed.convertedFromIco) {
                            svc.lastStatus = "Saved " + fname + " (ICO → PNG converted)";
                        } else {
                            svc.lastStatus = "Saved " + fname + " (validated)";
                        }
                        svc.saveCompleted(true, parsed);
                        svc.refresh();
                    } else {
                        svc.lastError = String((parsed && parsed.error) || "Failed to save shortcut");
                        svc.saveCompleted(false, parsed);
                    }
                } catch (e) {
                    svc.lastError = "Unexpected response while saving shortcut";
                    console.warn("[Reticle:DesktopShortcutsService] save parse error:", e);
                    svc.saveCompleted(false, null);
                }
            }
        }

        onExited: (exitCode, exitStatus) => {
            svc.saving = false;
            if (exitCode !== 0 && svc.lastError.length === 0) {
                svc.lastError = "Desktop shortcut save failed";
                svc.saveCompleted(false, null);
            }
        }
    }

    Process {
        id: deleteProc

        stdout: StdioCollector {
            id: deleteStdout
            onStreamFinished: {
                const raw = String(deleteStdout.text || "").trim();
                const fname = svc._pendingDeleteFilename;
                if (raw.length === 0) {
                    svc.lastError = "Failed to delete shortcut";
                    svc.deleteCompleted(false, fname);
                    return;
                }
                try {
                    const parsed = JSON.parse(raw);
                    if (parsed && parsed.ok === true) {
                        svc.lastError = "";
                        svc.lastStatus = "Deleted " + String(parsed.deleted || fname);
                        svc.deleteCompleted(true, String(parsed.deleted || fname));
                        svc.refresh();
                    } else {
                        svc.lastError = String((parsed && parsed.error) || "Failed to delete shortcut");
                        svc.deleteCompleted(false, fname);
                    }
                } catch (e) {
                    svc.lastError = "Unexpected response while deleting shortcut";
                    svc.deleteCompleted(false, fname);
                }
            }
        }

        onExited: (exitCode, exitStatus) => {
            svc._pendingDeleteFilename = "";
        }
    }

    Process {
        id: launchProc

        stdout: StdioCollector {
            id: launchStdout
            onStreamFinished: {
                const raw = String(launchStdout.text || "").trim();
                if (raw.length === 0) {
                    return;
                }
                try {
                    const parsed = JSON.parse(raw);
                    if (parsed && parsed.ok === true) {
                        svc.lastError = "";
                        svc.lastStatus = "Launched " + String(parsed.launched || "");
                    } else if (parsed && parsed.error) {
                        svc.lastError = String(parsed.error);
                    }
                } catch (e) {
                    console.warn("[Reticle:DesktopShortcutsService] launch parse error:", e);
                }
            }
        }
    }

    Process {
        id: prepareIconProc

        stdout: StdioCollector {
            id: prepareIconStdout
            onStreamFinished: {
                const raw = String(prepareIconStdout.text || "").trim();
                if (raw.length === 0) {
                    return;
                }
                try {
                    const parsed = JSON.parse(raw);
                    svc.lastPreparedIcon = parsed;
                    if (parsed && parsed.ok !== true && parsed.error) {
                        svc.lastError = String(parsed.error);
                    } else {
                        svc.lastError = "";
                    }
                    svc.iconPrepared(parsed);
                } catch (e) {
                    console.warn("[Reticle:DesktopShortcutsService] prepare-icon parse error:", e);
                }
            }
        }

        onExited: (exitCode, exitStatus) => {
            svc.preparingIcon = false;
        }
    }

    Process {
        id: windowClassesProc

        stdout: StdioCollector {
            id: windowClassesStdout
            onStreamFinished: {
                const raw = String(windowClassesStdout.text || "").trim();
                if (raw.length === 0) {
                    return;
                }
                try {
                    const parsed = JSON.parse(raw);
                    if (parsed && parsed.ok === true && Array.isArray(parsed.windows)) {
                        svc.runningWindowClasses = parsed.windows;
                    }
                } catch (e) {
                    console.warn("[Reticle:DesktopShortcutsService] window-classes parse error:", e);
                }
            }
        }
    }

    Component.onDestruction: {
        listProc.running = false;
        saveProc.running = false;
        deleteProc.running = false;
        launchProc.running = false;
        prepareIconProc.running = false;
        windowClassesProc.running = false;
    }
}
