import QtQuick
import Quickshell
import Quickshell.Hyprland
import "." as Local

Row {
    id: root

    required property PanelWindow bar

    spacing: 2

    readonly property var monitor: bar.monitor
    readonly property int activeId: monitor && monitor.activeWorkspace ? monitor.activeWorkspace.id : -1

    readonly property var workspaceIds: {
        const ids = [1, 2, 3, 4, 5]
        const list = Hyprland.workspaces.values
        for (let i = 0; i < list.length; i++) {
            const id = list[i].id
            if (id > 0 && ids.indexOf(id) === -1)
                ids.push(id)
        }
        ids.sort(function(a, b) { return a - b })
        return ids
    }

    function workspaceById(id) {
        const list = Hyprland.workspaces.values
        for (let i = 0; i < list.length; i++) {
            if (list[i].id === id)
                return list[i]
        }
        return null
    }

    function focusWorkspace(id) {
        Hyprland.dispatch('hl.dsp.focus({ workspace = "' + id + '" })')
    }

    function stepWorkspace(deltaY) {
        const ids = workspaceIds
        const idx = ids.indexOf(activeId)
        if (idx === -1)
            return
        const next = Math.max(0, Math.min(ids.length - 1, idx + (deltaY > 0 ? -1 : 1)))
        if (next !== idx)
            focusWorkspace(ids[next])
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            const name = String(event.name)
            if (name === "workspacev2" || name === "moveworkspacev2" || name === "changeworkspaceid") {
                Hyprland.refreshMonitors()
                Hyprland.refreshWorkspaces()
            }
        }
    }

    Repeater {
        model: root.workspaceIds

        BarButton {
            required property int modelData

            readonly property var ws: root.workspaceById(modelData)
            readonly property bool isActive: root.activeId === modelData
            readonly property bool isOccupied: ws !== null && ws.toplevels.values.length > 0

            bar: root.bar
            minWidth: 20
            horizontalPadding: 5
            text: isActive ? "󰄯" : (modelData === 10 ? "0" : String(modelData))
            contentOpacity: isActive || isOccupied ? 1.0 : 0.5

            onPressed: function(button) {
                if (button === Qt.LeftButton && !isActive)
                    root.focusWorkspace(modelData)
            }
            onWheelMoved: function(deltaY) {
                root.stepWorkspace(deltaY)
            }
        }
    }
}
