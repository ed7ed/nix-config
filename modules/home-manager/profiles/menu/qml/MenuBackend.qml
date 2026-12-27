import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: root

    property var data: ({
        apps: [],
        bookmarks: [],
        vpn: [],
        passwords: [],
        clipboard: [],
        keybindings: []
    })

    property var queue: []
    property string activeSource: ""

    readonly property var providers: ({
        bookmarks: {
            command: ["bash", "-c", "[[ -f \"${WM_MENU_BOOKMARKS:-}\" ]] && awk '/^[[:alpha:]]/ && NF > 1 {print $0}' \"$WM_MENU_BOOKMARKS\" || true"],
            parse: function(line, i) {
                const space = line.search(/\s/)
                const url = line.slice(0, space)
                const label = line.slice(space).trim()
                return { id: "bookmarks." + i, icon: "󰃀", label: label, desc: url, searchText: label + " " + url, argv: ["xdg-open", url] }
            }
        },
        vpn: {
            command: ["wm-menu-vpn", "list"],
            parse: function(line) {
                const p = line.split("\t")
                const active = p[2] === "1"
                return { id: "vpn." + p[0], icon: "󰖂", label: p[0], desc: active ? "Connected" : "Disconnected", checked: active, searchText: "vpn " + p[0], argv: ["wm-menu-vpn", "toggle", p[1]] }
            }
        },
        passwords: {
            command: ["wm-menu-passwords", "list"],
            parse: function(line) {
                const tab = line.indexOf("\t")
                const idx = line.slice(0, tab)
                return { id: "passwords." + idx, icon: "", label: line.slice(tab + 1), argv: ["wm-menu-passwords", "copy", idx] }
            }
        },
        clipboard: {
            command: ["cliphist", "list"],
            parse: function(line) {
                const tab = line.indexOf("\t")
                const clipId = line.slice(0, tab)
                const label = line.slice(tab + 1)
                const isBinary = /^\[\[ binary data .* \]\]$/.test(label)
                const copyCmd = isBinary
                    ? "cliphist decode \"$1\" | wl-copy"
                    : "cliphist decode \"$1\" | wl-copy --type text/plain"
                return { id: "clipboard." + clipId, icon: "󰅇", label: label, argv: ["bash", "-c", copyCmd, "_", clipId] }
            }
        },
        keybindings: {
            command: ["wm-menu-keybindings", "--print"],
            parse: function(line, i) {
                return { id: "keybindings." + i, icon: "", label: line }
            }
        }
    })

    Component.onCompleted: refreshApps()

    readonly property Connections desktopWatcher: Connections {
        target: DesktopEntries.applications
        function onValuesChanged() { root.refreshApps() }
    }

    function setSource(name, rows) {
        const next = Object.assign({}, root.data)
        next[name] = rows
        root.data = next
    }

    function appArgv(entry, id) {
        if (entry.runInTerminal) {
            const cmd = (entry.command || []).filter(function(w) { return !/^%[a-zA-Z]$/.test(String(w)) })
            if (cmd.length > 0) return ["wm-launch-tui"].concat(cmd)
        }
        return ["gtk-launch", "--", id + ".desktop"]
    }

    function refreshApps() {
        const rows = []
        const values = DesktopEntries.applications.values || []
        for (let i = 0; i < values.length; i++) {
            const entry = values[i]
            if (!entry || entry.noDisplay || !entry.id) continue
            const id = String(entry.id)
            const desc = String(entry.genericName || entry.comment || "")
            const kw = entry.keywords && entry.keywords.join ? entry.keywords.join(" ") : ""
            rows.push({
                id: "apps." + id,
                iconSource: entry.icon ? Quickshell.iconPath(String(entry.icon), true) : "",
                label: String(entry.name || id),
                desc: desc,
                searchText: desc + " " + kw + " " + id,
                argv: appArgv(entry, id)
            })
        }
        rows.sort(function(a, b) { return a.label.localeCompare(b.label) })
        setSource("apps", rows)
    }

    function enqueue(names) {
        const next = queue.slice()
        for (let i = 0; i < names.length; i++) {
            if (names[i] !== activeSource && next.indexOf(names[i]) === -1)
                next.push(names[i])
        }
        queue = next
        runNext()
    }

    function runNext() {
        if (proc.running || activeSource || queue.length === 0) return
        const next = queue.slice()
        activeSource = next.shift()
        queue = next
        proc.command = providers[activeSource].command
        proc.running = true
    }

    function refreshForRoute(route) {
        if (route === "") {
            refreshApps()
            enqueue(["bookmarks", "vpn"])
        } else if (route === "apps") {
            refreshApps()
        } else if (providers[route]) {
            enqueue([route])
        }
    }

    function activateRow(row) {
        if (row.argv) Quickshell.execDetached(row.argv)
    }

    readonly property Process proc: Process {
        onRunningChanged: if (!running && !root.activeSource) root.runNext()
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                const name = root.activeSource
                const lines = text.replace(/\n$/, "").split("\n").filter(Boolean)
                root.setSource(name, lines.map(root.providers[name].parse))
                root.activeSource = ""
                Qt.callLater(root.runNext)
            }
        }
    }
}
