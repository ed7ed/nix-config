import QtQuick
import Quickshell
import Quickshell.Bluetooth
import "." as Local

Item {
    id: root

    required property PanelWindow bar
    property bool opened: false

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property var allDevices: Bluetooth.devices ? Bluetooth.devices.values : []

    readonly property var groups: {
        const connected = [], paired = [], available = []
        for (let i = 0; i < allDevices.length; i++) {
            const d = allDevices[i]
            const label = String(d.deviceName || d.name || "").trim()
            const isHuman = label !== ""
                && !/^([0-9a-f]{2}[:-]){5}[0-9a-f]{2}$/i.test(label)
                && !/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(label)
            const isPaired = d.paired || d.bonded || d.trusted
            if (!d.connected && !isPaired && !isHuman)
                continue
            const row = {
                address: String(d.address || ""),
                label: label || String(d.address || ""),
                connected: d.connected === true,
                paired: isPaired === true,
                pairing: d.pairing === true,
                battery: d.batteryAvailable ? Math.round(d.battery * 100) : -1
            }
            if (row.connected) connected.push(row)
            else if (row.paired) paired.push(row)
            else available.push(row)
        }
        const byLabel = function(a, b) { return a.label.localeCompare(b.label) }
        connected.sort(byLabel)
        paired.sort(byLabel)
        available.sort(byLabel)
        return [
            { title: "CONNECTED", items: connected },
            { title: "PAIRED", items: paired },
            { title: "AVAILABLE", items: available }
        ]
    }

    readonly property var connectedList: groups[0].items
    readonly property bool hasAnyDevice: connectedList.length > 0 || groups[1].items.length > 0 || groups[2].items.length > 0

    visible: adapter !== null
    implicitWidth: visible ? button.implicitWidth : 0
    implicitHeight: bar.barHeight

    function toggle() { opened = !opened }
    function close() { opened = false }

    function deviceFor(address) {
        return allDevices.find(function(d) { return String(d.address || "") === address }) || null
    }

    onOpenedChanged: {
        if (!opened && adapter && adapter.discovering)
            adapter.discovering = false
    }

    Timer {
        interval: 1000
        repeat: true
        triggeredOnStart: true
        running: root.opened && root.adapter !== null && root.adapter.enabled && !root.adapter.discovering
        onTriggered: root.adapter.discovering = true
    }

    BarButton {
        id: button
        anchors.fill: parent
        bar: root.bar
        text: !root.adapter ? "" : (!root.adapter.enabled ? "󰂲" : (root.connectedList.length > 0 ? "󰂱" : ""))
        active: root.opened
        tooltipText: {
            if (!root.adapter) return ""
            if (!root.adapter.enabled) return "Bluetooth off"
            if (root.connectedList.length === 0) return "Bluetooth on"
            return root.connectedList.map(function(d) {
                return d.label + (d.battery >= 0 ? (" (" + d.battery + "%)") : "")
            }).join("\n")
        }

        onPressed: function(btn) {
            if (btn === Qt.LeftButton) root.toggle()
            else if (btn === Qt.RightButton) root.bar.runArgv(["wm-launch-bluetooth"])
        }
    }

    PopupCard {
        anchorItem: button
        bar: root.bar
        owner: root
        open: root.opened
        cardWidth: 320
        contentHeight: btCol.implicitHeight
        maxCardHeight: 460

        Column {
            id: btCol
            width: parent.width
            spacing: 10

            Row {
                width: parent.width
                spacing: 6

                BarText {
                    width: parent.width - btControls.implicitWidth - 6
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Bluetooth"
                    font.pixelSize: Local.Theme.fontSize + 2
                    font.bold: true
                }

                Row {
                    id: btControls
                    spacing: 6

                    BarText {
                        visible: root.adapter !== null && root.adapter.enabled && root.adapter.discovering
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Scanning..."
                        color: Local.Theme.muted
                        font.pixelSize: Local.Theme.fontSizeSmall - 1
                    }

                    ChipButton {
                        text: root.adapter && root.adapter.enabled ? "On" : "Off"
                        active: root.adapter !== null && root.adapter.enabled
                        textColor: active ? Local.Theme.accent : Local.Theme.muted
                        bold: true
                        horizontalPadding: 7
                        onClicked: root.adapter.enabled = !root.adapter.enabled
                    }
                }
            }

            BarText {
                visible: root.adapter !== null && (!root.adapter.enabled || !root.hasAnyDevice)
                text: !root.adapter || !root.adapter.enabled
                    ? "Bluetooth is turned off"
                    : (root.adapter.discovering ? "Scanning for devices..." : "No devices found")
                color: Local.Theme.muted
                font.pixelSize: Local.Theme.fontSizeSmall
            }

            Repeater {
                model: root.adapter && root.adapter.enabled ? root.groups : []

                Column {
                    required property var modelData
                    visible: modelData.items.length > 0
                    width: btCol.width
                    spacing: 4

                    BarText {
                        text: modelData.title
                        color: Local.Theme.muted
                        font.pixelSize: Local.Theme.fontSizeSmall - 1
                    }

                    Repeater {
                        model: modelData.items

                        Rectangle {
                            id: drow
                            required property var modelData

                            width: btCol.width
                            height: 32
                            color: rowHover.hovered ? Local.Theme.hoverFill : "transparent"

                            HoverHandler { id: rowHover }

                            Row {
                                anchors.fill: parent
                                anchors.leftMargin: 6
                                anchors.rightMargin: 6
                                spacing: 8

                                BarText {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: drow.modelData.connected ? "󰂱" : ""
                                    color: drow.modelData.connected ? Local.Theme.accent : Local.Theme.muted
                                    font.pixelSize: Local.Theme.fontSize + 1
                                }

                                BarText {
                                    width: parent.width - actionRow.implicitWidth - 28
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: drow.modelData.label + (drow.modelData.battery >= 0 ? ("  " + drow.modelData.battery + "%") : "")
                                    font.pixelSize: Local.Theme.fontSizeSmall
                                    elide: Text.ElideRight
                                }

                                Row {
                                    id: actionRow
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 4

                                    ChipButton {
                                        height: 22
                                        horizontalPadding: 5
                                        fontSize: Local.Theme.fontSizeSmall - 1
                                        text: drow.modelData.pairing ? "Pairing..."
                                            : drow.modelData.connected ? "Disconnect"
                                            : drow.modelData.paired ? "Connect"
                                            : "Pair"
                                        textColor: drow.modelData.connected ? Local.Theme.muted : Local.Theme.accent
                                        onClicked: {
                                            const dev = root.deviceFor(drow.modelData.address)
                                            if (!dev) return
                                            if (dev.connected) dev.disconnect()
                                            else if (dev.paired || dev.bonded) dev.connect()
                                            else dev.pair()
                                        }
                                    }

                                    ChipButton {
                                        visible: drow.modelData.paired && rowHover.hovered
                                        fixedWidth: 22
                                        height: 22
                                        text: "×"
                                        textColor: Local.Theme.urgent
                                        fontSize: Local.Theme.fontSize
                                        onClicked: {
                                            const dev = root.deviceFor(drow.modelData.address)
                                            if (dev) dev.forget()
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
