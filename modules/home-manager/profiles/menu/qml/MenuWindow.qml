import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import "." as Local

PanelWindow {
    id: root

    property bool opened: false
    property string route: ""
    property bool directRoute: false
    property string query: ""
    property bool hoverArmed: false
    property real hoverX: -1
    property real hoverY: -1

    readonly property int cardWidth: route === "keybindings" ? 980 : 780
    readonly property int rowHeight: 44
    readonly property int maxListHeight: 396
    readonly property int headerHeight: 48
    readonly property font uiFont: Qt.font({ family: Local.Theme.fontFamily, pixelSize: Local.Theme.fontSize })
    readonly property font smallFont: Qt.font({ family: Local.Theme.fontFamily, pixelSize: Local.Theme.fontSizeSmall })

    readonly property var rows: model.visibleRows(route, query, backend.data)
    readonly property int listHeight: Local.Theme.resize
        ? Math.min(Math.max(rows.length, 1) * rowHeight, maxListHeight)
        : maxListHeight

    Local.MenuModel { id: model }
    Local.MenuBackend { id: backend }

    function focusedScreen() {
        const mon = Hyprland.focusedMonitor
        for (let i = 0; i < Quickshell.screens.length; i++) {
            if (Hyprland.monitorFor(Quickshell.screens[i]) === mon)
                return Quickshell.screens[i]
        }
        return Quickshell.screens[0] || null
    }

    function navigate(next, isDirect) {
        route = next
        directRoute = isDirect
        query = ""
        list.currentIndex = 0
        list.positionViewAtBeginning()
        backend.refreshForRoute(next)
    }

    function selectFromPointer(index, item, m) {
        const p = item.mapToItem(card, m.x, m.y)
        if (!hoverArmed) {
            hoverX = p.x
            hoverY = p.y
            hoverArmed = true
            return
        }
        if (Math.abs(p.x - hoverX) < 2 && Math.abs(p.y - hoverY) < 2) return
        hoverX = p.x
        hoverY = p.y
        list.currentIndex = index
    }

    function openAt(target) {
        const next = target || ""
        screen = focusedScreen()
        hoverArmed = false
        opened = true
        navigate(next, next !== "")
        Qt.callLater(function() { input.forceActiveFocus() })
    }

    function close() {
        opened = false
        query = ""
    }

    function toggle(target) {
        const next = target || ""
        if (opened && route === next) close()
        else openAt(next)
    }

    function goBack() {
        if (directRoute || route === "") close()
        else navigate(model.parentFor(route), false)
    }

    function enterSelected() {
        const row = rows[list.currentIndex]
        if (!row) return
        if (row.submenu) {
            navigate(row.id, false)
            return
        }
        close()
        backend.activateRow(row)
    }

    function moveSelection(delta) {
        if (rows.length === 0) return
        list.currentIndex = (list.currentIndex + delta + rows.length) % rows.length
        list.positionViewAtIndex(list.currentIndex, ListView.Contain)
    }

    onRowsChanged: {
        if (rows.length === 0) list.currentIndex = -1
        else if (list.currentIndex < 0 || list.currentIndex >= rows.length) list.currentIndex = 0
    }

    anchors { top: true; bottom: true; left: true; right: true }
    visible: opened
    color: Local.Theme.scrim

    WlrLayershell.namespace: "wm-menu"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: opened ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore

    MouseArea {
        anchors.fill: parent
        enabled: root.opened
        onPressed: root.close()
    }

    Rectangle {
        id: card
        width: Math.min(root.cardWidth, root.width - Local.Theme.gapsOut * 2)
        height: root.headerHeight + 1 + root.listHeight + 12
        anchors.centerIn: parent
        color: Local.Theme.background
        border.width: Local.Theme.borderWidth
        border.color: Local.Theme.accent

        MouseArea { anchors.fill: parent }

        Column {
            anchors.fill: parent

            Item {
                width: parent.width
                height: root.headerHeight

                Text {
                    id: promptIcon
                    anchors.left: parent.left
                    anchors.leftMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    text: ""
                    color: Local.Theme.accent
                    font: root.uiFont
                }

                TextInput {
                    id: input
                    anchors.left: promptIcon.right
                    anchors.leftMargin: 10
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.query
                    color: Local.Theme.foreground
                    selectionColor: Local.Theme.accent
                    selectedTextColor: Local.Theme.background
                    font.family: Local.Theme.fontFamily
                    font.pixelSize: Local.Theme.fontSize + 1
                    clip: true

                    onTextEdited: {
                        root.query = text
                        list.currentIndex = 0
                    }

                    Text {
                        anchors.fill: parent
                        verticalAlignment: Text.AlignVCenter
                        text: model.titleFor(root.route)
                        color: Local.Theme.muted
                        font: input.font
                        visible: input.text.length === 0
                    }

                    Keys.onPressed: function(event) {
                        const ctrl = (event.modifiers & Qt.ControlModifier) !== 0
                        if (event.key === Qt.Key_Escape) root.goBack()
                        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) root.enterSelected()
                        else if (event.key === Qt.Key_Down || (ctrl && event.key === Qt.Key_N)) root.moveSelection(1)
                        else if (event.key === Qt.Key_Up || (ctrl && event.key === Qt.Key_P)) root.moveSelection(-1)
                        else if (event.key === Qt.Key_Backspace && input.text.length === 0 && !root.directRoute && root.route !== "") root.goBack()
                        else return
                        event.accepted = true
                    }
                }
            }

            Rectangle { width: parent.width; height: 1; color: Local.Theme.border }

            Item {
                width: parent.width
                height: root.listHeight + 12

                Text {
                    anchors.centerIn: parent
                    text: "No results"
                    color: Local.Theme.muted
                    font: root.uiFont
                    visible: root.rows.length === 0
                }

                ListView {
                    id: list
                    anchors.fill: parent
                    anchors.margins: 6
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: root.rows

                    delegate: Rectangle {
                        id: rowItem
                        required property var modelData
                        required property int index

                        width: list.width
                        height: root.rowHeight
                        color: ListView.isCurrentItem ? Local.Theme.selectedFill : "transparent"

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            onPositionChanged: function(m) { root.selectFromPointer(rowItem.index, rowItem, m) }
                            onClicked: { list.currentIndex = rowItem.index; root.enterSelected() }
                        }

                        Row {
                            anchors.left: parent.left
                            anchors.leftMargin: 10
                            anchors.right: trailText.left
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 10

                            Image {
                                width: 20; height: 20
                                anchors.verticalCenter: parent.verticalCenter
                                visible: Boolean(rowItem.modelData.iconSource)
                                source: rowItem.modelData.iconSource || ""
                                sourceSize: Qt.size(20, 20)
                                asynchronous: true
                            }

                            Text {
                                width: 20
                                horizontalAlignment: Text.AlignHCenter
                                anchors.verticalCenter: parent.verticalCenter
                                visible: !rowItem.modelData.iconSource
                                text: rowItem.modelData.icon || ""
                                color: rowItem.ListView.isCurrentItem ? Local.Theme.accent : Local.Theme.muted
                                font.family: Local.Theme.fontFamily
                                font.pixelSize: Local.Theme.fontSize + 1
                            }

                            Column {
                                width: parent.width - 30
                                anchors.verticalCenter: parent.verticalCenter

                                Text {
                                    width: parent.width
                                    elide: Text.ElideRight
                                    text: rowItem.modelData.label || ""
                                    color: Local.Theme.foreground
                                    font: root.uiFont
                                }

                                Text {
                                    width: parent.width
                                    elide: Text.ElideRight
                                    visible: Boolean(rowItem.modelData.desc) && root.route !== "keybindings"
                                    text: rowItem.modelData.desc || ""
                                    color: Local.Theme.muted
                                    font: root.smallFont
                                }
                            }
                        }

                        Text {
                            id: trailText
                            anchors.right: parent.right
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            text: rowItem.modelData.checked ? "✓" : rowItem.modelData.submenu ? "›" : ""
                            color: rowItem.modelData.checked ? Local.Theme.accent : Local.Theme.muted
                            font.family: Local.Theme.fontFamily
                            font.pixelSize: Local.Theme.fontSize + 1
                        }
                    }
                }
            }
        }
    }
}
