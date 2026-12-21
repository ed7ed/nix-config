import QtQuick

QtObject {
    readonly property var items: [
        { id: "apps", parent: "", submenu: true, icon: "󰀻", label: "Apps", desc: "Launch applications" },
        { id: "bookmarks", parent: "", submenu: true, icon: "󰃀", label: "Bookmarks", desc: "Open saved links" },
        { id: "vpn", parent: "", submenu: true, icon: "󰖂", label: "VPN", desc: "Toggle VPN tunnels" },
        { id: "network", parent: "", submenu: true, icon: "󰛳", label: "Network", desc: "Wi-Fi and Bluetooth" },
        { id: "dev", parent: "", submenu: true, icon: "󰵮", label: "Dev", desc: "lazydocker and lazysql" },
        { id: "gaming", parent: "", submenu: true, icon: "󰊗", label: "Gaming", desc: "Prism Launcher and Steam" },
        { id: "system", parent: "", submenu: true, icon: "", label: "System", desc: "About, lock, power" },
        { id: "help", parent: "", submenu: true, icon: "󰋖", label: "Help", desc: "Keybindings and shortcuts" },

        { id: "network.wifi", parent: "network", icon: "󰖩", label: "Wi-Fi", argv: ["wm-launch-wifi"] },
        { id: "network.bluetooth", parent: "network", icon: "󰂯", label: "Bluetooth", argv: ["wm-launch-bluetooth"] },

        { id: "dev.lazydocker", parent: "dev", icon: "", label: "lazydocker", argv: ["wm-launch-tui", "lazydocker"] },
        { id: "dev.lazysql", parent: "dev", icon: "", label: "lazysql", argv: ["wm-launch-tui", "lazysql"] },

        { id: "gaming.prismlauncher", parent: "gaming", icon: "󰍳", label: "Minecraft", desc: "Minecraft", searchText: "minecraft prism launcher", argv: ["prismlauncher"] },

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

    function fuzzyScore(query, text) {
        const q = query.toLowerCase()
        const t = String(text || "").toLowerCase()
        if (!q) return 1
        if (!t) return -1

        const exactPos = t.indexOf(q)
        if (exactPos === 0) return 1000 - t.length

        let qi = 0, streak = 0
        let score = exactPos > 0 ? 200 - exactPos : 0
        for (let ti = 0; ti < t.length && qi < q.length; ti++) {
            if (t[ti] !== q[qi]) { streak = 0; continue }
            streak++
            score += 10 + (ti === 0 || /[\s._\-\/]/.test(t[ti - 1]) ? 25 : 0) + streak * 5
            qi++
        }
        return qi === q.length ? score - t.length * 0.1 : -1
    }

    function filterAndSort(query, rows) {
        if (!query) return rows
        const out = []
        for (let i = 0; i < rows.length; i++) {
            const r = rows[i]
            const s = Math.max(fuzzyScore(query, r.label), fuzzyScore(query, r.searchText || r.desc) - 40)
            if (s >= 0) out.push({ row: r, score: s + (r.boost || 0) })
        }
        out.sort(function(a, b) { return b.score - a.score })
        return out.map(function(e) { return e.row })
    }

    function staticChildren(route) {
        return items.filter(function(item) { return item.parent === route })
    }

    function visibleRows(route, query, data) {
        const q = query.trim()
        if (route === "") {
            if (!q) return staticChildren("")
            const boosted = items.map(function(item) { return Object.assign({ boost: 120 }, item) })
            return filterAndSort(q, boosted.concat(data.apps, data.bookmarks, data.vpn))
        }
        return filterAndSort(q, data[route] || staticChildren(route))
    }
}
