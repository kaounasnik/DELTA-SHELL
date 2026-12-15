pragma Singleton

import QtQuick
import QtMultimedia
import Quickshell
import Quickshell.Io

Singleton {
    id: gameAudio

    // Persisted audio mute state & per-game high scores (~/.local/state/reticle/games.json)
    property bool muted: false
    property var highScores: ({})
    property int scoresRevision: 0

    // Lazy SFX initialization state (strictly zero RAM/PipeWire streams until first game opens)
    property bool _audioRequested: false
    property bool _sfxFilesReady: false
    property bool _hydrated: false
    property string _queuedClip: ""
    property var _bank: null

    readonly property bool ready: _audioRequested && _sfxFilesReady && _bank !== null

    readonly property string stateFilePath: Quickshell.statePath("games.json")
    readonly property string sfxCacheDir: {
        const home = Quickshell.env("HOME") || "";
        return home + "/.cache/reticle/sfx";
    }
    readonly property string generatorScriptPath: {
        const raw = Qt.resolvedUrl("../scripts/gen_game_sfx.py").toString();
        return raw.indexOf("file://") === 0 ? decodeURIComponent(raw.slice(7)) : raw;
    }

    // Reactive convenience bindings for islands
    readonly property int dinoHighScore: {
        const _rev = scoresRevision;
        return Math.max(0, Math.floor(Number(highScores["dino"]) || 0));
    }
    readonly property int pacmanHighScore: {
        const _rev = scoresRevision;
        return Math.max(0, Math.floor(Number(highScores["pacman"]) || 0));
    }
    readonly property int tetrisHighScore: {
        const _rev = scoresRevision;
        return Math.max(0, Math.floor(Number(highScores["tetris"]) || 0));
    }

    function _toFileUrl(filePath) {
        if (!filePath || filePath.length === 0) {
            return "";
        }
        if (filePath.indexOf("file://") === 0) {
            return filePath;
        }
        const parts = filePath.split("/");
        for (let i = 0; i < parts.length; ++i) {
            parts[i] = encodeURIComponent(parts[i]);
        }
        return "file://" + parts.join("/");
    }

    function sfxUrl(clipName) {
        return _toFileUrl(sfxCacheDir + "/" + clipName + ".wav");
    }

    function _materializeBank() {
        if (_bank !== null || !_audioRequested || !_sfxFilesReady) {
            return;
        }
        const obj = sfxBankComponent.createObject(gameAudio);
        if (obj) {
            _bank = obj;
            if (_queuedClip.length > 0 && !muted) {
                const pending = _queuedClip;
                _queuedClip = "";
                _bank.trigger(pending);
            }
        }
    }

    function ensureLoaded(forceVerify) {
        if (!_audioRequested) {
            _audioRequested = true;
        }
        if (_sfxFilesReady && !forceVerify) {
            _materializeBank();
            return;
        }
        if (forceVerify) {
            _sfxFilesReady = false;
            if (_bank) {
                _bank.stopAll();
                _bank.destroy();
                _bank = null;
            }
        }
        if (!genProc.running) {
            // gen_game_sfx.py checks every individual .wav file (not just directory existence)
            // and generates any missing or truncated clips incrementally.
            genProc.command = ["python3", generatorScriptPath];
            genProc.running = true;
        }
    }

    function play(clipName) {
        const name = String(clipName || "").trim();
        if (name.length === 0 || muted) {
            return;
        }
        if (!_bank) {
            _queuedClip = name;
            ensureLoaded(false);
            return;
        }
        if (_bank.hasClipError(name)) {
            _queuedClip = name;
            ensureLoaded(true);
            return;
        }
        _bank.trigger(name);
    }

    function stopAll() {
        if (_bank) {
            _bank.stopAll();
        }
    }

    function toggleMute() {
        muted = !muted;
        if (muted) {
            stopAll();
        }
        _persist();
        return muted;
    }

    function setMuted(val) {
        const next = !!val;
        if (muted === next) {
            return;
        }
        muted = next;
        if (muted) {
            stopAll();
        }
        _persist();
    }

    function getHighScore(gameId) {
        const key = String(gameId || "").trim();
        if (key.length === 0 || !highScores) {
            return 0;
        }
        const v = Number(highScores[key]);
        return isFinite(v) && v > 0 ? Math.floor(v) : 0;
    }

    function recordScore(gameId, score) {
        const key = String(gameId || "").trim();
        const val = Math.floor(Number(score) || 0);
        if (key.length === 0 || val <= 0) {
            return false;
        }
        const prev = getHighScore(key);
        if (val <= prev) {
            return false;
        }
        const next = Object.assign({}, highScores);
        next[key] = val;
        highScores = next;
        scoresRevision += 1;
        _persist();
        return true;
    }

    function _persist() {
        if (!_hydrated) {
            return;
        }
        const payload = {
            muted: muted,
            highScores: highScores
        };
        storeFile.setText(JSON.stringify(payload, null, 2));
    }

    // Lazily instantiated SoundEffect bank — stays unloaded (0 PipeWire streams) until first game opens
    Component {
        id: sfxBankComponent

        QtObject {
            id: bank

            readonly property SoundEffect dino_jump: SoundEffect {
                source: gameAudio.sfxUrl("dino_jump")
                volume: 0.72
                muted: gameAudio.muted
            }
            readonly property SoundEffect dino_score: SoundEffect {
                source: gameAudio.sfxUrl("dino_score")
                volume: 0.72
                muted: gameAudio.muted
            }
            readonly property SoundEffect dino_hit: SoundEffect {
                source: gameAudio.sfxUrl("dino_hit")
                volume: 0.78
                muted: gameAudio.muted
            }
            readonly property SoundEffect pac_start: SoundEffect {
                source: gameAudio.sfxUrl("pac_start")
                volume: 0.68
                muted: gameAudio.muted
            }
            readonly property SoundEffect pac_waka1: SoundEffect {
                source: gameAudio.sfxUrl("pac_waka1")
                volume: 0.56
                muted: gameAudio.muted
            }
            readonly property SoundEffect pac_waka2: SoundEffect {
                source: gameAudio.sfxUrl("pac_waka2")
                volume: 0.56
                muted: gameAudio.muted
            }
            readonly property SoundEffect pac_power: SoundEffect {
                source: gameAudio.sfxUrl("pac_power")
                volume: 0.64
                muted: gameAudio.muted
            }
            readonly property SoundEffect pac_eat_ghost: SoundEffect {
                source: gameAudio.sfxUrl("pac_eat_ghost")
                volume: 0.72
                muted: gameAudio.muted
            }
            readonly property SoundEffect pac_fruit: SoundEffect {
                source: gameAudio.sfxUrl("pac_fruit")
                volume: 0.70
                muted: gameAudio.muted
            }
            readonly property SoundEffect pac_death: SoundEffect {
                source: gameAudio.sfxUrl("pac_death")
                volume: 0.74
                muted: gameAudio.muted
            }
            readonly property SoundEffect pac_level: SoundEffect {
                source: gameAudio.sfxUrl("pac_level")
                volume: 0.72
                muted: gameAudio.muted
            }
            readonly property SoundEffect tetris_move: SoundEffect {
                source: gameAudio.sfxUrl("tetris_move")
                volume: 0.44
                muted: gameAudio.muted
            }
            readonly property SoundEffect tetris_rotate: SoundEffect {
                source: gameAudio.sfxUrl("tetris_rotate")
                volume: 0.56
                muted: gameAudio.muted
            }
            readonly property SoundEffect tetris_lock: SoundEffect {
                source: gameAudio.sfxUrl("tetris_lock")
                volume: 0.66
                muted: gameAudio.muted
            }
            readonly property SoundEffect tetris_harddrop: SoundEffect {
                source: gameAudio.sfxUrl("tetris_harddrop")
                volume: 0.72
                muted: gameAudio.muted
            }
            readonly property SoundEffect tetris_hold: SoundEffect {
                source: gameAudio.sfxUrl("tetris_hold")
                volume: 0.58
                muted: gameAudio.muted
            }
            readonly property SoundEffect tetris_clear: SoundEffect {
                source: gameAudio.sfxUrl("tetris_clear")
                volume: 0.70
                muted: gameAudio.muted
            }
            readonly property SoundEffect tetris_tetris: SoundEffect {
                source: gameAudio.sfxUrl("tetris_tetris")
                volume: 0.76
                muted: gameAudio.muted
            }
            readonly property SoundEffect tetris_levelup: SoundEffect {
                source: gameAudio.sfxUrl("tetris_levelup")
                volume: 0.72
                muted: gameAudio.muted
            }
            readonly property SoundEffect tetris_gameover: SoundEffect {
                source: gameAudio.sfxUrl("tetris_gameover")
                volume: 0.74
                muted: gameAudio.muted
            }

            readonly property var map: ({
                dino_jump: dino_jump,
                dino_score: dino_score,
                dino_hit: dino_hit,
                pac_start: pac_start,
                pac_waka1: pac_waka1,
                pac_waka2: pac_waka2,
                pac_power: pac_power,
                pac_eat_ghost: pac_eat_ghost,
                pac_fruit: pac_fruit,
                pac_death: pac_death,
                pac_level: pac_level,
                tetris_move: tetris_move,
                tetris_rotate: tetris_rotate,
                tetris_lock: tetris_lock,
                tetris_harddrop: tetris_harddrop,
                tetris_hold: tetris_hold,
                tetris_clear: tetris_clear,
                tetris_tetris: tetris_tetris,
                tetris_levelup: tetris_levelup,
                tetris_gameover: tetris_gameover
            })

            function hasClipError(name) {
                const eff = map[name];
                return eff !== undefined && eff !== null && eff.status === SoundEffect.Error;
            }

            function trigger(name) {
                const eff = map[name];
                if (!eff) {
                    return;
                }
                if (eff.playing) {
                    eff.stop();
                }
                eff.play();
            }

            function stopAll() {
                const keys = Object.keys(map);
                for (let i = 0; i < keys.length; ++i) {
                    const eff = map[keys[i]];
                    if (eff && eff.playing) {
                        eff.stop();
                    }
                }
            }
        }
    }

    Process {
        id: genProc

        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0) {
                gameAudio._sfxFilesReady = true;
                gameAudio._materializeBank();
            } else {
                console.warn("[Reticle:Games] gen_game_sfx.py exited with code:", exitCode);
            }
        }
    }

    FileView {
        id: storeFile
        path: gameAudio.stateFilePath
        atomicWrites: true
        blockLoading: false
        watchChanges: false

        onLoaded: {
            const rawText = String(storeFile.text() || "").trim();
            let nextMuted = false;
            let nextScores = ({});

            if (rawText.length > 0) {
                try {
                    const data = JSON.parse(rawText);
                    if (data && typeof data === "object") {
                        nextMuted = data.muted === true;
                        if (data.highScores && typeof data.highScores === "object") {
                            const keys = Object.keys(data.highScores);
                            for (let i = 0; i < keys.length; ++i) {
                                const k = String(keys[i]);
                                const v = Math.floor(Number(data.highScores[k]) || 0);
                                if (v > 0) {
                                    nextScores[k] = v;
                                }
                            }
                        }
                    }
                } catch (e) {
                    console.warn("[Reticle:Games] Failed to parse games.json:", e);
                }
            }

            gameAudio.muted = nextMuted;
            gameAudio.highScores = nextScores;
            gameAudio.scoresRevision += 1;
            gameAudio._hydrated = true;
        }

        onLoadFailed: error => {
            if (error !== FileViewError.FileNotFound) {
                console.warn("[Reticle:Games] games.json load error:", FileViewError.toString(error));
            }
            gameAudio.muted = false;
            gameAudio.highScores = ({});
            gameAudio.scoresRevision += 1;
            gameAudio._hydrated = true;
        }
    }

    Component.onDestruction: {
        genProc.running = false;
        if (_bank) {
            _bank.stopAll();
            _bank.destroy();
            _bank = null;
        }
    }
}
