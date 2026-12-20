import QtQuick
import Quickshell.Io

BarButton {
    id: root

    property string kind: "disconnected"
    property string ssid: ""
    property string freqGhz: ""
    property int signalDbm: -100

    readonly property bool online: kind !== "disconnected"
    readonly property var wifiIcons: ["󰤯", "󰤟", "󰤢", "󰤥", "󰤨"]

    function wifiGlyph(dbm) {
        if (dbm >= -55) return wifiIcons[4]
        if (dbm >= -65) return wifiIcons[3]
        if (dbm >= -75) return wifiIcons[2]
        if (dbm >= -85) return wifiIcons[1]
        return wifiIcons[0]
    }

    text: kind === "ethernet" ? "󰀂"
        : kind === "wifi" ? wifiGlyph(signalDbm)
        : "󰤮"

    tooltipText: kind === "ethernet" ? ("Ethernet (" + ssid + ")")
        : kind === "wifi" ? (ssid + (freqGhz ? (" (" + freqGhz + " GHz)") : ""))
        : "Disconnected"

    onPressed: function(btn) {
        if (btn === Qt.LeftButton)
            bar.runArgv(["wm-launch-wifi"])
    }

    Component.onCompleted: probe.running = true

    Timer {
        interval: 4000
        repeat: true
        running: true
        onTriggered: if (!probe.running) probe.running = true
    }

    Process {
        id: probe
        command: ["bar-wifi-status"]
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                const parts = text.replace(/\n$/, "").split("\t")
                root.kind = parts[0] || "disconnected"
                root.ssid = parts[1] || ""
                root.freqGhz = parts[2] || ""
                root.signalDbm = parts[3] ? parseInt(parts[3], 10) : -100
            }
        }
    }
}
