import QtQuick
import Quickshell
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import "." as Local

Item {
    id: root

    required property PanelWindow bar
    property bool opened: false

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource
    readonly property var allNodes: Pipewire.nodes ? Pipewire.nodes.values : []

    readonly property var sinks: allNodes.filter(function(n) { return n.isSink && !n.isStream && n.audio })
    readonly property var sources: allNodes.filter(function(n) {
        return !n.isSink && !n.isStream && n.audio
            && String(n.properties["media.class"] || "").indexOf("Audio/Source") === 0
    })
    readonly property var streams: allNodes.filter(function(n) { return n.isSink && n.isStream && n.audio })

    readonly property var activePlayer: {
        const players = Mpris.players ? Mpris.players.values : []
        return players.find(function(p) { return p.isPlaying }) || players[0] || null
    }

    readonly property real volume: sink && sink.audio ? sink.audio.volume : 0
    readonly property bool muted: sink && sink.audio ? sink.audio.muted : false
    readonly property string icon: {
        if (muted) return ""
        const desc = sink ? (String(sink.description || "") + " " + String(sink.name || "")).toLowerCase() : ""
        if (desc.indexOf("headphone") !== -1 || desc.indexOf("headset") !== -1 || desc.indexOf("bluez") !== -1)
            return ""
        return volume < 0.34 ? "" : (volume < 0.67 ? "" : "")
    }

    implicitWidth: button.implicitWidth
    implicitHeight: bar.barHeight

    PwObjectTracker {
        objects: {
            const list = []
            if (root.sink) list.push(root.sink)
            if (root.source) list.push(root.source)
            if (root.opened) {
                for (let i = 0; i < root.allNodes.length; i++)
                    list.push(root.allNodes[i])
            }
            return list
        }
    }

    function toggle() { opened = !opened }
    function close() { opened = false }

    BarButton {
        id: button
        anchors.fill: parent
        bar: root.bar
        text: root.icon
        active: root.opened
        tooltipText: root.muted ? "Muted" : ("Volume " + Math.round(root.volume * 100) + "%")

        onPressed: function(btn) {
            if (btn === Qt.LeftButton) root.toggle()
            else if (btn === Qt.RightButton && root.sink && root.sink.audio) root.sink.audio.muted = !root.sink.audio.muted
            else if (btn === Qt.MiddleButton) root.bar.runArgv(["wm-launch-audio"])
        }
        onWheelMoved: function(deltaY) {
            if (!root.sink || !root.sink.audio) return
            root.sink.audio.volume = Math.max(0, Math.min(1.5, root.sink.audio.volume + (deltaY > 0 ? 0.05 : -0.05)))
        }
    }

    PopupCard {
        anchorItem: button
        bar: root.bar
        owner: root
        open: root.opened
        cardWidth: 340
        contentHeight: audioCol.implicitHeight
        maxCardHeight: 520

        Column {
            id: audioCol
            width: parent.width
            spacing: 12

            // Active MPRIS media controls.
            Rectangle {
                visible: root.activePlayer !== null
                width: parent.width
                height: mediaRow.implicitHeight + 14
                color: Local.Theme.surface

                Row {
                    id: mediaRow
                    anchors.fill: parent
                    anchors.margins: 7
                    spacing: 8

                    Column {
                        width: parent.width - mediaBtns.implicitWidth - 8
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2

                        BarText {
                            width: parent.width
                            text: root.activePlayer ? (root.activePlayer.trackTitle || root.activePlayer.identity) : ""
                            font.pixelSize: Local.Theme.fontSizeSmall
                            font.bold: true
                            elide: Text.ElideRight
                        }

                        BarText {
                            visible: text !== ""
                            width: parent.width
                            text: root.activePlayer ? String(root.activePlayer.trackArtist || "") : ""
                            color: Local.Theme.muted
                            font.pixelSize: Local.Theme.fontSizeSmall - 1
                            elide: Text.ElideRight
                        }
                    }

                    Row {
                        id: mediaBtns
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4

                        Repeater {
                            model: [
                                { glyph: "󰒮", act: "prev" },
                                { glyph: root.activePlayer && root.activePlayer.isPlaying ? "󰏤" : "󰐊", act: "toggle" },
                                { glyph: "󰒭", act: "next" }
                            ]

                            ChipButton {
                                required property var modelData
                                fixedWidth: 24
                                text: modelData.glyph
                                fontSize: Local.Theme.fontSize
                                onClicked: {
                                    if (modelData.act === "prev") root.activePlayer.previous()
                                    else if (modelData.act === "next") root.activePlayer.next()
                                    else root.activePlayer.togglePlaying()
                                }
                            }
                        }
                    }
                }
            }

            AudioSection {
                width: audioCol.width
                title: "OUTPUT"
                node: root.sink
                devices: root.sinks
                iconText: root.icon
                onDeviceSelected: function(dev) { Pipewire.preferredDefaultAudioSink = dev }
            }

            AudioSection {
                width: audioCol.width
                title: "INPUT"
                node: root.source
                devices: root.sources
                iconText: root.source && root.source.audio && root.source.audio.muted ? "󰍭" : "󰍬"
                onDeviceSelected: function(dev) { Pipewire.preferredDefaultAudioSource = dev }
            }

            Column {
                visible: root.streams.length > 0
                width: parent.width
                spacing: 6

                BarText {
                    text: "APPLICATIONS"
                    color: Local.Theme.muted
                    font.pixelSize: Local.Theme.fontSizeSmall - 1
                }

                Repeater {
                    model: root.streams

                    Column {
                        required property var modelData
                        width: audioCol.width
                        spacing: 2

                        BarText {
                            width: parent.width
                            text: String(modelData.properties["application.name"] || modelData.nickname || modelData.description || modelData.name || "App")
                            font.pixelSize: Local.Theme.fontSizeSmall
                            elide: Text.ElideRight
                        }

                        Row {
                            width: parent.width
                            spacing: 8

                            BarSlider {
                                width: parent.width - 42
                                anchors.verticalCenter: parent.verticalCenter
                                value: modelData.audio.volume
                                to: 1.0
                                muted: modelData.audio.muted
                                onMoved: function(v) { modelData.audio.volume = v }
                            }

                            BarText {
                                width: 34
                                anchors.verticalCenter: parent.verticalCenter
                                horizontalAlignment: Text.AlignRight
                                text: Math.round(modelData.audio.volume * 100) + "%"
                                color: Local.Theme.muted
                                font.pixelSize: Local.Theme.fontSizeSmall
                            }
                        }
                    }
                }
            }
        }
    }

    component AudioSection: Column {
        id: sec

        required property string title
        required property var node
        required property var devices
        required property string iconText
        signal deviceSelected(var dev)

        readonly property bool isMuted: node && node.audio ? node.audio.muted : false
        readonly property real level: node && node.audio ? node.audio.volume : 0

        visible: node !== null && node.audio !== null
        spacing: 6

        BarText {
            text: sec.title
            color: Local.Theme.muted
            font.pixelSize: Local.Theme.fontSizeSmall - 1
        }

        Row {
            width: parent.width
            spacing: 8

            ChipButton {
                fixedWidth: 26
                text: sec.iconText
                textColor: sec.isMuted ? Local.Theme.urgent : Local.Theme.foreground
                fontSize: Local.Theme.fontSize
                onClicked: sec.node.audio.muted = !sec.node.audio.muted
            }

            BarSlider {
                width: parent.width - 76
                anchors.verticalCenter: parent.verticalCenter
                value: sec.level
                to: 1.0
                muted: sec.isMuted
                onMoved: function(v) { sec.node.audio.volume = v }
            }

            BarText {
                width: 34
                anchors.verticalCenter: parent.verticalCenter
                horizontalAlignment: Text.AlignRight
                text: Math.round(sec.level * 100) + "%"
                color: Local.Theme.muted
                font.pixelSize: Local.Theme.fontSizeSmall
            }
        }

        Repeater {
            model: sec.devices

            Rectangle {
                required property var modelData
                readonly property bool isCurrent: sec.node !== null && sec.node.id === modelData.id

                width: sec.width
                height: 26
                color: isCurrent ? Local.Theme.selectedFill
                    : (devMouse.containsMouse ? Local.Theme.hoverFill : "transparent")

                BarText {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 8
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    text: (isCurrent ? "● " : "  ") + String(modelData.nickname || modelData.description || modelData.name || "Unknown")
                    color: isCurrent ? Local.Theme.accent : Local.Theme.foreground
                    font.pixelSize: Local.Theme.fontSizeSmall
                    elide: Text.ElideRight
                }

                MouseArea {
                    id: devMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: sec.deviceSelected(modelData)
                }
            }
        }
    }
}
