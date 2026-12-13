pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

Singleton {
    id: wandaSvc

    property string quoteText: ""
    property string quoteAuthor: ""
    property bool loading: false
    property bool copied: false
    property bool initialized: false
    property int quoteRevision: 0

    // Fetch fallback stage: 0 = `fortune -s -n 180`, 1 = `fortune -s`, 2 = `fortune`
    property int _fetchStage: 0
    property int _lastFallbackIdx: -1
    property bool _procExited: false
    property bool _stdoutDone: false
    property int _exitCode: 0
    property string _rawStdout: ""

    readonly property bool islandActive: ShellState.dockedIds.indexOf("wanda") !== -1
        || ShellState.detachedIds.indexOf("wanda") !== -1

    readonly property var fallbackQuotes: [
        { text: "There are only two hard things in Computer Science: cache invalidation and naming things.", author: "Phil Karlton" },
        { text: "Simplicity is prerequisite for reliability.", author: "Edsger W. Dijkstra" },
        { text: "Premature optimization is the root of all evil.", author: "Donald Knuth" },
        { text: "Talk is cheap. Show me the code.", author: "Linus Torvalds" },
        { text: "Any sufficiently advanced technology is indistinguishable from magic.", author: "Arthur C. Clarke" },
        { text: "The best way to predict the future is to invent it.", author: "Alan Kay" },
        { text: "In theory, theory and practice are the same. In practice, they are not.", author: "Yogi Berra" },
        { text: "Programs must be written for people to read, and only incidentally for machines to execute.", author: "Harold Abelson" },
        { text: "Weeks of coding can save you hours of planning.", author: "Unknown" },
        { text: "First, solve the problem. Then, write the code.", author: "John Johnson" },
        { text: "The question of whether a computer can think is no more interesting than whether a submarine can swim.", author: "Edsger W. Dijkstra" },
        { text: "Perfection is achieved not when there is nothing more to add, but when there is nothing left to take away.", author: "Antoine de Saint-Exupéry" },
        { text: "Make it work, make it right, make it fast.", author: "Kent Beck" },
        { text: "A computer lets you make more mistakes faster than any invention in human history.", author: "Mitch Ratcliffe" },
        { text: "Debugging is twice as hard as writing the code in the first place.", author: "Brian Kernighan" },
        { text: "Don't panic.", author: "Douglas Adams" },
        { text: "Time is an illusion. Lunchtime doubly so.", author: "Douglas Adams" },
        { text: "So long, and thanks for all the fish.", author: "Douglas Adams" },
        { text: "If at first you don't succeed, call it version 1.0.", author: "Wanda the Fish" },
        { text: "Unix is simple. It just takes a genius to understand its simplicity.", author: "Dennis Ritchie" },
        { text: "Good design is as little design as possible.", author: "Dieter Rams" },
        { text: "Everything should be made as simple as possible, but not simpler.", author: "Albert Einstein" },
        { text: "To iterate is human, to recurse divine.", author: "L. Peter Deutsch" },
        { text: "Give a man a fish and you feed him for a day; teach a fish to speak and you get GNOME.", author: "Wanda the Fish" },
        { text: "Beware of bugs in the above code; I have only proved it correct, not tried it.", author: "Donald Knuth" },
        { text: "One man's constant is another man's variable.", author: "Alan Perlis" }
    ]

    onIslandActiveChanged: {
        if (islandActive) {
            ensureInitialQuote();
        }
    }

    Component.onCompleted: {
        if (islandActive) {
            ensureInitialQuote();
        }
    }

    function ensureInitialQuote() {
        if (!initialized && quoteText.length === 0 && !loading) {
            nextQuote();
        }
    }

    function nextQuote() {
        _fetchStage = 0;
        _startFetch(0);
    }

    function _commandForStage(stage) {
        if (stage === 0) return ["fortune", "-s", "-n", "180"];
        if (stage === 1) return ["fortune", "-s"];
        return ["fortune"];
    }

    function _startFetch(stage) {
        finalizeFallbackTimer.stop();
        fetchProc.running = false;
        loading = true;
        _fetchStage = stage;
        _procExited = false;
        _stdoutDone = false;
        _exitCode = 0;
        _rawStdout = "";
        fetchProc.command = _commandForStage(stage);
        fetchProc.running = true;
    }

    function _applyFallbackQuote() {
        const pool = fallbackQuotes;
        if (pool.length === 0) {
            loading = false;
            return;
        }
        let idx = Math.floor(Math.random() * pool.length);
        if (pool.length > 1 && idx === _lastFallbackIdx) {
            idx = (idx + 1) % pool.length;
        }
        _lastFallbackIdx = idx;
        quoteText = pool[idx].text;
        quoteAuthor = pool[idx].author || "";
        initialized = true;
        loading = false;
        quoteRevision += 1;
    }

    function _normalizeFortune(raw) {
        const cleaned = String(raw || "").replace(/\r\n/g, "\n").replace(/\r/g, "\n").trim();
        if (cleaned.length === 0) {
            return { text: "", author: "" };
        }

        const rawLines = cleaned.split("\n");
        let attrStart = -1;

        // Detect trailing attribution block starting with "-- ", "— ", "– ", or "~ "
        for (let i = rawLines.length - 1; i >= 1; --i) {
            const trimmed = rawLines[i].trim();
            if (/^(?:--|—|–|~)\s*\S/.test(trimmed)) {
                if (rawLines.length - i <= 4) {
                    attrStart = i;
                    break;
                }
            }
        }

        let author = "";
        let bodyLines = rawLines;
        if (attrStart > 0) {
            const attrParts = [];
            for (let j = attrStart; j < rawLines.length; ++j) {
                const t = rawLines[j].replace(/\t/g, " ").trim();
                if (t.length > 0) {
                    attrParts.push(t);
                }
            }
            author = attrParts.join(" ").replace(/^(?:--|—|–|~)\s*/, "").replace(/\s+/g, " ").trim();
            bodyLines = rawLines.slice(0, attrStart);
        }

        // Unwrap hard 72-column terminal line breaks inside prose while preserving intentional blank lines
        const paragraphs = [];
        let currentLines = [];
        for (let k = 0; k < bodyLines.length; ++k) {
            const line = bodyLines[k].replace(/\t/g, " ").trim();
            if (line.length === 0) {
                if (currentLines.length > 0) {
                    paragraphs.push(currentLines.join(" ").replace(/\s+/g, " ").trim());
                    currentLines = [];
                }
            } else {
                currentLines.push(line);
            }
        }
        if (currentLines.length > 0) {
            paragraphs.push(currentLines.join(" ").replace(/\s+/g, " ").trim());
        }

        return {
            text: paragraphs.join("\n\n").trim(),
            author: author
        };
    }

    function _finalizeFetch() {
        finalizeFallbackTimer.stop();
        if (!loading) {
            return;
        }

        const exitCode = _exitCode;
        const fullOutput = _stdoutDone ? _rawStdout : String(fetchStdout.text || _rawStdout || "");
        const parsed = _normalizeFortune(fullOutput);

        if (exitCode !== 0 || parsed.text.length === 0) {
            if (_fetchStage < 2) {
                _startFetch(_fetchStage + 1);
                return;
            }
            _applyFallbackQuote();
            return;
        }

        // Never truncate or slice complete fortunes
        quoteText = parsed.text;
        quoteAuthor = parsed.author;
        initialized = true;
        loading = false;
        quoteRevision += 1;
    }

    function _finalizeIfReady() {
        if (_procExited && _stdoutDone) {
            _finalizeFetch();
        }
    }

    function copyQuote() {
        if (quoteText.length === 0) {
            return false;
        }
        const payload = quoteAuthor.length > 0
            ? (quoteText + "\n— " + quoteAuthor)
            : quoteText;

        copyProc.running = false;
        // Redirect stdout & stderr to /dev/null so wl-copy's background clipboard fork never hangs Process
        copyProc.command = ["sh", "-c", "printf '%s' \"$1\" | wl-copy >/dev/null 2>&1", "_", payload];
        copyProc.running = true;

        copied = true;
        copiedResetTimer.restart();
        return true;
    }

    Timer {
        id: finalizeFallbackTimer
        interval: 250
        repeat: false
        onTriggered: {
            if (wandaSvc.loading && wandaSvc._procExited) {
                wandaSvc._finalizeFetch();
            }
        }
    }

    Timer {
        id: copiedResetTimer
        interval: 1600
        repeat: false
        onTriggered: wandaSvc.copied = false
    }

    Process {
        id: fetchProc

        // Collect complete stdout stream until EOF (never SplitParser line-by-line overwrite)
        stdout: StdioCollector {
            id: fetchStdout
            onStreamFinished: {
                wandaSvc._rawStdout = fetchStdout.text;
                wandaSvc._stdoutDone = true;
                wandaSvc._finalizeIfReady();
            }
        }

        onExited: (exitCode, exitStatus) => {
            wandaSvc._exitCode = exitCode;
            wandaSvc._procExited = true;
            if (wandaSvc._stdoutDone) {
                wandaSvc._finalizeFetch();
            } else {
                finalizeFallbackTimer.restart();
            }
        }
    }

    Process {
        id: copyProc
    }

    Component.onDestruction: {
        finalizeFallbackTimer.stop();
        copiedResetTimer.stop();
        fetchProc.running = false;
        copyProc.running = false;
    }
}
