pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import "../core"

Singleton {
    id: media

    readonly property color spotifyGreen: "#1DB954"

    // =========================================================================
    // DEMAND-DRIVEN MOUNT / STAGE TRACKING
    // =========================================================================
    readonly property bool mediaMounted: ShellState.isLive("media")

    readonly property bool mediaExpanded: (ShellState.expandedId === "media")
        || (ShellState.detachedIds.indexOf("media") !== -1
            && ShellState.detachedMap["media"] === "expanded")
        || ShellState.isHostedExpanded("media")

    // =========================================================================
    // 1. MULTI-PLAYER TRACKING & SOURCE SELECTION
    // =========================================================================
    property string selectedPlayerId: ""

    readonly property var players: {
        const raw = (Mpris.players && Mpris.players.values) ? Mpris.players.values : [];
        const list = [];
        for (let i = 0; i < raw.length; ++i) {
            const p = raw[i];
            if (!p) {
                continue;
            }
            // Touch reactive player fields so dependents refresh on metadata/state updates
            const _state = p.playbackState;
            const _playing = p.isPlaying;
            const _ident = p.identity;
            const _title = p.trackTitle;
            list.push(p);
        }
        return list;
    }

    readonly property var activePlayer: {
        const list = players;
        if (!list || list.length === 0) {
            return null;
        }
        if (selectedPlayerId.length > 0) {
            for (let i = 0; i < list.length; ++i) {
                if (playerKey(list[i]) === selectedPlayerId) {
                    return list[i];
                }
            }
        }
        // Auto-select: prefer currently playing player, then first player with track metadata, else first available
        for (let i = 0; i < list.length; ++i) {
            if (isPlayerPlaying(list[i])) {
                return list[i];
            }
        }
        for (let i = 0; i < list.length; ++i) {
            const t = String(list[i].trackTitle || "").trim();
            if (t.length > 0) {
                return list[i];
            }
        }
        return list[0];
    }

    readonly property bool hasPlayer: activePlayer !== null && activePlayer !== undefined
    readonly property string playerName: hasPlayer ? displayNameFor(activePlayer) : ""
    readonly property bool isSpotify: hasPlayer && isPlayerSpotify(activePlayer)
    readonly property bool isPlaying: hasPlayer && isPlayerPlaying(activePlayer)

    readonly property string title: {
        if (!hasPlayer) {
            return "";
        }
        return String(activePlayer.trackTitle || "").trim();
    }

    readonly property string artist: {
        if (!hasPlayer) {
            return "";
        }
        const direct = activePlayer.trackArtist;
        if (typeof direct === "string" && direct.trim().length > 0) {
            return direct.trim();
        }
        if (Array.isArray(direct) && direct.length > 0) {
            return direct.map(x => String(x || "").trim()).filter(x => x.length > 0).join(", ");
        }
        const meta = activePlayer.metadata;
        if (meta && meta["xesam:artist"] !== undefined && meta["xesam:artist"] !== null) {
            const rawArtist = meta["xesam:artist"];
            if (Array.isArray(rawArtist)) {
                return rawArtist.map(x => String(x || "").trim()).filter(x => x.length > 0).join(", ");
            }
            return String(rawArtist).trim();
        }
        return "";
    }

    readonly property string album: {
        if (!hasPlayer) {
            return "";
        }
        return String(activePlayer.trackAlbum || "").trim();
    }

    readonly property string artUrl: {
        if (!hasPlayer) {
            return "";
        }
        const raw = String(activePlayer.trackArtUrl || "").trim();
        if (raw.length === 0) {
            return "";
        }
        if (raw.indexOf("/") === 0) {
            return "file://" + raw;
        }
        return raw;
    }

    readonly property real length: {
        if (!hasPlayer) {
            return 0.0;
        }
        const l = Number(activePlayer.length);
        return (isNaN(l) || l <= 0) ? 0.0 : l;
    }

    property real position: 0.0
    property real _anchorPosition: 0.0
    property double _anchorTimeMs: 0

    readonly property bool canSeek: hasPlayer && activePlayer.canSeek === true && length > 0.0
    readonly property bool canGoNext: hasPlayer && activePlayer.canGoNext === true
    readonly property bool canGoPrevious: hasPlayer && activePlayer.canGoPrevious === true
    readonly property bool canPlayPause: hasPlayer
        && (activePlayer.canTogglePlaying === true
            || activePlayer.canPlay === true
            || activePlayer.canPause === true
            || activePlayer.canControl === true)

    readonly property string trackKey: hasPlayer && title.length > 0
        ? (artist.toLowerCase() + "|" + title.toLowerCase())
        : ""

    // =========================================================================
    // 2. DYNAMIC COVER-ART COLOR EXTRACTION
    // =========================================================================
    property string _extractedArtUrl: ""
    property color _extractedAccent: "transparent"
    property bool _hasExtractedAccent: false
    property var _accentCache: ({})

    readonly property color coverAccent: {
        if (artUrl.length > 0 && _hasExtractedAccent && _extractedArtUrl === artUrl) {
            return _extractedAccent;
        }
        if (isSpotify) {
            return spotifyGreen;
        }
        return Theme.systemAccent;
    }

    // =========================================================================
    // 3. REAL-TIME RHYTHM VISUALIZER FEED (SPOTIFY SPECIAL MODE)
    // =========================================================================
    readonly property var _baselineBars: [0.14, 0.14, 0.14, 0.14, 0.14]
    property var visualizerBars: [0.14, 0.14, 0.14, 0.14, 0.14]
    property bool cavaAvailable: false
    property bool _cavaChecked: false
    property bool _cavaFallback: false
    property real _fallbackPhase: 0.0

    readonly property bool visualizerActive: mediaMounted && isSpotify && isPlaying

    // =========================================================================
    // 4. LAZY LYRICS FETCHING (LRCLIB — ZERO API KEY)
    // =========================================================================
    property var lyricsLines: []
    property bool isSyncedLyrics: false
    property string lyricsStatus: "idle" // "idle" | "loading" | "found" | "empty"
    property var _lyricsCache: ({})
    property string _lyricsLoadingKey: ""
    property int _lyricsReqSeq: 0
    property var _activeLyricsXhr: null

    readonly property int activeLyricIndex: {
        if (!isSyncedLyrics || !lyricsLines || lyricsLines.length === 0) {
            return -1;
        }
        const t = position + 0.15;
        let idx = -1;
        for (let i = 0; i < lyricsLines.length; ++i) {
            if (lyricsLines[i].timeSec <= t) {
                idx = i;
            } else {
                break;
            }
        }
        return idx;
    }

    // =========================================================================
    // HELPER FUNCTIONS
    // =========================================================================
    function playerKey(player) {
        if (!player) {
            return "";
        }
        const dbus = String(player.dbusName || "").trim();
        if (dbus.length > 0) {
            return dbus;
        }
        const ident = String(player.identity || "").trim();
        if (ident.length > 0) {
            return ident;
        }
        return String(player.desktopEntry || "").trim();
    }

    function isPlayerPlaying(player) {
        if (!player) {
            return false;
        }
        return player.isPlaying === true || player.playbackState === MprisPlaybackState.Playing;
    }

    function isPlayerSpotify(player) {
        if (!player) {
            return false;
        }
        const combined = (
            String(player.identity || "") + " " +
            String(player.desktopEntry || "") + " " +
            String(player.dbusName || "")
        ).toLowerCase();
        return combined.indexOf("spotify") !== -1;
    }

    function displayNameFor(player) {
        if (!player) {
            return "Unknown";
        }
        const rawIdent = String(player.identity || "").trim();
        if (rawIdent.length > 0) {
            const lower = rawIdent.toLowerCase();
            if (lower.indexOf("firefox") !== -1) return "Firefox";
            if (lower.indexOf("chromium") !== -1) return "Chromium";
            if (lower.indexOf("google chrome") !== -1 || lower === "chrome") return "Chrome";
            if (lower.indexOf("brave") !== -1) return "Brave";
            if (lower.indexOf("spotify") !== -1) return "Spotify";
            if (lower.indexOf("vlc") !== -1) return "VLC";
            if (lower.indexOf("mpv") !== -1) return "mpv";
            return rawIdent;
        }
        const entry = String(player.desktopEntry || "").trim();
        if (entry.length > 0) {
            const cleaned = entry.replace(/\.desktop$/i, "");
            return cleaned.charAt(0).toUpperCase() + cleaned.slice(1);
        }
        const dbus = String(player.dbusName || "").trim();
        if (dbus.length > 0) {
            const parts = dbus.split(".");
            const tail = parts[parts.length - 1] || dbus;
            return tail.charAt(0).toUpperCase() + tail.slice(1);
        }
        return "Player";
    }

    function formatTime(seconds) {
        const n = Number(seconds);
        if (isNaN(n) || n < 0) {
            return "0:00";
        }
        const total = Math.floor(n);
        const hrs = Math.floor(total / 3600);
        const mins = Math.floor((total % 3600) / 60);
        const secs = total % 60;
        const secStr = secs < 10 ? ("0" + secs) : String(secs);
        if (hrs > 0) {
            const minStr = mins < 10 ? ("0" + mins) : String(mins);
            return hrs + ":" + minStr + ":" + secStr;
        }
        return mins + ":" + secStr;
    }

    // =========================================================================
    // PLAYBACK CONTROLS
    // =========================================================================
    function selectPlayer(player) {
        selectedPlayerId = player ? playerKey(player) : "";
        syncPositionFromPlayer();
        if (mediaExpanded) {
            ensureLyricsLoaded();
        }
    }

    function togglePlayPause() {
        if (!activePlayer) {
            return;
        }
        if (activePlayer.canTogglePlaying === true) {
            activePlayer.togglePlaying();
        } else if (isPlaying) {
            if (activePlayer.canPause !== false) {
                activePlayer.pause();
            }
        } else {
            if (activePlayer.canPlay !== false) {
                activePlayer.play();
            }
        }
    }

    function next() {
        if (activePlayer && activePlayer.canGoNext === true) {
            activePlayer.next();
        }
    }

    function previous() {
        if (activePlayer && activePlayer.canGoPrevious === true) {
            activePlayer.previous();
        }
    }

    function seekTo(seconds) {
        if (!activePlayer || !canSeek) {
            return;
        }
        const raw = Number(seconds);
        if (isNaN(raw)) {
            return;
        }
        const maxLen = length > 0 ? length : raw;
        const clamped = Math.max(0.0, Math.min(maxLen, raw));
        position = clamped;
        _anchorPosition = clamped;
        _anchorTimeMs = Date.now();
        try {
            activePlayer.position = clamped;
        } catch (err) {
            console.warn("[Reticle] MediaService seekTo failed:", err);
        }
    }

    function syncPositionFromPlayer() {
        if (!activePlayer) {
            position = 0.0;
            _anchorPosition = 0.0;
            _anchorTimeMs = Date.now();
            return;
        }
        const p = Number(activePlayer.position);
        const clamped = (isNaN(p) || p < 0)
            ? 0.0
            : (length > 0 ? Math.min(length, p) : p);
        position = clamped;
        _anchorPosition = clamped;
        _anchorTimeMs = Date.now();
    }

    // =========================================================================
    // COVER-ART COLOR EXTRACTION LOGIC (16x16 RGBA -> VIBRANT OLED ACCENT)
    // =========================================================================
    function needsColorExtraction(url) {
        const u = String(url || "").trim();
        if (u.length === 0) {
            return false;
        }
        if (_accentCache[u] !== undefined) {
            _applyCachedAccent(u);
            return false;
        }
        return !(_hasExtractedAccent && _extractedArtUrl === u);
    }

    function _applyCachedAccent(url) {
        const cached = _accentCache[url];
        if (!cached) {
            return;
        }
        _extractedArtUrl = url;
        if (cached.valid) {
            _extractedAccent = cached.color;
            _hasExtractedAccent = true;
        } else {
            _hasExtractedAccent = false;
        }
    }

    function _cacheAccentEntry(url, valid, col) {
        const keys = Object.keys(_accentCache);
        if (keys.length >= 40) {
            delete _accentCache[keys[0]];
        }
        _accentCache[url] = { valid: valid, color: col };
    }

    function _rgbToHsl(r, g, b) {
        const max = Math.max(r, g, b);
        const min = Math.min(r, g, b);
        const l = (max + min) * 0.5;
        let h = 0;
        let s = 0;
        if (max !== min) {
            const d = max - min;
            s = l > 0.5 ? d / (2.0 - max - min) : d / (max + min);
            if (max === r) {
                h = (g - b) / d + (g < b ? 6.0 : 0.0);
            } else if (max === g) {
                h = (b - r) / d + 2.0;
            } else {
                h = (r - g) / d + 4.0;
            }
            h /= 6.0;
        }
        return [h, s, l];
    }

    function _hue2rgb(p, q, t) {
        if (t < 0) t += 1;
        if (t > 1) t -= 1;
        if (t < 1 / 6) return p + (q - p) * 6 * t;
        if (t < 1 / 2) return q;
        if (t < 2 / 3) return p + (q - p) * (2 / 3 - t) * 6;
        return p;
    }

    function _hslToColor(h, s, l) {
        if (s <= 0.001) {
            return Qt.rgba(l, l, l, 1.0);
        }
        const q = l < 0.5 ? l * (1.0 + s) : (l + s - l * s);
        const p = 2.0 * l - q;
        const r = _hue2rgb(p, q, h + 1 / 3);
        const g = _hue2rgb(p, q, h);
        const b = _hue2rgb(p, q, h - 1 / 3);
        return Qt.rgba(r, g, b, 1.0);
    }

    function extractAccentFromImageData(url, data) {
        const u = String(url || "").trim();
        if (u.length === 0 || !data || data.length < 4) {
            return;
        }

        const numBins = 24;
        const binWeight = new Array(numBins);
        const binHueSin = new Array(numBins);
        const binHueCos = new Array(numBins);
        const binSat = new Array(numBins);
        const binLig = new Array(numBins);
        for (let b = 0; b < numBins; ++b) {
            binWeight[b] = 0;
            binHueSin[b] = 0;
            binHueCos[b] = 0;
            binSat[b] = 0;
            binLig[b] = 0;
        }

        let totalVibrantWeight = 0;
        const len = data.length;
        for (let i = 0; i < len; i += 4) {
            const a = data[i + 3];
            if (a < 180) {
                continue;
            }
            const r = data[i] / 255.0;
            const g = data[i + 1] / 255.0;
            const b = data[i + 2] / 255.0;

            const hsl = _rgbToHsl(r, g, b);
            const h = hsl[0];
            const s = hsl[1];
            const l = hsl[2];

            // Skip near-black, near-white, and muddy gray pixels
            if (l < 0.14 || l > 0.90 || s < 0.20) {
                continue;
            }

            const midLWeight = Math.max(0.15, 1.0 - Math.abs(l - 0.52) * 1.45);
            const w = s * s * midLWeight;
            const bin = Math.min(numBins - 1, Math.floor(h * numBins));
            const rad = h * Math.PI * 2.0;

            binWeight[bin] += w;
            binHueSin[bin] += Math.sin(rad) * w;
            binHueCos[bin] += Math.cos(rad) * w;
            binSat[bin] += s * w;
            binLig[bin] += l * w;
            totalVibrantWeight += w;
        }

        if (totalVibrantWeight < 0.25) {
            // Monochrome or dark/white cover art — use clean Spotify green or Theme.systemAccent fallback
            _cacheAccentEntry(u, false, "transparent");
            if (u === artUrl) {
                _extractedArtUrl = u;
                _hasExtractedAccent = false;
            }
            return;
        }

        let bestBin = 0;
        let bestScore = -1;
        for (let b = 0; b < numBins; ++b) {
            const prev = (b + numBins - 1) % numBins;
            const next = (b + 1) % numBins;
            const smoothed = binWeight[b] + 0.35 * (binWeight[prev] + binWeight[next]);
            if (smoothed > bestScore) {
                bestScore = smoothed;
                bestBin = b;
            }
        }

        let sumW = 0;
        let sumSin = 0;
        let sumCos = 0;
        let sumS = 0;
        let sumL = 0;
        const neighbors = [bestBin, (bestBin + numBins - 1) % numBins, (bestBin + 1) % numBins];
        for (let k = 0; k < neighbors.length; ++k) {
            const idx = neighbors[k];
            const factor = k === 0 ? 1.0 : 0.4;
            sumW += binWeight[idx] * factor;
            sumSin += binHueSin[idx] * factor;
            sumCos += binHueCos[idx] * factor;
            sumS += binSat[idx] * factor;
            sumL += binLig[idx] * factor;
        }

        if (sumW <= 0.0001) {
            _cacheAccentEntry(u, false, "transparent");
            if (u === artUrl) {
                _extractedArtUrl = u;
                _hasExtractedAccent = false;
            }
            return;
        }

        let avgH = Math.atan2(sumSin, sumCos) / (Math.PI * 2.0);
        if (avgH < 0) avgH += 1.0;

        // Clamp saturation & lightness so the resulting accent always pops cleanly on #000000 OLED
        const avgS = Math.max(0.54, Math.min(0.92, sumS / sumW));
        const avgL = Math.max(0.58, Math.min(0.72, sumL / sumW));
        const extracted = _hslToColor(avgH, avgS, avgL);

        _cacheAccentEntry(u, true, extracted);
        if (u === artUrl) {
            _extractedArtUrl = u;
            _extractedAccent = extracted;
            _hasExtractedAccent = true;
        }
    }

    // =========================================================================
    // LAZY LYRICS FETCHING (LRCLIB)
    // =========================================================================
    function _abortLyricsXhr() {
        if (_activeLyricsXhr) {
            try {
                _activeLyricsXhr.onreadystatechange = null;
                _activeLyricsXhr.abort();
            } catch (e) {}
            _activeLyricsXhr = null;
        }
        _lyricsLoadingKey = "";
    }

    function _parseSyncedLrc(raw) {
        const text = String(raw || "");
        if (text.trim().length === 0) {
            return [];
        }
        const lines = text.split(/\r?\n/);
        const parsed = [];
        const tsRegex = /\[(\d{1,2}):(\d{2})(?:\.(\d{1,3}))?\]/g;

        for (let i = 0; i < lines.length; ++i) {
            const line = lines[i];
            tsRegex.lastIndex = 0;
            const timestamps = [];
            let match = tsRegex.exec(line);
            while (match !== null) {
                const mins = parseInt(match[1], 10);
                const secs = parseInt(match[2], 10);
                let frac = 0;
                if (match[3]) {
                    const fStr = match[3];
                    frac = parseInt(fStr, 10) / Math.pow(10, fStr.length);
                }
                timestamps.push(mins * 60 + secs + frac);
                match = tsRegex.exec(line);
            }
            if (timestamps.length === 0) {
                continue;
            }
            const body = line.replace(tsRegex, "").trim();
            if (body.length === 0) {
                continue;
            }
            for (let t = 0; t < timestamps.length; ++t) {
                parsed.push({ timeSec: timestamps[t], text: body });
            }
        }

        parsed.sort((a, b) => a.timeSec - b.timeSec);
        return parsed;
    }

    function _parsePlainLyrics(raw) {
        const text = String(raw || "");
        if (text.trim().length === 0) {
            return [];
        }
        const lines = text.split(/\r?\n/);
        const out = [];
        for (let i = 0; i < lines.length; ++i) {
            const trimmed = lines[i].trim();
            if (trimmed.length > 0) {
                out.push({ timeSec: -1, text: trimmed });
            }
        }
        return out;
    }

    function _applyLyricsPayload(key, payload) {
        let lines = [];
        let synced = false;

        if (payload && typeof payload.syncedLyrics === "string" && payload.syncedLyrics.trim().length > 0) {
            lines = _parseSyncedLrc(payload.syncedLyrics);
            if (lines.length > 0) {
                synced = true;
            }
        }
        if (lines.length === 0 && payload && typeof payload.plainLyrics === "string" && payload.plainLyrics.trim().length > 0) {
            lines = _parsePlainLyrics(payload.plainLyrics);
            synced = false;
        }

        const status = lines.length > 0 ? "found" : "empty";
        const entry = { lines: lines, synced: synced, status: status };
        _lyricsCache[key] = entry;

        if (trackKey === key) {
            lyricsLines = entry.lines;
            isSyncedLyrics = entry.synced;
            lyricsStatus = entry.status;
        }
    }

    function _fetchLyricsFallbackSearch(key, reqSeq, trackTitle, trackArtist) {
        const params = [];
        if (trackTitle.length > 0) params.push("track_name=" + encodeURIComponent(trackTitle));
        if (trackArtist.length > 0) params.push("artist_name=" + encodeURIComponent(trackArtist));
        const url = "https://lrclib.net/api/search?" + params.join("&");

        const xhr = new XMLHttpRequest();
        _activeLyricsXhr = xhr;
        xhr.open("GET", url);
        xhr.setRequestHeader("Accept", "application/json");
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE) {
                return;
            }
            if (_lyricsReqSeq !== reqSeq) {
                return;
            }
            _activeLyricsXhr = null;
            _lyricsLoadingKey = "";

            if (xhr.status >= 200 && xhr.status < 300) {
                try {
                    const arr = JSON.parse(xhr.responseText);
                    if (Array.isArray(arr) && arr.length > 0) {
                        let best = null;
                        for (let i = 0; i < arr.length; ++i) {
                            if (arr[i] && typeof arr[i].syncedLyrics === "string" && arr[i].syncedLyrics.trim().length > 0) {
                                best = arr[i];
                                break;
                            }
                        }
                        if (!best) {
                            for (let i = 0; i < arr.length; ++i) {
                                if (arr[i] && typeof arr[i].plainLyrics === "string" && arr[i].plainLyrics.trim().length > 0) {
                                    best = arr[i];
                                    break;
                                }
                            }
                        }
                        _applyLyricsPayload(key, best);
                        return;
                    }
                } catch (err) {}
            }
            _applyLyricsPayload(key, null);
        };
        xhr.send();
    }

    function ensureLyricsLoaded() {
        const key = trackKey;
        if (!hasPlayer || key.length === 0) {
            _abortLyricsXhr();
            lyricsLines = [];
            isSyncedLyrics = false;
            lyricsStatus = "empty";
            return;
        }

        if (_lyricsCache[key] !== undefined) {
            const cached = _lyricsCache[key];
            lyricsLines = cached.lines;
            isSyncedLyrics = cached.synced;
            lyricsStatus = cached.status;
            return;
        }

        if (_lyricsLoadingKey === key && _activeLyricsXhr !== null) {
            return;
        }

        _abortLyricsXhr();
        _lyricsReqSeq += 1;
        const reqSeq = _lyricsReqSeq;
        _lyricsLoadingKey = key;

        lyricsLines = [];
        isSyncedLyrics = false;
        lyricsStatus = "loading";

        const reqTitle = title;
        const reqArtist = artist;
        const reqAlbum = album;
        const reqDur = length > 0 ? Math.round(length) : 0;

        const params = [];
        if (reqArtist.length > 0) params.push("artist_name=" + encodeURIComponent(reqArtist));
        params.push("track_name=" + encodeURIComponent(reqTitle));
        if (reqAlbum.length > 0) params.push("album_name=" + encodeURIComponent(reqAlbum));
        if (reqDur > 0) params.push("duration=" + reqDur);

        const url = "https://lrclib.net/api/get?" + params.join("&");
        const xhr = new XMLHttpRequest();
        _activeLyricsXhr = xhr;
        xhr.open("GET", url);
        xhr.setRequestHeader("Accept", "application/json");
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE) {
                return;
            }
            if (_lyricsReqSeq !== reqSeq) {
                return;
            }
            _activeLyricsXhr = null;

            if (xhr.status >= 200 && xhr.status < 300) {
                _lyricsLoadingKey = "";
                try {
                    const obj = JSON.parse(xhr.responseText);
                    _applyLyricsPayload(key, obj);
                    return;
                } catch (err) {}
                _applyLyricsPayload(key, null);
            } else if (xhr.status === 404) {
                _fetchLyricsFallbackSearch(key, reqSeq, reqTitle, reqArtist);
            } else {
                _lyricsLoadingKey = "";
                if (trackKey === key) {
                    lyricsLines = [];
                    isSyncedLyrics = false;
                    lyricsStatus = "empty";
                }
            }
        };
        xhr.send();
    }

    // =========================================================================
    // REACTIVE STATE HANDLERS
    // =========================================================================
    onPlayersChanged: {
        // If the manually selected player closed, revert cleanly to auto-select
        if (selectedPlayerId.length > 0) {
            let found = false;
            for (let i = 0; i < players.length; ++i) {
                if (playerKey(players[i]) === selectedPlayerId) {
                    found = true;
                    break;
                }
            }
            if (!found) {
                selectedPlayerId = "";
            }
        }
    }

    onActivePlayerChanged: {
        syncPositionFromPlayer();
    }

    onIsPlayingChanged: {
        syncPositionFromPlayer();
    }

    onMediaMountedChanged: {
        if (mediaMounted) {
            syncPositionFromPlayer();
        }
    }

    onArtUrlChanged: {
        if (artUrl.length === 0) {
            _extractedArtUrl = "";
            _hasExtractedAccent = false;
            return;
        }
        if (_accentCache[artUrl] !== undefined) {
            _applyCachedAccent(artUrl);
        }
    }

    onTrackKeyChanged: {
        syncPositionFromPlayer();
        if (trackKey.length === 0) {
            _abortLyricsXhr();
            lyricsLines = [];
            isSyncedLyrics = false;
            lyricsStatus = "idle";
            return;
        }
        if (_lyricsCache[trackKey] !== undefined) {
            const cached = _lyricsCache[trackKey];
            lyricsLines = cached.lines;
            isSyncedLyrics = cached.synced;
            lyricsStatus = cached.status;
        } else if (mediaExpanded) {
            ensureLyricsLoaded();
        } else {
            _abortLyricsXhr();
            lyricsLines = [];
            isSyncedLyrics = false;
            lyricsStatus = "idle";
        }
    }

    onMediaExpandedChanged: {
        if (mediaExpanded) {
            syncPositionFromPlayer();
            ensureLyricsLoaded();
        }
    }

    onVisualizerActiveChanged: {
        if (!visualizerActive) {
            cavaProc.running = false;
            visualizerBars = _baselineBars.slice();
        } else if (cavaAvailable && !_cavaFallback) {
            cavaProc.running = true;
        }
    }

    onCavaAvailableChanged: {
        if (cavaAvailable && !_cavaFallback && visualizerActive && !cavaProc.running) {
            cavaProc.running = true;
        }
    }

    // Track position & track change signals from the currently active MPRIS player
    Connections {
        target: media.activePlayer

        function onPositionChanged() {
            media.syncPositionFromPlayer();
        }

        function onTrackChanged() {
            media.syncPositionFromPlayer();
        }

        function onPostTrackChanged() {
            media.syncPositionFromPlayer();
        }

        function onPlaybackStateChanged() {
            media.syncPositionFromPlayer();
        }
    }

    // Demand-driven position clock: runs strictly while mounted and playing
    Timer {
        id: positionTimer
        interval: (media.mediaExpanded && media.isSyncedLyrics) ? 500 : 1000
        repeat: true
        running: media.hasPlayer && media.isPlaying && media.mediaMounted

        onTriggered: {
            if (!media.activePlayer || !media.isPlaying) {
                return;
            }
            const now = Date.now();
            const rate = Math.max(0.25, Number(media.activePlayer.rate) || 1.0);
            const elapsed = Math.max(0.0, (now - media._anchorTimeMs) / 1000.0) * rate;
            const rawPos = Number(media.activePlayer.position);

            let nextPos = media._anchorPosition + elapsed;
            if (!isNaN(rawPos) && rawPos >= 0 && Math.abs(rawPos - media._anchorPosition) > 0.05) {
                nextPos = rawPos;
                media._anchorPosition = rawPos;
                media._anchorTimeMs = now;
            }

            if (media.length > 0) {
                nextPos = Math.min(media.length, nextPos);
            }
            media.position = Math.max(0.0, nextPos);
        }
    }

    // One-shot startup detection of `cava` binary
    Process {
        id: cavaCheckProc
        command: ["sh", "-c", "command -v cava >/dev/null 2>&1"]
        onExited: (exitCode, exitStatus) => {
            media._cavaChecked = true;
            media.cavaAvailable = (exitCode === 0);
        }
    }

    // Live 5-bar cava visualizer process (active strictly while Spotify is playing & island is mounted)
    Process {
        id: cavaProc
        command: [
            "sh", "-c",
            "cfg=\"${XDG_RUNTIME_DIR:-/tmp}/reticle-cava.conf\"; " +
            "printf '[general]\\nbars = 5\\nframerate = 30\\nautosens = 1\\n[input]\\nmethod = pipewire\\n[output]\\nmethod = raw\\nraw_target = /dev/stdout\\ndata_format = ascii\\nascii_max_range = 100\\n' > \"$cfg\"; " +
            "exec cava -p \"$cfg\""
        ]

        stdout: SplitParser {
            splitMarker: "\n"
            onRead: line => {
                if (!media.visualizerActive) {
                    return;
                }
                const parts = String(line || "").trim().split(";");
                if (parts.length < 5) {
                    return;
                }
                const next = [];
                for (let i = 0; i < 5; ++i) {
                    const v = parseInt(parts[i], 10);
                    const norm = isNaN(v) ? 0.14 : Math.max(0.14, Math.min(1.0, v / 100.0));
                    next.push(norm);
                }
                media.visualizerBars = next;
            }
        }

        onExited: (exitCode, exitStatus) => {
            if (media.visualizerActive && exitCode !== 0) {
                media._cavaFallback = true;
            }
            if (!media.visualizerActive) {
                media.visualizerBars = media._baselineBars.slice();
            }
        }
    }

    // Clean multi-phase rhythm visualizer fallback when `cava` is not installed
    Timer {
        id: fallbackVisualizerTimer
        interval: 66
        repeat: true
        running: media.visualizerActive && media._cavaChecked && (!media.cavaAvailable || media._cavaFallback)

        onTriggered: {
            media._fallbackPhase += 0.24;
            const t = media._fallbackPhase;
            // Distinct organic harmonic envelopes per bar (center bars slightly fuller)
            const weights = [0.76, 0.94, 1.00, 0.90, 0.72];
            const freqs   = [1.18, 1.46, 1.08, 1.62, 1.32];
            const phases  = [0.00, 1.25, 2.50, 3.85, 5.10];
            const bars = [];
            for (let i = 0; i < 5; ++i) {
                const wave1 = 0.5 + 0.5 * Math.sin(t * freqs[i] + phases[i]);
                const wave2 = 0.5 + 0.5 * Math.sin(t * (freqs[i] * 0.57 + 0.35) + phases[i] * 1.7);
                const beat  = 0.5 + 0.5 * Math.sin(t * 0.72 + i * 0.45);
                const level = (0.18 + (wave1 * 0.52 + wave2 * 0.30 + beat * 0.18) * 0.80) * weights[i];
                bars.push(Math.max(0.14, Math.min(1.0, level)));
            }
            media.visualizerBars = bars;
        }
    }

    Timer {
        id: startupCavaTimer
        interval: 1400
        repeat: false
        onTriggered: {
            if (!media._cavaChecked && !cavaCheckProc.running) {
                cavaCheckProc.running = true;
            }
        }
    }

    Component.onCompleted: {
        startupCavaTimer.restart();
        syncPositionFromPlayer();
    }

    Component.onDestruction: {
        startupCavaTimer.stop();
        positionTimer.stop();
        fallbackVisualizerTimer.stop();
        cavaProc.running = false;
        cavaCheckProc.running = false;
        _abortLyricsXhr();
    }
}
