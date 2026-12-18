import QtQuick
import Quickshell
import "." as Local

Item {
    id: root

    required property PanelWindow bar
    property bool opened: false
    property bool altFormat: false
    property int viewYear: wallClock.date.getFullYear()
    property int viewMonth: wallClock.date.getMonth()

    readonly property date now: wallClock.date
    readonly property bool hovered: button.hovered
    readonly property bool viewingCurrentMonth: viewYear === now.getFullYear() && viewMonth === now.getMonth()
    readonly property string barText: altFormat
        ? Qt.formatDate(now, "dd MMMM") + " W" + isoWeek(now) + " " + now.getFullYear()
        : Qt.formatDateTime(now, "dddd HH:mm")

    implicitWidth: button.implicitWidth
    implicitHeight: bar.barHeight

    function toggle() { if (opened) close(); else open() }
    function open() { viewYear = now.getFullYear(); viewMonth = now.getMonth(); opened = true }
    function close() { opened = false }

    function stepMonth(delta) {
        const d = new Date(viewYear, viewMonth + delta, 1, 12)
        viewYear = d.getFullYear()
        viewMonth = d.getMonth()
    }

    function isoWeek(date) {
        const d = new Date(Date.UTC(date.getFullYear(), date.getMonth(), date.getDate()))
        d.setUTCDate(d.getUTCDate() + 4 - (d.getUTCDay() || 7))
        const yearStart = new Date(Date.UTC(d.getUTCFullYear(), 0, 1))
        return Math.ceil((((d - yearStart) / 86400000) + 1) / 7)
    }

    function yearProgress(date) {
        const start = new Date(date.getFullYear(), 0, 1)
        const end = new Date(date.getFullYear() + 1, 0, 1)
        return Math.max(0, Math.min(1, (date - start) / (end - start)))
    }

    function buildWeeks(year, month) {
        const lead = (new Date(year, month, 1, 12).getDay() + 6) % 7
        const start = new Date(year, month, 1 - lead, 12)
        const weeks = []
        const ty = now.getFullYear(), tm = now.getMonth(), td = now.getDate()

        for (let w = 0; w < 6; w++) {
            const days = []
            for (let d = 0; d < 7; d++) {
                const cur = new Date(start.getFullYear(), start.getMonth(), start.getDate() + w * 7 + d, 12)
                days.push({
                    day: cur.getDate(),
                    inMonth: cur.getMonth() === month,
                    isToday: cur.getFullYear() === ty && cur.getMonth() === tm && cur.getDate() === td
                })
            }
            const mon = new Date(start.getFullYear(), start.getMonth(), start.getDate() + w * 7, 12)
            weeks.push({ week: isoWeek(mon), days: days })
        }
        return weeks
    }

    SystemClock {
        id: wallClock
        precision: SystemClock.Minutes
    }

    BarButton {
        id: button
        anchors.fill: parent
        bar: root.bar
        text: root.barText
        active: root.opened
        horizontalPadding: 8

        onPressed: function(btn) {
            if (btn === Qt.RightButton) root.altFormat = !root.altFormat
            else if (btn === Qt.LeftButton) root.toggle()
        }
    }

    PopupCard {
        anchorItem: button
        bar: root.bar
        owner: root
        open: root.opened
        centerOnBar: true
        cardWidth: 332
        contentHeight: calContent.implicitHeight

        Column {
            id: calContent
            width: parent.width
            spacing: 12

            Row {
                width: parent.width
                spacing: 6

                BarText {
                    width: parent.width - navRow.implicitWidth - 6
                    anchors.verticalCenter: parent.verticalCenter
                    text: Qt.formatDate(new Date(root.viewYear, root.viewMonth, 1, 12), "MMMM yyyy")
                    font.pixelSize: Local.Theme.fontSize + 2
                    font.bold: true
                }

                Row {
                    id: navRow
                    spacing: 4

                    ChipButton {
                        visible: !root.viewingCurrentMonth
                        text: "Today"
                        textColor: Local.Theme.accent
                        onClicked: {
                            root.viewYear = root.now.getFullYear()
                            root.viewMonth = root.now.getMonth()
                        }
                    }

                    Repeater {
                        model: [{ icon: "‹", delta: -1 }, { icon: "›", delta: 1 }]

                        ChipButton {
                            required property var modelData
                            fixedWidth: 24
                            text: modelData.icon
                            fontSize: Local.Theme.fontSize + 2
                            onClicked: root.stepMonth(modelData.delta)
                        }
                    }
                }
            }

            Row {
                width: parent.width
                spacing: 2

                BarText { width: 28; horizontalAlignment: Text.AlignHCenter; text: "W"; color: Local.Theme.muted; font.pixelSize: Local.Theme.fontSizeSmall }

                Repeater {
                    model: ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]
                    BarText {
                        required property string modelData
                        width: 37
                        horizontalAlignment: Text.AlignHCenter
                        text: modelData
                        color: Local.Theme.muted
                        font.pixelSize: Local.Theme.fontSizeSmall
                    }
                }
            }

            Item {
                width: parent.width
                implicitHeight: weekGrid.implicitHeight

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.NoButton
                    onWheel: function(wheel) { root.stepMonth(wheel.angleDelta.y > 0 ? -1 : 1) }
                }

                Column {
                    id: weekGrid
                    width: parent.width
                    spacing: 2

                    Repeater {
                        model: root.buildWeeks(root.viewYear, root.viewMonth)

                        Row {
                            required property var modelData
                            width: parent.width
                            spacing: 2

                            BarText {
                                width: 28
                                height: 28
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                                text: String(modelData.week)
                                color: Local.Theme.muted
                                opacity: 0.7
                                font.pixelSize: Local.Theme.fontSizeSmall
                            }

                            Repeater {
                                model: modelData.days

                                Rectangle {
                                    required property var modelData
                                    width: 37
                                    height: 28
                                    color: modelData.isToday ? Local.Theme.selectedFill : "transparent"
                                    border.width: modelData.isToday ? 1 : 0
                                    border.color: Local.Theme.accent

                                    BarText {
                                        anchors.centerIn: parent
                                        text: String(modelData.day)
                                        color: modelData.isToday ? Local.Theme.accent : Local.Theme.foreground
                                        opacity: modelData.inMonth ? 1.0 : 0.35
                                        font.bold: modelData.isToday
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Column {
                width: parent.width
                spacing: 4

                Row {
                    width: parent.width
                    BarText { width: parent.width / 2; text: root.now.getFullYear() + " progress"; color: Local.Theme.muted; font.pixelSize: Local.Theme.fontSizeSmall }
                    BarText { width: parent.width / 2; horizontalAlignment: Text.AlignRight; text: Math.round(root.yearProgress(root.now) * 100) + "%"; color: Local.Theme.muted; font.pixelSize: Local.Theme.fontSizeSmall }
                }

                Rectangle {
                    width: parent.width
                    height: 3
                    color: Local.Theme.surface

                    Rectangle {
                        width: parent.width * root.yearProgress(root.now)
                        height: parent.height
                        color: Local.Theme.accent
                    }
                }
            }
        }
    }
}
