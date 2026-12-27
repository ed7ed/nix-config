import QtQuick

QtObject {
    readonly property var items: [
        { id: "apps", parent: "", submenu: true, icon: "󰀻", label: "Apps", desc: "Launch applications" },
        { id: "bookmarks", parent: "", submenu: true, icon: "󰃀", label: "Bookmarks", desc: "Open saved links" },
        { id: "vpn", parent: "", submenu: true, icon: "󰖂", label: "VPN", desc: "Toggle VPN tunnels" },
        { id: "network", parent: "", submenu: true, icon: "󰛳", label: "Network", desc: "Wi-Fi and Bluetooth" },
        { id: "dev", parent: "", submenu: true, icon: "󰵮", label: "Dev", desc: "lazydocker and lazysql" },
        { id: "gaming", parent: "", submenu: true, icon: "󰊗", label: "Gaming", desc: "Prism Launcher and Steam" },
        { id: "media", parent: "", submenu: true, icon: "", label: "Media", desc: "Recording, dictation, and language tools" },
        { id: "system", parent: "", submenu: true, icon: "", label: "System", desc: "About, lock, power" },
        { id: "help", parent: "", submenu: true, icon: "󰋖", label: "Help", desc: "Keybindings and shortcuts" },

        { id: "network.wifi", parent: "network", icon: "󰖩", label: "Wi-Fi", searchText: "wifi", argv: ["wm-launch-wifi"] },
        { id: "network.bluetooth", parent: "network", icon: "󰂯", label: "Bluetooth", argv: ["wm-launch-bluetooth"] },

        { id: "dev.lazydocker", parent: "dev", icon: "", label: "lazydocker", argv: ["wm-launch-tui", "lazydocker"] },
        { id: "dev.lazysql", parent: "dev", icon: "", label: "lazysql", argv: ["wm-launch-tui", "lazysql"] },

        { id: "gaming.prismlauncher", parent: "gaming", icon: "󰍳", label: "Minecraft", desc: "Minecraft", searchText: "minecraft prism launcher", argv: ["prismlauncher"] },

        { id: "media.screen-record", parent: "media", icon: "", label: "Screen recording", desc: "OBS Studio", searchText: "obs studio screen record video", argv: ["obs"] },
        { id: "media.audio-record", parent: "media", icon: "󰑊", label: "Audio recording", desc: "Toggle microphone recording", searchText: "audio record mic voice recorder", argv: ["wm-recorder", "toggle"] },
        { id: "media.dictation", parent: "media", icon: "󰍬", label: "Dictation", desc: "Toggle voxtype dictation", searchText: "voxtype dictation speech to text voice", argv: ["voxtype", "record", "toggle"] },
        { id: "media.speak", parent: "media", icon: "", label: "Speak text", desc: "Read selected text aloud", searchText: "linguist tts speak speech read aloud", argv: ["linguist-shell", "speak"] },
        { id: "media.spellcheck", parent: "media", icon: "󰓆", label: "Check spelling", desc: "Refine selected english text", searchText: "linguist spellcheck grammar english check", argv: ["linguist-shell", "check"] },
        { id: "media.translate", parent: "media", icon: "󰗊", label: "Translate text", desc: "Translate selected text", searchText: "linguist translate selection", argv: ["linguist-shell", "translate"] },
        { id: "media.translate-uk-en", parent: "media", icon: "󰗊", label: "Translate ukrainian to english", searchText: "linguist translate ukrainian english uk en", argv: ["linguist-shell", "translate", "--from", "ukrainian"] },
        { id: "media.translate-en-uk", parent: "media", icon: "󰗊", label: "Translate english to ukrainian", searchText: "linguist translate english ukrainian en uk", argv: ["linguist-shell", "translate", "--from", "english"] },

        { id: "system.about", parent: "system", icon: "", label: "About", argv: ["wm-launch-about"] },
        { id: "system.lock", parent: "system", icon: "", label: "Lock", argv: ["wm-system-lock"] },
        { id: "system.reboot", parent: "system", icon: "󰜉", label: "Reboot", argv: ["systemctl", "reboot"] },
        { id: "system.shutdown", parent: "system", icon: "󰐥", label: "Shutdown", argv: ["systemctl", "poweroff"] },

        { id: "keybindings", parent: "help", submenu: true, icon: "", label: "Keybindings", desc: "Show keyboard shortcuts" }
    ]

    readonly property var routeTitles: ({
        "": "Search...",
        "apps": "Apps",
        "bookmarks": "Bookmarks",
        "vpn": "VPN",
        "network": "Network",
        "dev": "Dev",
        "gaming": "Gaming",
        "media": "Media",
        "system": "System",
        "help": "Help",
        "passwords": "Passwords",
        "clipboard": "Clipboard",
        "keybindings": "Keybindings"
    })

    function titleFor(route) {
        return routeTitles[route] || route
    }

    function parentFor(route) {
        for (let i = 0; i < items.length; i++) {
            if (items[i].id === route && items[i].submenu)
                return items[i].parent || ""
        }
        return ""
    }

    function matchScore(query, row) {
        const tokens = query.toLowerCase().split(/\s+/).filter(Boolean)
        const label = String(row.label || "").toLowerCase()
        const extra = String(row.searchText || row.desc || "").toLowerCase()
        let total = 0

        for (let i = 0; i < tokens.length; i++) {
            const t = tokens[i]
            const lp = label.indexOf(t)
            const ep = extra.indexOf(t)
            if (lp === 0) total += 1000 - label.length * 0.1
            else if (lp > 0) total += 700 - lp
            else if (ep >= 0) total += 400 - ep * 0.1
            else return -1
        }
        return tokens.length > 0 ? total / tokens.length : 1
    }

    function filterAndSort(query, rows) {
        if (!query) return rows
        const out = []
        for (let i = 0; i < rows.length; i++) {
            const r = rows[i]
            const s = matchScore(query, r)
            if (s >= 0) out.push({ row: r, score: s + (r.boost || 0) })
        }
        out.sort(function(a, b) { return b.score - a.score })
        return out.map(function(e) { return e.row })
    }

    function googleSearchRow(query) {
        return {
            id: "websearch.google",
            icon: "",
            label: "Search Google for \"" + query + "\"",
            desc: "Open in browser",
            argv: ["xdg-open", "https://www.google.com/search?q=" + encodeURIComponent(query)]
        }
    }

    function staticChildren(route) {
        return items.filter(function(item) { return item.parent === route })
    }

    function visibleRows(route, query, data) {
        const q = query.trim()
        if (route === "") {
            if (!q) return staticChildren("")
            const boosted = items.map(function(item) { return Object.assign({ boost: 120 }, item) })
            const results = filterAndSort(q, boosted.concat(data.apps, data.bookmarks, data.vpn))
            return results.length > 0 ? results : [googleSearchRow(q)]
        }
        return filterAndSort(q, data[route] || staticChildren(route))
    }
}
