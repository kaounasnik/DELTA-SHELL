pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

Singleton {
    id: emojiSvc

    property var recentEmojis: []

    readonly property var categories: [
        { id: "all", label: "All" },
        { id: "smileys", label: "Smileys" },
        { id: "gestures", label: "Hands" },
        { id: "symbols", label: "Symbols" },
        { id: "objects", label: "Tech" },
        { id: "nature", label: "Nature" },
        { id: "food", label: "Food" }
    ]

    readonly property var catalog: [
        // Smileys & Emotion
        { e: "😀", n: "grinning face", k: "happy smile joy", c: "smileys" },
        { e: "😁", n: "beaming face", k: "grin happy teeth", c: "smileys" },
        { e: "😂", n: "tears of joy", k: "laugh lol funny cry", c: "smileys" },
        { e: "🤣", n: "rolling laughing", k: "rofl lmao funny", c: "smileys" },
        { e: "😊", n: "smiling face", k: "blush warm happy", c: "smileys" },
        { e: "😇", n: "halo smile", k: "angel innocent", c: "smileys" },
        { e: "🙂", n: "slightly smiling", k: "fine ok subtle", c: "smileys" },
        { e: "😉", n: "winking face", k: "wink flirt", c: "smileys" },
        { e: "😍", n: "heart eyes", k: "love adore crush", c: "smileys" },
        { e: "🥰", n: "smiling hearts", k: "love warm affectionate", c: "smileys" },
        { e: "😘", n: "blowing kiss", k: "kiss love", c: "smileys" },
        { e: "😎", n: "sunglasses", k: "cool chill confident", c: "smileys" },
        { e: "🤩", n: "star struck", k: "amazed wow excited", c: "smileys" },
        { e: "🥳", n: "partying face", k: "party celebrate birthday", c: "smileys" },
        { e: "😏", n: "smirking face", k: "smug sly", c: "smileys" },
        { e: "🤔", n: "thinking face", k: "hmm wonder ponder", c: "smileys" },
        { e: "🤨", n: "raised eyebrow", k: "skeptical doubt sus", c: "smileys" },
        { e: "😐", n: "neutral face", k: "meh blank", c: "smileys" },
        { e: "😑", n: "expressionless", k: "deadpan", c: "smileys" },
        { e: "🙄", n: "rolling eyes", k: "annoyed whatever", c: "smileys" },
        { e: "😬", n: "grimacing", k: "awkward yikes", c: "smileys" },
        { e: "😌", n: "relieved", k: "calm peaceful", c: "smileys" },
        { e: "😴", n: "sleeping", k: "tired zzz nap", c: "smileys" },
        { e: "🤯", n: "mind blown", k: "exploding head shocked", c: "smileys" },
        { e: "😳", n: "flushed", k: "embarrassed surprised", c: "smileys" },
        { e: "🥺", n: "pleading", k: "puppy eyes please", c: "smileys" },
        { e: "😢", n: "crying face", k: "sad tear", c: "smileys" },
        { e: "😭", n: "loudly crying", k: "sob sad", c: "smileys" },
        { e: "😤", n: "huffing", k: "triumph annoyed steam", c: "smileys" },
        { e: "😠", n: "angry face", k: "mad", c: "smileys" },
        { e: "🤬", n: "cursing", k: "rage furious", c: "smileys" },
        { e: "😱", n: "screaming", k: "scared shock omg", c: "smileys" },
        { e: "🫠", n: "melting face", k: "melt awkward hot", c: "smileys" },
        { e: "🫡", n: "saluting face", k: "salute respect yes sir", c: "smileys" },
        { e: "🤓", n: "nerd face", k: "glasses geek smart", c: "smileys" },
        { e: "💀", n: "skull", k: "dead lol Rip", c: "smileys" },
        { e: "👻", n: "ghost", k: "spooky boo", c: "smileys" },
        { e: "🤖", n: "robot", k: "ai bot tech", c: "smileys" },
        { e: "👾", n: "alien monster", k: "game retro arcade", c: "smileys" },
        { e: "😈", n: "smiling devil", k: "mischief evil", c: "smileys" },

        // Hands & Gestures
        { e: "👍", n: "thumbs up", k: "ok yes approve good", c: "gestures" },
        { e: "👎", n: "thumbs down", k: "no bad reject", c: "gestures" },
        { e: "👌", n: "ok hand", k: "perfect nice", c: "gestures" },
        { e: "✌️", n: "victory hand", k: "peace two", c: "gestures" },
        { e: "🤞", n: "crossed fingers", k: "luck hope", c: "gestures" },
        { e: "🤟", n: "love you gesture", k: "rock metal", c: "gestures" },
        { e: "🤙", n: "call me hand", k: "shaka chill", c: "gestures" },
        { e: "👋", n: "waving hand", k: "hello hi bye", c: "gestures" },
        { e: "👏", n: "clapping hands", k: "applause bravo", c: "gestures" },
        { e: "🙌", n: "raising hands", k: "hooray celebrate", c: "gestures" },
        { e: "🙏", n: "folded hands", k: "please thanks pray", c: "gestures" },
        { e: "🤝", n: "handshake", k: "deal agree partner", c: "gestures" },
        { e: "💪", n: "flexed biceps", k: "strong gym power", c: "gestures" },
        { e: "🫶", n: "heart hands", k: "love support", c: "gestures" },
        { e: "👀", n: "eyes", k: "look watch see", c: "gestures" },
        { e: "🧠", n: "brain", k: "smart think mind", c: "gestures" },
        { e: "👇", n: "pointing down", k: "below", c: "gestures" },
        { e: "👉", n: "pointing right", k: "this arrow", c: "gestures" },
        { e: "☝️", n: "index up", k: "one idea note", c: "gestures" },
        { e: "✍️", n: "writing hand", k: "write note edit", c: "gestures" },

        // Symbols & Status
        { e: "❤️", n: "red heart", k: "love like", c: "symbols" },
        { e: "🖤", n: "black heart", k: "dark love", c: "symbols" },
        { e: "🤍", n: "white heart", k: "pure clean love", c: "symbols" },
        { e: "💙", n: "blue heart", k: "love blue", c: "symbols" },
        { e: "🔥", n: "fire", k: "hot lit flame", c: "symbols" },
        { e: "✨", n: "sparkles", k: "magic shiny new clean", c: "symbols" },
        { e: "⚡", n: "high voltage", k: "fast bolt lightning power", c: "symbols" },
        { e: "💯", n: "hundred points", k: "100 perfect agree", c: "symbols" },
        { e: "✅", n: "check mark", k: "done yes pass verified", c: "symbols" },
        { e: "❌", n: "cross mark", k: "no fail error wrong", c: "symbols" },
        { e: "⚠️", n: "warning", k: "alert caution", c: "symbols" },
        { e: "🚫", n: "prohibited", k: "no stop forbidden", c: "symbols" },
        { e: "❗", n: "exclamation", k: "important alert", c: "symbols" },
        { e: "❓", n: "question mark", k: "what help ask", c: "symbols" },
        { e: "⭐", n: "star", k: "favorite rate", c: "symbols" },
        { e: "🌟", n: "glowing star", k: "shine bright", c: "symbols" },
        { e: "🎯", n: "bullseye", k: "target reticle goal focus", c: "symbols" },
        { e: "🚀", n: "rocket", k: "launch ship fast deploy", c: "symbols" },
        { e: "🎉", n: "party popper", k: "tada celebrate congrats", c: "symbols" },
        { e: "🏆", n: "trophy", k: "win award first", c: "symbols" },
        { e: "🔔", n: "bell", k: "notification alert", c: "symbols" },
        { e: "🔕", n: "muted bell", k: "dnd silent", c: "symbols" },
        { e: "📌", n: "pushpin", k: "pin stick note", c: "symbols" },
        { e: "🔗", n: "link", k: "url chain", c: "symbols" },
        { e: "➡️", n: "right arrow", k: "next arrow", c: "symbols" },
        { e: "⬅️", n: "left arrow", k: "back arrow", c: "symbols" },
        { e: "⬆️", n: "up arrow", k: "up", c: "symbols" },
        { e: "⬇️", n: "down arrow", k: "down", c: "symbols" },
        { e: "♻️", n: "recycle", k: "refresh loop", c: "symbols" },
        { e: "♾️", n: "infinity", k: "forever loop", c: "symbols" },

        // Tech & Objects
        { e: "💻", n: "laptop", k: "computer code dev work", c: "objects" },
        { e: "🖥️", n: "desktop computer", k: "monitor screen pc", c: "objects" },
        { e: "⌨️", n: "keyboard", k: "type keybinds keys", c: "objects" },
        { e: "🖱️", n: "computer mouse", k: "click pointer", c: "objects" },
        { e: "📱", n: "mobile phone", k: "smartphone ios android", c: "objects" },
        { e: "🎧", n: "headphones", k: "audio music listen", c: "objects" },
        { e: "🎙️", n: "microphone", k: "voice record podcast", c: "objects" },
        { e: "📷", n: "camera", k: "photo screenshot capture", c: "objects" },
        { e: "🎨", n: "artist palette", k: "design color theme art", c: "objects" },
        { e: "🛠️", n: "hammer wrench", k: "tools fix build settings", c: "objects" },
        { e: "⚙️", n: "gear", k: "settings config system", c: "objects" },
        { e: "🔒", n: "locked", k: "lock security private", c: "objects" },
        { e: "🔓", n: "unlocked", k: "open unlock", c: "objects" },
        { e: "🔑", n: "key", k: "password auth ssh", c: "objects" },
        { e: "📦", n: "package", k: "box release build arch", c: "objects" },
        { e: "📁", n: "file folder", k: "directory files", c: "objects" },
        { e: "📝", n: "memo", k: "note docs edit", c: "objects" },
        { e: "📋", n: "clipboard", k: "copy paste history", c: "objects" },
        { e: "🔍", n: "magnifying glass", k: "search find", c: "objects" },
        { e: "💡", n: "light bulb", k: "idea tip bright", c: "objects" },
        { e: "⏱️", n: "stopwatch", k: "timer fast time", c: "objects" },
        { e: "📅", n: "calendar", k: "date schedule", c: "objects" },
        { e: "🎵", n: "musical note", k: "music spotify song", c: "objects" },
        { e: "🎮", n: "video game", k: "controller gaming play", c: "objects" },
        { e: "📡", n: "satellite antenna", k: "signal wifi telemetry", c: "objects" },
        { e: "🔋", n: "battery", k: "power charge energy", c: "objects" },

        // Nature & Weather
        { e: "☀️", n: "sun", k: "bright clear day weather", c: "nature" },
        { e: "🌙", n: "crescent moon", k: "night dark sleep dnd", c: "nature" },
        { e: "☁️", n: "cloud", k: "weather overcast", c: "nature" },
        { e: "🌧️", n: "rain cloud", k: "rain weather", c: "nature" },
        { e: "❄️", n: "snowflake", k: "cold winter ice", c: "nature" },
        { e: "🌊", n: "water wave", k: "ocean sea flow", c: "nature" },
        { e: "🌿", n: "herb", k: "leaf green plant", c: "nature" },
        { e: "🌵", n: "cactus", k: "plant desert", c: "nature" },
        { e: "🌸", n: "cherry blossom", k: "flower spring pink", c: "nature" },
        { e: "🌍", n: "globe", k: "earth world region", c: "nature" },
        { e: "🐧", n: "penguin", k: "linux tux arch cachyos", c: "nature" },
        { e: "🐱", n: "cat face", k: "kitty pet", c: "nature" },
        { e: "🐶", n: "dog face", k: "puppy pet", c: "nature" },
        { e: "🦊", n: "fox", k: "firefox animal", c: "nature" },
        { e: "🦉", n: "owl", k: "night wise", c: "nature" },
        { e: "🦅", n: "eagle", k: "hawk bird", c: "nature" },

        // Food & Drink
        { e: "☕", n: "hot beverage", k: "coffee caffeine espresso", c: "food" },
        { e: "🍵", n: "teacup", k: "tea matcha green", c: "food" },
        { e: "💧", n: "droplet", k: "water hydrate drink", c: "food" },
        { e: "🍺", n: "beer mug", k: "drink cheers pub", c: "food" },
        { e: "🍷", n: "wine glass", k: "drink red", c: "food" },
        { e: "🍕", n: "pizza", k: "food slice dinner", c: "food" },
        { e: "🍔", n: "hamburger", k: "burger food lunch", c: "food" },
        { e: "🍟", n: "french fries", k: "fries snack", c: "food" },
        { e: "🍣", n: "sushi", k: "japanese food", c: "food" },
        { e: "🍜", n: "ramen", k: "noodles soup", c: "food" },
        { e: "🌮", n: "taco", k: "mexican food", c: "food" },
        { e: "🍩", n: "doughnut", k: "donut sweet dessert", c: "food" },
        { e: "🍪", n: "cookie", k: "snack sweet", c: "food" },
        { e: "🎂", n: "birthday cake", k: "party dessert", c: "food" },
        { e: "🍎", n: "red apple", k: "fruit mac", c: "food" },
        { e: "🥑", n: "avocado", k: "green fruit", c: "food" }
    ]

    function open() {
        return ShellState.openEmojiOverlay();
    }

    function close() {
        ShellState.closeEmojiOverlay();
    }

    function toggle() {
        return ShellState.toggleEmojiOverlay();
    }

    function pickEmoji(entry) {
        if (!entry || !entry.e) {
            return false;
        }
        const glyph = String(entry.e);
        const label = String(entry.n || glyph);

        // Update in-memory MRU list (capped at 12)
        const nextRecent = [entry];
        for (let i = 0; i < recentEmojis.length && nextRecent.length < 12; ++i) {
            if (recentEmojis[i] && recentEmojis[i].e !== glyph) {
                nextRecent.push(recentEmojis[i]);
            }
        }
        recentEmojis = nextRecent;

        ShellState.closeEmojiOverlay();

        // Copy to Wayland clipboard without hanging Quickshell streams
        Quickshell.execDetached([
            "sh", "-c",
            "printf '%s' \"$1\" | wl-copy </dev/null >/dev/null 2>&1",
            "_",
            glyph
        ]);

        notifyProc.running = false;
        notifyProc.command = [
            "notify-send",
            "-a", "Reticle Shell",
            "-t", "1800",
            "Emoji Copied",
            glyph + "  " + label
        ];
        notifyProc.running = true;
        return true;
    }

    Process {
        id: notifyProc
    }

    Component.onDestruction: {
        notifyProc.running = false;
    }
}
