pragma Singleton

import QtQuick
import QtMultimedia
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import "../core"

Singleton {
    id: service

    // =========================================================================
    // OUTPUT DIRECTORIES (created on demand via mkdir -p)
    // =========================================================================
    readonly property string homeDir: Quickshell.env("HOME") || ""
    readonly property string voiceDir: homeDir + "/Music/Recordings"
    readonly property string videoDir: homeDir + "/Videos/Recordings"
    readonly property string photoDir: homeDir + "/Pictures/Photos"

    // =========================================================================
    // VOICE RECORDER PUBLIC STATE (.mp3 -> ~/Music/Recordings)
    // =========================================================================
    readonly property int spectrumBarCount: 20

    property bool voiceStaged: false
    property bool voiceRecording: false
    property int voiceElapsedSec: 0
    readonly property string voiceFormatted: formatDuration(voiceElapsedSec)
    property var voiceSpectrum: zeroSpectrum()

    // Internal voice recording coordination
    property real _voiceAnchorMs: 0
    property string _voicePendingPath: ""
    property string _voicePendingName: ""
    property string _voiceActiveName: ""
    property bool _voiceStopping: false

    // =========================================================================
    // SCREEN / CAMERA VIDEO RECORDER PUBLIC STATE (.mp4 -> ~/Videos/Recordings)
    // Strictly mutually exclusive: recordingMode is "none" | "screen" | "camera"
    // =========================================================================
    property string recordingMode: "none"
    readonly property bool screenRecording: recordingMode === "screen"
    readonly property bool cameraRecording: recordingMode === "camera"
    readonly property bool videoRecording: recordingMode !== "none"
    property bool videoPaused: false
    property bool videoFinalizing: false
    property int videoElapsedSec: 0
    readonly property string videoFormatted: formatDuration(videoElapsedSec)

    // Internal screen recording coordination
    property real _videoAccumulatedMs: 0
    property real _videoAnchorMs: 0
    property string _videoTempDir: ""
    property string _videoFinalPath: ""
    property string _videoFinalName: ""
    property string _videoOutputName: ""
    property int _videoSegmentIndex: 0
    property string _videoStopAction: "" // "" | "pause" | "stop" | "abort"
    property bool _videoPendingResume: false
    property bool _videoStopDuringPrepare: false

    // =========================================================================
    // CAMERA PIPELINE & CAMERA VIDEO RECORDING STATE (OWNED BY SINGLETON)
    // Keeps camera active strictly while expanded preview OR camera recording
    // =========================================================================
    property int selectedCameraIndex: 0
    property var _previewOutputs: []
    property bool _cameraInitialized: false
    property string _cameraFinalPath: ""
    property string _cameraFinalName: ""
    property bool _cameraStopping: false
    property bool _cameraHadError: false
    property bool _cameraStopDuringPrepare: false
    property bool _pendingPhotoCapture: false
    property string _lastPhotoFileName: ""

    readonly property var cameras: mediaDevices.videoInputs
    readonly property int cameraCount: cameras ? cameras.length : 0
    readonly property bool hasCamera: cameraCount > 0
    readonly property int safeCameraIndex: hasCamera
        ? Math.max(0, Math.min(cameraCount - 1, selectedCameraIndex))
        : -1
    readonly property var activeCameraDevice: safeCameraIndex >= 0
        ? cameras[safeCameraIndex]
        : mediaDevices.defaultVideoInput
    readonly property string activeCameraLabel: {
        if (!hasCamera || !activeCameraDevice) {
            return "No Camera";
        }
        const desc = String(activeCameraDevice.description || "").trim();
        return desc.length > 0 ? desc : ("Camera " + (safeCameraIndex + 1));
    }
    readonly property bool hasActivePreview: _previewOutputs.length > 0
    readonly property bool cameraActive: hasCamera && (hasActivePreview || cameraRecording)
    readonly property bool canSnapPhoto: hasCamera && cameraActive && camImageCapture.readyForCapture

    signal cameraShutterFlash()

    // =========================================================================
    // PHOTO CAPTURE DIRECTORY COORDINATION (~/Pictures/Photos)
    // =========================================================================
    property bool photoDirReady: false
    signal photoDirEnsured()

    // Lightweight zero-dependency live mic spectrum feeder (parec -> Goertzel 20 bars @ ~25fps)
    readonly property string _spectrumPythonScript: [
        "import ctypes, math, signal, struct, subprocess, sys",
        "N = 640",
        "RATE = 16000",
        "BARS = 20",
        "WIN_N = 256",
        "FREQS = [120.0 * ((6000.0 / 120.0) ** (i / float(BARS - 1))) for i in range(BARS)]",
        "HANN = [0.5 * (1.0 - math.cos(2.0 * math.pi * n / (WIN_N - 1))) for n in range(WIN_N)]",
        "COEFFS = [2.0 * math.cos(2.0 * math.pi * f / RATE) for f in FREQS]",
        "def set_pdeathsig():",
        "    try:",
        "        ctypes.CDLL('libc.so.6').prctl(1, signal.SIGTERM)",
        "    except Exception:",
        "        pass",
        "proc = subprocess.Popen(",
        "    ['parec', '--raw', '--format=s16le', '--channels=1', '--rate=16000', '--latency-msec=40'],",
        "    stdout=subprocess.PIPE,",
        "    stderr=subprocess.DEVNULL,",
        "    preexec_fn=set_pdeathsig,",
        ")",
        "def cleanup(*_):",
        "    try:",
        "        proc.terminate()",
        "    except Exception:",
        "        pass",
        "    try:",
        "        proc.wait(timeout=0.3)",
        "    except Exception:",
        "        try:",
        "            proc.kill()",
        "        except Exception:",
        "            pass",
        "    sys.exit(0)",
        "signal.signal(signal.SIGTERM, cleanup)",
        "signal.signal(signal.SIGINT, cleanup)",
        "levels = [0.0] * BARS",
        "chunk_bytes = N * 2",
        "fmt = '<' + str(N) + 'h'",
        "off = (N - WIN_N) // 2",
        "try:",
        "    while True:",
        "        buf = proc.stdout.read(chunk_bytes)",
        "        if not buf or len(buf) < chunk_bytes:",
        "            break",
        "        samples = struct.unpack(fmt, buf)",
        "        sq = 0.0",
        "        for s in samples:",
        "            sq += s * s",
        "        rms = math.sqrt(sq / N) / 32768.0",
        "        win = [samples[off + n] * HANN[n] / 32768.0 for n in range(WIN_N)]",
        "        out = []",
        "        for i in range(BARS):",
        "            c = COEFFS[i]",
        "            s1 = 0.0",
        "            s2 = 0.0",
        "            for x in win:",
        "                s0 = x + c * s1 - s2",
        "                s2 = s1",
        "                s1 = s0",
        "            power = s1 * s1 + s2 * s2 - c * s1 * s2",
        "            mag = math.sqrt(max(0.0, power)) / (WIN_N * 0.25)",
        "            val = math.log1p(mag * 18.0 + rms * 4.5) / math.log1p(14.0)",
        "            val = max(0.0, min(1.0, val))",
        "            prev = levels[i]",
        "            alpha = 0.65 if val > prev else 0.30",
        "            lvl = prev + alpha * (val - prev)",
        "            levels[i] = lvl",
        "            out.append('{:.3f}'.format(lvl))",
        "        sys.stdout.write(','.join(out) + '\\n')",
        "        sys.stdout.flush()",
        "except (BrokenPipeError, KeyboardInterrupt):",
        "    pass",
        "finally:",
        "    cleanup()"
    ].join("\n")

    // Finalization script for single-segment move or multi-segment lossless ffmpeg concat
    readonly property string _videoFinalizeScript: [
        "temp_dir=\"$1\"",
        "final_path=\"$2\"",
        "out_dir=\"$3\"",
        "mkdir -p \"$out_dir\"",
        "set --",
        "for f in \"$temp_dir\"/part_*.mp4; do",
        "  if [ -s \"$f\" ]; then",
        "    set -- \"$@\" \"$f\"",
        "  fi",
        "done",
        "if [ \"$#\" -eq 0 ]; then",
        "  rm -rf \"$temp_dir\"",
        "  exit 1",
        "fi",
        "if [ \"$#\" -eq 1 ]; then",
        "  mv -f \"$1\" \"$final_path\"",
        "  rc=$?",
        "  rm -rf \"$temp_dir\"",
        "  exit $rc",
        "fi",
        "list_file=\"$temp_dir/list.txt\"",
        ": > \"$list_file\"",
        "for seg in \"$@\"; do",
        "  escaped=$(printf \"%s\" \"$seg\" | sed \"s/'/'\\\\\\\\''/g\")",
        "  printf \"file '%s'\\n\" \"$escaped\" >> \"$list_file\"",
        "done",
        "ffmpeg -y -f concat -safe 0 -i \"$list_file\" -c copy \"$final_path\" >/dev/null 2>&1",
        "rc=$?",
        "rm -rf \"$temp_dir\"",
        "exit $rc"
    ].join("\n")

    // =========================================================================
    // HELPERS
    // =========================================================================
    function zeroSpectrum() {
        const arr = [];
        for (let i = 0; i < spectrumBarCount; ++i) {
            arr.push(0.0);
        }
        return arr;
    }

    function pad2(n) {
        const v = Math.max(0, Math.floor(Number(n) || 0));
        return (v < 10 ? "0" : "") + v;
    }

    function pad3(n) {
        const v = Math.max(0, Math.floor(Number(n) || 0));
        if (v < 10) return "00" + v;
        if (v < 100) return "0" + v;
        return String(v);
    }

    function timestampString() {
        const d = new Date();
        return "" + d.getFullYear()
            + pad2(d.getMonth() + 1)
            + pad2(d.getDate())
            + "_"
            + pad2(d.getHours())
            + pad2(d.getMinutes())
            + pad2(d.getSeconds());
    }

    function formatDuration(totalSeconds) {
        const s = Math.max(0, Math.floor(Number(totalSeconds) || 0));
        if (s < 3600) {
            const mm = Math.floor(s / 60);
            const ss = s % 60;
            return pad2(mm) + ":" + pad2(ss);
        }
        const hh = Math.floor(s / 3600);
        const mm = Math.floor((s % 3600) / 60);
        const ss = s % 60;
        return pad2(hh) + ":" + pad2(mm) + ":" + pad2(ss);
    }

    function sendNotification(title, body) {
        notifyProc.running = false;
        notifyProc.command = ["notify-send", "-a", "Reticle Shell", title, body];
        notifyProc.running = true;
    }

    function _parseSpectrumLine(line) {
        if (!voiceRecording) {
            return;
        }
        const trimmed = String(line || "").trim();
        if (trimmed.length === 0) {
            return;
        }
        const parts = trimmed.split(",");
        if (parts.length < spectrumBarCount) {
            return;
        }
        const next = [];
        for (let i = 0; i < spectrumBarCount; ++i) {
            const val = parseFloat(parts[i]);
            next.push(isNaN(val) ? 0.0 : Math.max(0.0, Math.min(1.0, val)));
        }
        voiceSpectrum = next;
    }

    // =========================================================================
    // VOICE RECORDER ACTIONS
    // =========================================================================
    function stageVoiceRecorder() {
        if (voiceRecording) {
            ShellState.dockTransientIsland("voicerec");
            Qt.callLater(() => {
                if (service.voiceRecording) {
                    ShellState.setStagedExtended("voicerec");
                }
            });
            return;
        }
        voiceStaged = true;
        voiceElapsedSec = 0;
        voiceSpectrum = zeroSpectrum();
        ShellState.dockTransientIsland("voicerec");
        // Defer acquiring staged focus grab by one frame so Control Center grab releases cleanly
        Qt.callLater(() => {
            if (service.voiceStaged && !service.voiceRecording) {
                ShellState.setStagedExtended("voicerec");
            }
        });
    }

    function dismissVoiceStaging() {
        if (voiceRecording) {
            return;
        }
        voiceStaged = false;
        voiceElapsedSec = 0;
        voiceSpectrum = zeroSpectrum();
        if (ShellState.stagedExtendedId === "voicerec") {
            ShellState.clearStagedExtended();
        }
        ShellState.closeIsland("voicerec");
    }

    function startVoiceRecording() {
        if (voiceRecording || voiceProc.running || voicePrepareProc.running) {
            return;
        }

        const ts = timestampString();
        const fileName = "voice_" + ts + ".mp3";
        _voicePendingName = fileName;
        _voicePendingPath = voiceDir + "/" + fileName;
        _voiceActiveName = fileName;
        _voiceStopping = false;

        voiceStaged = false;
        voiceRecording = true;
        voiceElapsedSec = 0;
        _voiceAnchorMs = Date.now();
        voiceSpectrum = zeroSpectrum();

        ShellState.dockTransientIsland("voicerec");

        // Release staged hold into normal hover so moving cursor away collapses to minimal 32x32 spectrogram
        if (ShellState.stagedExtendedId === "voicerec") {
            ShellState.clearStagedExtended();
            ShellState.setHovered("voicerec", "");
        }

        voicePrepareProc.running = false;
        voicePrepareProc.command = ["mkdir", "-p", voiceDir];
        voicePrepareProc.running = true;
    }

    function stopVoiceRecording() {
        if (!voiceRecording && !voiceProc.running && !voicePrepareProc.running) {
            if (voiceStaged) {
                dismissVoiceStaging();
            }
            return;
        }

        voiceRecording = false;
        voiceStaged = false;
        voiceElapsedSec = 0;
        _voiceAnchorMs = 0;
        voiceSpectrum = zeroSpectrum();

        // Kill spectrum feeder immediately (zero idle CPU)
        spectrumProc.running = false;

        if (ShellState.stagedExtendedId === "voicerec") {
            ShellState.clearStagedExtended();
        }
        ShellState.closeIsland("voicerec");

        if (voicePrepareProc.running) {
            _voiceStopping = false;
            _voicePendingPath = "";
            _voicePendingName = "";
            _voiceActiveName = "";
            voicePrepareProc.running = false;
            return;
        }

        if (voiceProc.running) {
            _voiceStopping = true;
            const pid = voiceProc.processId;
            if (pid > 0) {
                voiceSignalProc.running = false;
                voiceSignalProc.command = ["kill", "-INT", String(pid)];
                voiceSignalProc.running = true;
                voiceKillFallbackTimer.restart();
            } else {
                voiceProc.running = false;
            }
        }
    }

    // =========================================================================
    // SCREEN RECORDER ACTIONS (wf-recorder -> screen_YYYYMMDD_HHMMSS.mp4)
    // =========================================================================
    function _resolveVideoOutputName() {
        if (Quickshell.screens && Quickshell.screens.length > 1) {
            const focused = Hyprland.focusedMonitor;
            if (focused && focused.name && focused.name.length > 0) {
                return focused.name;
            }
            if (Quickshell.screens[0] && Quickshell.screens[0].name) {
                return Quickshell.screens[0].name;
            }
        }
        return "";
    }

    function _spawnNextVideoSegment() {
        if (!screenRecording || videoPaused || videoFinalizing) {
            return;
        }
        _videoSegmentIndex += 1;
        const segPath = _videoTempDir + "/part_" + pad3(_videoSegmentIndex) + ".mp4";
        const cmd = ["wf-recorder", "-a"];
        if (_videoOutputName.length > 0) {
            cmd.push("-o", _videoOutputName);
        }
        cmd.push("-f", segPath);

        _videoStopAction = "";
        _videoAnchorMs = Date.now();
        videoRecProc.running = false;
        videoRecProc.command = cmd;
        videoRecProc.running = true;
    }

    function startScreenRecording() {
        if (recordingMode !== "none" || videoFinalizing || videoRecProc.running || videoPrepareProc.running || cameraPrepareProc.running) {
            return;
        }

        const ts = timestampString();
        _videoTempDir = "/tmp/reticle-rec-" + ts;
        _videoFinalName = "screen_" + ts + ".mp4";
        _videoFinalPath = videoDir + "/" + _videoFinalName;
        _videoOutputName = _resolveVideoOutputName();
        _videoSegmentIndex = 0;
        _videoAccumulatedMs = 0;
        _videoAnchorMs = Date.now();
        _videoStopAction = "";
        _videoPendingResume = false;
        _videoStopDuringPrepare = false;

        videoElapsedSec = 0;
        videoPaused = false;
        recordingMode = "screen";

        videoPrepareProc.running = false;
        videoPrepareProc.command = ["mkdir", "-p", _videoTempDir, videoDir];
        videoPrepareProc.running = true;
    }

    function toggleScreenPause() {
        if (!screenRecording || videoFinalizing) {
            return;
        }

        if (!videoPaused) {
            // Pause: freeze timer and send clean SIGINT to finalize current segment
            if (_videoAnchorMs > 0) {
                _videoAccumulatedMs += Math.max(0, Date.now() - _videoAnchorMs);
                _videoAnchorMs = 0;
            }
            videoElapsedSec = Math.floor(_videoAccumulatedMs / 1000);
            videoPaused = true;
            _videoPendingResume = false;

            if (videoRecProc.running) {
                _videoStopAction = "pause";
                const pid = videoRecProc.processId;
                if (pid > 0) {
                    videoSignalProc.running = false;
                    videoSignalProc.command = ["kill", "-INT", String(pid)];
                    videoSignalProc.running = true;
                    videoKillFallbackTimer.restart();
                } else {
                    videoRecProc.running = false;
                }
            }
        } else {
            // Resume: spawn next segment (or queue resume if pause SIGINT is still finishing)
            videoPaused = false;
            if (videoRecProc.running) {
                _videoPendingResume = true;
            } else if (!videoPrepareProc.running) {
                _spawnNextVideoSegment();
            }
        }
    }

    function stopScreenRecording() {
        if (!screenRecording || videoFinalizing) {
            return;
        }

        videoFinalizing = true;
        _videoPendingResume = false;

        if (!videoPaused && _videoAnchorMs > 0) {
            _videoAccumulatedMs += Math.max(0, Date.now() - _videoAnchorMs);
            _videoAnchorMs = 0;
        }

        if (videoPrepareProc.running) {
            _videoStopDuringPrepare = true;
            videoPrepareProc.running = false;
            _resetScreenState();
            return;
        }

        if (videoRecProc.running) {
            _videoStopAction = "stop";
            const pid = videoRecProc.processId;
            if (pid > 0) {
                videoSignalProc.running = false;
                videoSignalProc.command = ["kill", "-INT", String(pid)];
                videoSignalProc.running = true;
                videoKillFallbackTimer.restart();
            } else {
                videoRecProc.running = false;
            }
        } else {
            _finalizeVideoRecording();
        }
    }

    function _resetScreenState() {
        if (recordingMode === "screen") {
            recordingMode = "none";
        }
        videoPaused = false;
        videoFinalizing = false;
        videoElapsedSec = 0;
        _videoAccumulatedMs = 0;
        _videoAnchorMs = 0;
        _videoStopAction = "";
        _videoPendingResume = false;
        _videoStopDuringPrepare = false;
    }

    function _finalizeVideoRecording() {
        const tempDir = _videoTempDir;
        const finalPath = _videoFinalPath;
        const outDir = videoDir;

        if (recordingMode === "screen") {
            recordingMode = "none";
        }
        videoPaused = false;
        videoElapsedSec = 0;
        _videoAccumulatedMs = 0;
        _videoAnchorMs = 0;
        _videoStopAction = "";
        _videoPendingResume = false;

        if (!tempDir || tempDir.length === 0 || !finalPath || finalPath.length === 0) {
            videoFinalizing = false;
            return;
        }

        videoFinalizeProc.running = false;
        videoFinalizeProc.command = ["sh", "-c", _videoFinalizeScript, "_", tempDir, finalPath, outDir];
        videoFinalizeProc.running = true;
    }

    // =========================================================================
    // CAMERA LIFECYCLE, PREVIEW ATTACHMENT & CAMERA VIDEO RECORDING
    // (QtMultimedia CaptureSession + Camera + AudioInput + MediaRecorder)
    // =========================================================================
    function syncDefaultCamera() {
        if (!hasCamera) {
            selectedCameraIndex = 0;
            return;
        }
        const defDev = mediaDevices.defaultVideoInput;
        if (defDev && defDev.id) {
            for (let i = 0; i < cameras.length; ++i) {
                if (cameras[i] && cameras[i].id === defDev.id) {
                    selectedCameraIndex = i;
                    return;
                }
            }
        }
        selectedCameraIndex = 0;
    }

    function selectCamera(index) {
        if (cameraRecording || !hasCamera) {
            return;
        }
        const clamped = Math.max(0, Math.min(cameraCount - 1, Math.floor(Number(index) || 0)));
        selectedCameraIndex = clamped;
    }

    function attachCameraPreview(videoOut) {
        if (!videoOut) {
            return;
        }
        if (!_cameraInitialized) {
            _cameraInitialized = true;
            syncDefaultCamera();
        }
        const next = [];
        for (let i = 0; i < _previewOutputs.length; ++i) {
            if (_previewOutputs[i] && _previewOutputs[i] !== videoOut) {
                next.push(_previewOutputs[i]);
            }
        }
        next.push(videoOut);
        _previewOutputs = next;
        camSession.videoOutput = videoOut;
    }

    function detachCameraPreview(videoOut) {
        const next = [];
        for (let i = 0; i < _previewOutputs.length; ++i) {
            if (_previewOutputs[i] && _previewOutputs[i] !== videoOut) {
                next.push(_previewOutputs[i]);
            }
        }
        _previewOutputs = next;
        camSession.videoOutput = next.length > 0 ? next[next.length - 1] : null;
    }

    function _configureCameraMediaFormat() {
        // Prefer MP4 + H.264 + AAC; gracefully fall back if backend lacks an encoder
        camRecorder.mediaFormat.fileFormat = MediaFormat.MPEG4;
        camRecorder.mediaFormat.videoCodec = MediaFormat.VideoCodec.H264;
        camRecorder.mediaFormat.audioCodec = MediaFormat.AudioCodec.AAC;
        if (camRecorder.mediaFormat.isSupported(MediaFormat.Encode)) {
            return;
        }

        camRecorder.mediaFormat.fileFormat = MediaFormat.MPEG4;
        camRecorder.mediaFormat.videoCodec = MediaFormat.VideoCodec.Unspecified;
        camRecorder.mediaFormat.audioCodec = MediaFormat.AudioCodec.Unspecified;
        if (camRecorder.mediaFormat.isSupported(MediaFormat.Encode)) {
            return;
        }

        camRecorder.mediaFormat.fileFormat = MediaFormat.UnspecifiedFormat;
        camRecorder.mediaFormat.videoCodec = MediaFormat.VideoCodec.Unspecified;
        camRecorder.mediaFormat.audioCodec = MediaFormat.AudioCodec.Unspecified;
    }

    function _beginCameraMediaRecorder() {
        if (recordingMode !== "camera" || !hasCamera) {
            _resetCameraState();
            return;
        }

        // Attach default microphone strictly for the duration of camera recording
        const hasAudioIn = mediaDevices.audioInputs && mediaDevices.audioInputs.length > 0;
        camSession.audioInput = hasAudioIn ? camAudioInput : null;

        _configureCameraMediaFormat();
        camRecorder.outputLocation = ShellState.toFileUrl(_cameraFinalPath);

        if (!camDevice.active) {
            camDevice.active = true;
        }

        _videoAnchorMs = Date.now();
        camRecorder.record();
    }

    function startCameraRecording() {
        if (recordingMode !== "none" || videoFinalizing || !hasCamera || videoPrepareProc.running || cameraPrepareProc.running) {
            return;
        }
        if (!_cameraInitialized) {
            _cameraInitialized = true;
            syncDefaultCamera();
        }

        const ts = timestampString();
        _cameraFinalName = "camera_" + ts + ".mp4";
        _cameraFinalPath = videoDir + "/" + _cameraFinalName;
        _cameraStopping = false;
        _cameraHadError = false;
        _cameraStopDuringPrepare = false;

        _videoAccumulatedMs = 0;
        _videoAnchorMs = Date.now();
        videoElapsedSec = 0;
        videoPaused = false;
        recordingMode = "camera";

        cameraPrepareProc.running = false;
        cameraPrepareProc.command = ["mkdir", "-p", videoDir];
        cameraPrepareProc.running = true;
    }

    function toggleCameraPause() {
        if (!cameraRecording || videoFinalizing) {
            return;
        }

        if (!videoPaused) {
            if (_videoAnchorMs > 0) {
                _videoAccumulatedMs += Math.max(0, Date.now() - _videoAnchorMs);
                _videoAnchorMs = 0;
            }
            videoElapsedSec = Math.floor(_videoAccumulatedMs / 1000);
            videoPaused = true;
            if (camRecorder.recorderState === MediaRecorder.RecordingState) {
                camRecorder.pause();
            }
        } else {
            videoPaused = false;
            _videoAnchorMs = Date.now();
            if (camRecorder.recorderState === MediaRecorder.PausedState) {
                camRecorder.record();
            }
        }
    }

    function stopCameraRecording() {
        if (!cameraRecording || videoFinalizing) {
            return;
        }

        videoFinalizing = true;
        if (!videoPaused && _videoAnchorMs > 0) {
            _videoAccumulatedMs += Math.max(0, Date.now() - _videoAnchorMs);
            _videoAnchorMs = 0;
        }

        if (cameraPrepareProc.running) {
            _cameraStopDuringPrepare = true;
            cameraPrepareProc.running = false;
            _resetCameraState();
            return;
        }

        if (camRecorder.recorderState !== MediaRecorder.StoppedState) {
            _cameraStopping = true;
            camRecorder.stop();
            cameraStopFallbackTimer.restart();
        } else {
            _completeCameraStop();
        }
    }

    function _resetCameraState() {
        cameraStopFallbackTimer.stop();
        camSession.audioInput = null;
        if (recordingMode === "camera") {
            recordingMode = "none";
        }
        videoPaused = false;
        videoFinalizing = false;
        videoElapsedSec = 0;
        _videoAccumulatedMs = 0;
        _videoAnchorMs = 0;
        _cameraStopping = false;
        _cameraHadError = false;
        _cameraStopDuringPrepare = false;
        _cameraFinalPath = "";
        _cameraFinalName = "";
    }

    function _completeCameraStop() {
        cameraStopFallbackTimer.stop();
        camSession.audioInput = null;

        let savedName = _cameraFinalName;
        const actualStr = String(camRecorder.actualLocation || "");
        if (actualStr.length > 0) {
            const slash = actualStr.lastIndexOf("/");
            if (slash >= 0 && slash + 1 < actualStr.length) {
                savedName = decodeURIComponent(actualStr.slice(slash + 1));
            }
        }

        const hadError = _cameraHadError;
        if (recordingMode === "camera") {
            recordingMode = "none";
        }
        videoPaused = false;
        videoFinalizing = false;
        videoElapsedSec = 0;
        _videoAccumulatedMs = 0;
        _videoAnchorMs = 0;
        _cameraStopping = false;
        _cameraHadError = false;
        _cameraStopDuringPrepare = false;
        _cameraFinalPath = "";
        _cameraFinalName = "";

        if (!hadError && savedName.length > 0) {
            sendNotification("Camera Recording Saved", savedName);
        }
    }

    function _executePhotoCapture() {
        if (!canSnapPhoto) {
            return;
        }
        const target = buildPhotoTarget();
        _lastPhotoFileName = target.fileName;
        cameraShutterFlash();
        camImageCapture.captureToFile(target.path);
    }

    function capturePhoto() {
        if (!canSnapPhoto) {
            return;
        }
        if (photoDirReady) {
            _executePhotoCapture();
        } else {
            _pendingPhotoCapture = true;
            ensurePhotoDir();
        }
    }

    // Generic mode-aware wrappers (for backwards compatibility)
    function startVideoRecording() {
        startScreenRecording();
    }

    function toggleVideoPause() {
        if (recordingMode === "camera") {
            toggleCameraPause();
        } else if (recordingMode === "screen") {
            toggleScreenPause();
        }
    }

    function stopVideoRecording() {
        if (recordingMode === "camera") {
            stopCameraRecording();
        } else if (recordingMode === "screen") {
            stopScreenRecording();
        }
    }

    onCameraActiveChanged: {
        if (!cameraActive) {
            camDevice.stop();
        }
    }

    function _checkCameraIslandClosed() {
        if (cameraRecording && !ShellState.isActive("videorec")) {
            stopCameraRecording();
        }
    }

    // =========================================================================
    // PHOTO CAPTURE HELPERS
    // =========================================================================
    function ensurePhotoDir() {
        if (photoDirReady) {
            photoDirEnsured();
            return;
        }
        if (photoDirProc.running) {
            return;
        }
        photoDirProc.command = ["mkdir", "-p", photoDir];
        photoDirProc.running = true;
    }

    function buildPhotoTarget() {
        const fileName = "photo_" + timestampString() + ".jpg";
        return {
            path: photoDir + "/" + fileName,
            fileName: fileName
        };
    }

    function notifyPhotoSaved(fileName) {
        sendNotification("Photo Saved", fileName || "photo.jpg");
    }

    // =========================================================================
    // STAGING AUTO-DISMISS & ISLAND CLOSE COORDINATION WITH ShellState
    // =========================================================================
    Connections {
        target: ShellState
        function onStagedExtendedIdChanged() {
            if (ShellState.stagedExtendedId !== "voicerec"
                && service.voiceStaged
                && !service.voiceRecording) {
                service.dismissVoiceStaging();
            }
        }
        function onDockedIdsChanged() {
            if (service.cameraRecording) {
                Qt.callLater(service._checkCameraIslandClosed);
            }
        }
        function onDetachedIdsChanged() {
            if (service.cameraRecording) {
                Qt.callLater(service._checkCameraIslandClosed);
            }
        }
    }

    // =========================================================================
    // QT MULTIMEDIA CAMERA CAPTURE SESSION (STRICT LIFECYCLE SAFETY)
    // =========================================================================
    MediaDevices {
        id: mediaDevices
        onVideoInputsChanged: {
            if (service.selectedCameraIndex >= mediaDevices.videoInputs.length) {
                service.syncDefaultCamera();
            }
        }
    }

    Camera {
        id: camDevice
        cameraDevice: service.activeCameraDevice
        active: service.cameraActive
    }

    AudioInput {
        id: camAudioInput
        device: mediaDevices.defaultAudioInput
    }

    ImageCapture {
        id: camImageCapture
        onImageSaved: (requestId, filePath) => {
            const idx = filePath.lastIndexOf("/");
            const savedName = idx >= 0 ? filePath.slice(idx + 1) : (service._lastPhotoFileName || filePath);
            service.notifyPhotoSaved(savedName);
        }
        onErrorOccurred: (requestId, error, message) => {
            console.warn("[Reticle:Recording] Photo capture error:", message);
        }
    }

    MediaRecorder {
        id: camRecorder
        quality: MediaRecorder.HighQuality

        onRecorderStateChanged: state => {
            if (state === MediaRecorder.StoppedState && service.recordingMode === "camera") {
                service._completeCameraStop();
            }
        }

        onErrorOccurred: (error, errorString) => {
            console.warn("[Reticle:Recording] Camera MediaRecorder error:", error, errorString);
            service._cameraHadError = true;
            if (camRecorder.recorderState === MediaRecorder.StoppedState && service.recordingMode === "camera") {
                service._completeCameraStop();
            }
        }
    }

    CaptureSession {
        id: camSession
        camera: camDevice
        audioInput: null
        imageCapture: camImageCapture
        recorder: camRecorder
        videoOutput: null
    }

    // =========================================================================
    // ELAPSED TIMER (ZERO IDLE CPU — STRICTLY ACTIVE WHILE RECORDING)
    // =========================================================================
    function _tick() {
        const now = Date.now();
        if (voiceRecording && _voiceAnchorMs > 0) {
            const nextVoice = Math.floor(Math.max(0, now - _voiceAnchorMs) / 1000);
            if (nextVoice !== voiceElapsedSec) {
                voiceElapsedSec = nextVoice;
            }
        }
        if (videoRecording && !videoPaused && _videoAnchorMs > 0) {
            const totalMs = _videoAccumulatedMs + Math.max(0, now - _videoAnchorMs);
            const nextVideo = Math.floor(totalMs / 1000);
            if (nextVideo !== videoElapsedSec) {
                videoElapsedSec = nextVideo;
            }
        }
    }

    Timer {
        id: tickTimer
        interval: 250
        repeat: true
        running: service.voiceRecording || (service.videoRecording && !service.videoPaused)
        onTriggered: service._tick()
    }

    // Safety fallback timers in case ffmpeg / wf-recorder ignores SIGINT
    Timer {
        id: voiceKillFallbackTimer
        interval: 3500
        repeat: false
        onTriggered: {
            if (voiceProc.running) {
                voiceProc.running = false;
            }
        }
    }

    Timer {
        id: videoKillFallbackTimer
        interval: 4000
        repeat: false
        onTriggered: {
            if (videoRecProc.running) {
                videoRecProc.running = false;
            }
        }
    }

    Timer {
        id: cameraStopFallbackTimer
        interval: 4000
        repeat: false
        onTriggered: {
            if (service.recordingMode === "camera") {
                service._completeCameraStop();
            }
        }
    }

    // =========================================================================
    // CHILD PROCESSES (CLEANED UP IN Component.onDestruction)
    // =========================================================================
    Process {
        id: voicePrepareProc
        onExited: (exitCode, exitStatus) => {
            if (!service.voiceRecording) {
                return;
            }
            if (exitCode !== 0) {
                console.warn("[Reticle:Recording] Failed to create voice directory:", service.voiceDir);
                service.stopVoiceRecording();
                return;
            }

            voiceProc.running = false;
            voiceProc.command = [
                "ffmpeg", "-y",
                "-f", "pulse",
                "-i", "default",
                "-c:a", "libmp3lame",
                "-q:a", "2",
                service._voicePendingPath
            ];
            voiceProc.running = true;

            spectrumProc.running = false;
            spectrumProc.command = ["python3", "-u", "-c", service._spectrumPythonScript];
            spectrumProc.running = true;
        }
    }

    Process {
        id: voiceProc
        onExited: (exitCode, exitStatus) => {
            voiceKillFallbackTimer.stop();
            spectrumProc.running = false;

            const savedName = service._voiceActiveName;
            const wasStopping = service._voiceStopping;
            service._voiceStopping = false;
            service._voiceActiveName = "";
            service._voicePendingName = "";
            service._voicePendingPath = "";

            if (wasStopping) {
                if (savedName.length > 0) {
                    service.sendNotification("Voice Recording Saved", savedName);
                }
            } else if (service.voiceRecording) {
                // Unexpected early exit from ffmpeg
                console.warn("[Reticle:Recording] Voice ffmpeg exited unexpectedly:", exitCode);
                service.voiceRecording = false;
                service.voiceStaged = false;
                service.voiceElapsedSec = 0;
                service._voiceAnchorMs = 0;
                service.voiceSpectrum = service.zeroSpectrum();
                ShellState.closeIsland("voicerec");
            }
        }
    }

    Process {
        id: spectrumProc
        stdout: SplitParser {
            onRead: line => service._parseSpectrumLine(line)
        }
        onExited: (exitCode, exitStatus) => {
            if (!service.voiceRecording) {
                service.voiceSpectrum = service.zeroSpectrum();
            }
        }
    }

    Process {
        id: voiceSignalProc
    }

    Process {
        id: videoPrepareProc
        onExited: (exitCode, exitStatus) => {
            if (service._videoStopDuringPrepare || !service.screenRecording) {
                service._resetScreenState();
                return;
            }
            if (exitCode !== 0) {
                console.warn("[Reticle:Recording] Failed to prepare video directories");
                service._resetScreenState();
                return;
            }
            if (!service.videoPaused) {
                service._spawnNextVideoSegment();
            }
        }
    }

    Process {
        id: cameraPrepareProc
        onExited: (exitCode, exitStatus) => {
            if (service._cameraStopDuringPrepare || !service.cameraRecording) {
                service._resetCameraState();
                return;
            }
            if (exitCode !== 0) {
                console.warn("[Reticle:Recording] Failed to prepare camera recording directory");
                service._resetCameraState();
                return;
            }
            service._beginCameraMediaRecorder();
        }
    }

    Process {
        id: videoRecProc
        onExited: (exitCode, exitStatus) => {
            videoKillFallbackTimer.stop();
            const action = service._videoStopAction;
            service._videoStopAction = "";

            if (action === "stop") {
                service._finalizeVideoRecording();
                return;
            }

            if (action === "pause") {
                if (service._videoPendingResume && service.screenRecording && !service.videoPaused && !service.videoFinalizing) {
                    service._videoPendingResume = false;
                    service._spawnNextVideoSegment();
                }
                return;
            }

            // Unexpected exit while actively recording
            if (service.screenRecording && !service.videoPaused && !service.videoFinalizing) {
                console.warn("[Reticle:Recording] wf-recorder exited unexpectedly:", exitCode);
                service.videoFinalizing = true;
                service._finalizeVideoRecording();
            }
        }
    }

    Process {
        id: videoSignalProc
    }

    Process {
        id: videoFinalizeProc
        onExited: (exitCode, exitStatus) => {
            const savedName = service._videoFinalName;
            service._videoTempDir = "";
            service._videoFinalPath = "";
            service._videoFinalName = "";
            service._videoOutputName = "";
            service._videoSegmentIndex = 0;
            service.videoFinalizing = false;

            if (exitCode === 0 && savedName.length > 0) {
                service.sendNotification("Screen Recording Saved", savedName);
            } else if (exitCode !== 0) {
                console.warn("[Reticle:Recording] Video finalization failed with exit code:", exitCode);
            }
        }
    }

    Process {
        id: photoDirProc
        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0) {
                service.photoDirReady = true;
                service.photoDirEnsured();
                if (service._pendingPhotoCapture) {
                    service._pendingPhotoCapture = false;
                    service._executePhotoCapture();
                }
            } else {
                service._pendingPhotoCapture = false;
                console.warn("[Reticle:Recording] Failed to create photo directory:", service.photoDir);
            }
        }
    }

    Process {
        id: notifyProc
    }

    Component.onDestruction: {
        tickTimer.stop();
        voiceKillFallbackTimer.stop();
        videoKillFallbackTimer.stop();
        cameraStopFallbackTimer.stop();

        if (camRecorder.recorderState !== MediaRecorder.StoppedState) {
            camRecorder.stop();
        }
        camDevice.stop();
        camDevice.active = false;
        camSession.audioInput = null;
        camSession.videoOutput = null;

        spectrumProc.running = false;
        voicePrepareProc.running = false;
        voiceProc.running = false;
        voiceSignalProc.running = false;

        videoPrepareProc.running = false;
        cameraPrepareProc.running = false;
        videoRecProc.running = false;
        videoSignalProc.running = false;
        videoFinalizeProc.running = false;

        photoDirProc.running = false;
        notifyProc.running = false;
    }
}
