pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import "../core"

Singleton {
    id: audio

    readonly property var defaultSink: Pipewire.defaultAudioSink
    readonly property var defaultSource: Pipewire.defaultAudioSource

    // Ignore PipeWire startup initialization noise for the first 1500ms
    property bool startupGuardActive: true
    property double _lastInternalAudioWriteMs: 0
    property int _lastSinkId: -1
    property real _lastOutVol: -1
    property bool _lastOutMuted: false
    property int _lastSourceId: -1
    property real _lastInVol: -1
    property bool _lastInMuted: false

    Timer {
        id: startupGuardTimer
        interval: 1500
        repeat: false
        running: true
        onTriggered: audio.startupGuardActive = false
    }

    function syncOutputHotState(triggerIfChanged) {
        if (!hasOutput) {
            _lastSinkId = -1;
            return;
        }
        const sid = (defaultSink && defaultSink.id !== undefined && defaultSink.id !== null)
            ? Number(defaultSink.id)
            : 0;
        const vol = rawOutputVolume;
        const muted = outputMuted;

        if (_lastSinkId !== sid) {
            _lastSinkId = sid;
            _lastOutVol = vol;
            _lastOutMuted = muted;
            return;
        }

        const volChanged = Math.abs(vol - _lastOutVol) >= 0.002;
        const muteChanged = muted !== _lastOutMuted;
        if (!volChanged && !muteChanged) {
            return;
        }

        _lastOutVol = vol;
        _lastOutMuted = muted;

        if (triggerIfChanged && !startupGuardActive && (Date.now() - _lastInternalAudioWriteMs) >= 250) {
            ShellState.triggerHotIsland("audio", 2200);
        }
    }

    function syncInputHotState(triggerIfChanged) {
        if (!hasInput) {
            _lastSourceId = -1;
            return;
        }
        const sid = (defaultSource && defaultSource.id !== undefined && defaultSource.id !== null)
            ? Number(defaultSource.id)
            : 0;
        const vol = rawInputVolume;
        const muted = inputMuted;

        if (_lastSourceId !== sid) {
            _lastSourceId = sid;
            _lastInVol = vol;
            _lastInMuted = muted;
            return;
        }

        const volChanged = Math.abs(vol - _lastInVol) >= 0.002;
        const muteChanged = muted !== _lastInMuted;
        if (!volChanged && !muteChanged) {
            return;
        }

        _lastInVol = vol;
        _lastInMuted = muted;

        if (triggerIfChanged && !startupGuardActive && (Date.now() - _lastInternalAudioWriteMs) >= 250) {
            ShellState.triggerHotIsland("audio", 2200);
        }
    }

    onHasOutputChanged: syncOutputHotState(false)
    onDefaultSinkChanged: syncOutputHotState(false)
    onRawOutputVolumeChanged: syncOutputHotState(true)
    onOutputMutedChanged: syncOutputHotState(true)

    onHasInputChanged: syncInputHotState(false)
    onDefaultSourceChanged: syncInputHotState(false)
    onRawInputVolumeChanged: syncInputHotState(true)
    onInputMutedChanged: syncInputHotState(true)

    // Deduplicated list of default nodes + all non-stream audio sinks/sources for PwObjectTracker
    readonly property var trackedNodes: {
        const out = [];
        const seen = ({});

        function addNode(node) {
            if (!node) {
                return;
            }
            const key = (node.id !== undefined && node.id !== null) ? String(node.id) : "";
            if (key.length > 0 && seen[key]) {
                return;
            }
            if (key.length > 0) {
                seen[key] = true;
            }
            out.push(node);
        }

        addNode(Pipewire.defaultAudioSink);
        addNode(Pipewire.defaultAudioSource);

        const all = (Pipewire.nodes && Pipewire.nodes.values) ? Pipewire.nodes.values : [];
        for (let i = 0; i < all.length; ++i) {
            const n = all[i];
            if (n && n.audio && !n.isStream) {
                addNode(n);
            }
        }
        return out;
    }

    // Mandatory tracker keeping .audio.volume, .audio.muted, and node metadata live with zero polling
    PwObjectTracker {
        id: pwTracker
        objects: audio.trackedNodes
    }

    readonly property bool hasOutput: defaultSink !== null
        && defaultSink !== undefined
        && defaultSink.ready === true
        && defaultSink.audio !== null
        && defaultSink.audio !== undefined

    readonly property bool hasInput: defaultSource !== null
        && defaultSource !== undefined
        && defaultSource.ready === true
        && defaultSource.audio !== null
        && defaultSource.audio !== undefined

    // Preserves unclipped math if externally boosted > 1.0 while clamping UI slider/ring values to 0.0..1.0
    readonly property real rawOutputVolume: {
        if (!hasOutput) {
            return 0.0;
        }
        const v = Number(defaultSink.audio.volume);
        return (isNaN(v) || v < 0.0) ? 0.0 : v;
    }

    readonly property real outputVolume: Math.min(1.0, rawOutputVolume)
    readonly property int outputPercent: Math.round(rawOutputVolume * 100)
    readonly property bool outputMuted: hasOutput ? (defaultSink.audio.muted === true) : true
    readonly property string outputName: hasOutput ? deviceLabel(defaultSink) : "No Output"

    readonly property real rawInputVolume: {
        if (!hasInput) {
            return 0.0;
        }
        const v = Number(defaultSource.audio.volume);
        return (isNaN(v) || v < 0.0) ? 0.0 : v;
    }

    readonly property real inputVolume: Math.min(1.0, rawInputVolume)
    readonly property int inputPercent: Math.round(rawInputVolume * 100)
    readonly property bool inputMuted: hasInput ? (defaultSource.audio.muted === true) : true
    readonly property string inputName: hasInput ? deviceLabel(defaultSource) : "No Input"

    // Filtered real audio sinks (excludes streams)
    readonly property var outputDevices: {
        const all = (Pipewire.nodes && Pipewire.nodes.values) ? Pipewire.nodes.values : [];
        const list = [];
        for (let i = 0; i < all.length; ++i) {
            const node = all[i];
            if (!node || !node.audio || !node.isSink || node.isStream) {
                continue;
            }
            // Touch reactive metadata so labels refresh immediately when hot-plugged devices become ready
            const _ready = node.ready;
            const _nick = node.nickname;
            const _desc = node.description;
            list.push(node);
        }
        list.sort((a, b) => deviceLabel(a).localeCompare(deviceLabel(b), undefined, { sensitivity: "base" }));
        return list;
    }

    // Filtered real audio input sources (excludes streams and virtual .monitor sources)
    readonly property var inputDevices: {
        const all = (Pipewire.nodes && Pipewire.nodes.values) ? Pipewire.nodes.values : [];
        const list = [];
        for (let i = 0; i < all.length; ++i) {
            const node = all[i];
            if (!node || !node.audio || node.isSink || node.isStream) {
                continue;
            }

            const _ready = node.ready;
            const _nick = node.nickname;
            const _desc = node.description;

            const rawName = String(node.name || "").toLowerCase();
            if (rawName.endsWith(".monitor") || rawName.indexOf(".monitor.") !== -1) {
                continue;
            }

            const props = node.properties || ({});
            const devClass = String(props["device.class"] || "").toLowerCase();
            if (devClass === "monitor") {
                continue;
            }

            const mediaClass = String(props["media.class"] || "");
            if (mediaClass.length > 0 && mediaClass.indexOf("Audio/Source") !== 0) {
                continue;
            }

            list.push(node);
        }
        list.sort((a, b) => deviceLabel(a).localeCompare(deviceLabel(b), undefined, { sensitivity: "base" }));
        return list;
    }

    function deviceLabel(node) {
        if (!node) {
            return "Unavailable";
        }
        const nick = (typeof node.nickname === "string") ? node.nickname.trim() : "";
        if (nick.length > 0) {
            return nick;
        }
        const desc = (typeof node.description === "string") ? node.description.trim() : "";
        if (desc.length > 0) {
            return desc;
        }
        const raw = (typeof node.name === "string") ? node.name.trim() : "";
        return raw.length > 0 ? raw : "Audio Device";
    }

    function isDefaultOutput(node) {
        const cur = Pipewire.defaultAudioSink;
        if (!node || !cur) {
            return false;
        }
        return (node.id !== undefined && cur.id !== undefined) ? (node.id === cur.id) : (node === cur);
    }

    function isDefaultInput(node) {
        const cur = Pipewire.defaultAudioSource;
        if (!node || !cur) {
            return false;
        }
        return (node.id !== undefined && cur.id !== undefined) ? (node.id === cur.id) : (node === cur);
    }

    function setOutputVolume(val) {
        const node = Pipewire.defaultAudioSink;
        if (!node || !node.ready || !node.audio) {
            return;
        }
        const n = Number(val);
        if (isNaN(n)) {
            return;
        }
        _lastInternalAudioWriteMs = Date.now();
        node.audio.volume = Math.max(0.0, Math.min(1.0, n));
    }

    function stepOutputVolume(delta) {
        const node = Pipewire.defaultAudioSink;
        if (!node || !node.ready || !node.audio) {
            return;
        }
        const d = Number(delta);
        if (isNaN(d)) {
            return;
        }
        const cur = Number(node.audio.volume);
        const base = (isNaN(cur) || cur < 0.0) ? 0.0 : cur;
        _lastInternalAudioWriteMs = Date.now();
        node.audio.volume = Math.max(0.0, Math.min(1.0, base + d));
    }

    function toggleOutputMute() {
        const node = Pipewire.defaultAudioSink;
        if (!node || !node.ready || !node.audio) {
            return;
        }
        _lastInternalAudioWriteMs = Date.now();
        node.audio.muted = !node.audio.muted;
    }

    function setInputVolume(val) {
        const node = Pipewire.defaultAudioSource;
        if (!node || !node.ready || !node.audio) {
            return;
        }
        const n = Number(val);
        if (isNaN(n)) {
            return;
        }
        _lastInternalAudioWriteMs = Date.now();
        node.audio.volume = Math.max(0.0, Math.min(1.0, n));
    }

    function toggleInputMute() {
        const node = Pipewire.defaultAudioSource;
        if (!node || !node.ready || !node.audio) {
            return;
        }
        _lastInternalAudioWriteMs = Date.now();
        node.audio.muted = !node.audio.muted;
    }

    function setDefaultOutput(node) {
        if (!node || !node.audio || !node.isSink || node.isStream) {
            return;
        }
        Pipewire.preferredDefaultAudioSink = node;
    }

    function setDefaultInput(node) {
        if (!node || !node.audio || node.isSink || node.isStream) {
            return;
        }
        Pipewire.preferredDefaultAudioSource = node;
    }
}
