import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import "." as Local

BarButton {
    id: root

    property string fullName: ""
    property int layoutIndex: 0
    property int layoutCount: 0
    property var syncKeyboards: []
    property bool refreshPending: false

    visible: layoutCount > 1 && text !== ""
    fontSize: Local.Theme.fontSizeSmall
    horizontalPadding: 6
    tooltipText: fullName

    onPressed: function(btn) {
        if (btn !== Qt.LeftButton || layoutCount < 2 || syncKeyboards.length === 0)
            return
        const next = String((layoutIndex + 1) % layoutCount)
        for (let i = 0; i < syncKeyboards.length; i++)
            bar.runArgv(["hyprctl", "switchxkblayout", "--", syncKeyboards[i], next])
        refreshDelay.restart()
    }

    function refresh() {
        if (queryProc.running) {
            refreshPending = true
            return
        }
        refreshPending = false
        queryProc.running = true
    }

    Component.onCompleted: refresh()

    Timer {
        id: refreshDelay
        interval: 150
        onTriggered: root.refresh()
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            const name = String(event.name)
            if (name === "activelayout" || name === "configreloaded")
                root.refresh()
        }
    }

    Process {
        id: queryProc
        command: ["hyprctl", "-j", "devices"]
        onRunningChanged: if (!running && root.refreshPending) root.refresh()
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                try {
                    const kbs = JSON.parse(text).keyboards || []
                    const picked = kbs.find(function(k) { return k.main }) || kbs[0]
                    if (!picked)
                        return

                    const layouts = String(picked.layout || "").split(",").filter(Boolean)
                    const idx = picked.active_layout_index || 0
                    root.layoutCount = layouts.length
                    root.layoutIndex = idx
                    root.fullName = String(picked.active_keymap || "")
                    root.text = (layouts[idx] || root.fullName.slice(0, 2)).toUpperCase()
                    root.syncKeyboards = kbs
                        .filter(function(k) { return String(k.layout) === String(picked.layout) && k.name })
                        .map(function(k) { return String(k.name) })
                } catch (e) {}
            }
        }
    }
}
