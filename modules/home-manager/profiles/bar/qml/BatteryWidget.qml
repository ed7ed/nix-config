import QtQuick
import Quickshell
import Quickshell.Services.UPower
import "." as Local

Item {
    id: root

    required property PanelWindow bar
    property bool opened: false

    readonly property var dev: UPower.displayDevice
    readonly property bool present: dev !== null && dev.isPresent
    readonly property int pct: present ? Math.round(dev.percentage * 100) : 0
    readonly property bool charging: present && dev.state === UPowerDeviceState.Charging
    readonly property bool full: present && dev.state === UPowerDeviceState.FullyCharged
    readonly property bool discharging: present && dev.state === UPowerDeviceState.Discharging
    readonly property bool low: discharging && pct <= 15

    readonly property var chargingIcons: ["󰢜", "󰂆", "󰂇", "󰂈", "󰢝", "󰂉", "󰢞", "󰂊", "󰂋", "󰂅"]
    readonly property var defaultIcons: ["󰁺", "󰁻", "󰁼", "󰁽", "󰁾", "󰁿", "󰂀", "󰂁", "󰂂", "󰁹"]

    readonly property string icon: {
        if (!present) return ""
        if (full) return "󰂅"
        const idx = Math.max(0, Math.min(9, Math.floor(pct / 10)))
        return charging ? chargingIcons[idx] : (discharging ? defaultIcons[idx] : "")
    }

    readonly property string remainingText: {
        const secs = charging ? dev.timeToFull : dev.timeToEmpty
        if (!secs || secs <= 0) return ""
        const h = Math.floor(secs / 3600)
        const m = Math.floor((secs % 3600) / 60)
        return h > 0 ? (h + "h " + m + "m") : (m + "m")
    }

    visible: present
    implicitWidth: present ? button.implicitWidth : 0
    implicitHeight: bar.barHeight

    function toggle() { opened = !opened }
    function close() { opened = false }

    BarButton {
        id: button
        anchors.fill: parent
        bar: root.bar
        text: root.icon
        textColor: root.low ? Local.Theme.urgent : Local.Theme.foreground
        active: root.opened
        tooltipText: {
            if (!root.present) return ""
            const rate = root.dev.changeRate > 0 ? (root.dev.changeRate.toFixed(1) + "W" + (root.charging ? "↑" : "↓") + "  ·  ") : ""
            return rate + root.pct + "%" + (root.remainingText ? ("  ·  " + root.remainingText) : "")
        }

        onPressed: function(btn) { if (btn === Qt.LeftButton) root.toggle() }
    }

    PopupCard {
        anchorItem: button
        bar: root.bar
        owner: root
        open: root.opened
        cardWidth: 280
        contentHeight: batCol.implicitHeight

        Column {
            id: batCol
            width: parent.width
            spacing: 12

            Row {
                width: parent.width
                spacing: 12

                BarText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.icon
                    color: root.low ? Local.Theme.urgent : Local.Theme.accent
                    font.pixelSize: 28
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    BarText { text: root.pct + "%"; font.pixelSize: Local.Theme.fontSize + 8; font.bold: true }
                    BarText {
                        text: root.full ? "Full" : (root.charging ? "Charging" : (root.discharging ? "Discharging" : "Plugged in"))
                        color: Local.Theme.muted
                        font.pixelSize: Local.Theme.fontSizeSmall
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: 4
                color: Local.Theme.surface

                Rectangle {
                    width: parent.width * (root.pct / 100)
                    height: parent.height
                    color: root.low ? Local.Theme.urgent : Local.Theme.accent
                }
            }

            Column {
                width: parent.width
                spacing: 6

                Repeater {
                    model: {
                        if (!root.present) return []
                        const rows = []
                        if (root.dev.changeRate > 0)
                            rows.push({ k: root.charging ? "Charging rate" : "Power draw", v: root.dev.changeRate.toFixed(1) + " W" })
                        if (root.remainingText)
                            rows.push({ k: root.charging ? "Time to full" : "Time left", v: root.remainingText })
                        if (root.dev.energyCapacity > 0)
                            rows.push({ k: "Energy", v: root.dev.energy.toFixed(1) + " / " + root.dev.energyCapacity.toFixed(1) + " Wh" })
                        if (root.dev.healthSupported && root.dev.healthPercentage > 0)
                            rows.push({ k: "Health", v: Math.round(root.dev.healthPercentage) + "%" })
                        return rows
                    }

                    Row {
                        required property var modelData
                        width: batCol.width

                        BarText { width: parent.width * 0.55; text: modelData.k; color: Local.Theme.muted; font.pixelSize: Local.Theme.fontSizeSmall }
                        BarText { width: parent.width * 0.45; horizontalAlignment: Text.AlignRight; text: modelData.v; font.pixelSize: Local.Theme.fontSizeSmall }
                    }
                }
            }
        }
    }
}
