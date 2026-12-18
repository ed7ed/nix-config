import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Widgets
import "." as Local

Item {
    id: root

    required property PanelWindow bar

    property bool expanded: false
    property bool menuOpen: false
    property var activeItem: null
    property Item activeAnchor: null
    property var submenuStack: []

    readonly property var items: SystemTray.items.values.filter(function(i) { return i.status !== Status.Passive })
    readonly property bool drawerOpen: expanded || menuOpen
    property real revealProgress: 0
    readonly property int submenuDepth: submenuStack.length
    readonly property string currentTitle: submenuDepth > 0 ? submenuStack[submenuDepth - 1].title : ""
    readonly property var currentChildren: submenuDepth > 0
        ? submenuStack[submenuDepth - 1].opener.children
        : rootMenuOpener.children

    visible: items.length > 0
    implicitWidth: visible ? chevronBtn.implicitWidth + Math.round(items.length * 24 * revealProgress) : 0
    implicitHeight: bar.barHeight

    onDrawerOpenChanged: {
        revealAnim.stop()
        revealAnim.to = drawerOpen ? 1 : 0
        revealAnim.duration = drawerOpen ? 180 : 120
        revealAnim.start()
    }

    NumberAnimation {
        id: revealAnim
        target: root
        property: "revealProgress"
        easing.type: Easing.OutCubic
    }

    Component {
        id: submenuOpenerComp
        QsMenuOpener {}
    }

    function clearSubmenus() {
        const old = submenuStack
        submenuStack = []
        for (let i = old.length - 1; i >= 0; i--)
            old[i].opener.destroy()
    }

    function enterSubmenu(entry, title) {
        const next = submenuStack.slice()
        next.push({ opener: submenuOpenerComp.createObject(root, { menu: entry }), title: title })
        submenuStack = next
    }

    function leaveSubmenu() {
        if (submenuStack.length === 0) return
        const next = submenuStack.slice()
        next.pop().opener.destroy()
        submenuStack = next
    }

    function openMenu(item, anchor) {
        if (!item.menu) return
        clearSubmenus()
        activeItem = item
        activeAnchor = anchor
        menuOpen = true
    }

    function close() {
        menuOpen = false
        clearSubmenus()
    }

    function isSymbolic(icon) {
        return String(icon || "").split("?")[0].endsWith("-symbolic")
    }

    HoverHandler {
        onHoveredChanged: root.expanded = hovered
    }

    BarButton {
        id: chevronBtn
        anchors.left: parent.left
        bar: root.bar
        text: root.drawerOpen ? "" : ""
        minWidth: 20
        horizontalPadding: 4
        onPressed: function(btn) { if (btn === Qt.LeftButton) root.expanded = !root.expanded }
    }

    Item {
        anchors.left: chevronBtn.right
        anchors.verticalCenter: parent.verticalCenter
        width: Math.round(root.items.length * 24 * root.revealProgress)
        height: root.bar.barHeight
        clip: true

        Row {
            anchors.verticalCenter: parent.verticalCenter

            Repeater {
                model: root.items

                Item {
                    id: traySlot
                    required property var modelData
                    readonly property bool symbolic: root.isSymbolic(modelData.icon)

                    width: 24
                    height: root.bar.barHeight

                    Rectangle {
                        anchors.fill: parent
                        color: slotMouse.containsMouse ? Local.Theme.hoverFill : "transparent"
                    }

                    IconImage {
                        id: trayImg
                        anchors.centerIn: parent
                        implicitSize: 14
                        source: String(traySlot.modelData.icon || "")
                        visible: !traySlot.symbolic
                    }

                    MultiEffect {
                        anchors.fill: trayImg
                        source: trayImg
                        visible: traySlot.symbolic
                        colorization: 1.0
                        colorizationColor: Local.Theme.foreground
                    }

                    MouseArea {
                        id: slotMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                        cursorShape: Qt.PointingHandCursor

                        onEntered: root.bar.showTooltip(traySlot, traySlot.modelData.tooltipTitle || traySlot.modelData.title || traySlot.modelData.id)
                        onExited: root.bar.hideTooltip(traySlot)
                        onClicked: function(mouse) {
                            if (mouse.button === Qt.LeftButton) {
                                if (traySlot.modelData.onlyMenu) root.openMenu(traySlot.modelData, traySlot)
                                else traySlot.modelData.activate()
                            } else if (mouse.button === Qt.MiddleButton) {
                                traySlot.modelData.secondaryActivate()
                            } else if (mouse.button === Qt.RightButton) {
                                root.openMenu(traySlot.modelData, traySlot)
                            }
                        }
                    }
                }
            }
        }
    }

    QsMenuOpener {
        id: rootMenuOpener
        menu: root.activeItem ? root.activeItem.menu : null
    }

    PopupCard {
        anchorItem: root.activeAnchor || chevronBtn
        bar: root.bar
        owner: root
        open: root.menuOpen
        cardWidth: 230
        cardPadding: 8
        contentHeight: menuCol.implicitHeight
        maxCardHeight: 380

        Column {
            id: menuCol
            width: parent.width

            Rectangle {
                visible: root.submenuDepth > 0
                width: parent.width
                height: 28
                color: backMouse.containsMouse ? Local.Theme.hoverFill : "transparent"

                BarText {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 8
                    text: "‹  " + root.currentTitle
                    color: Local.Theme.accent
                    font.pixelSize: Local.Theme.fontSizeSmall
                    font.bold: true
                }

                MouseArea {
                    id: backMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.leaveSubmenu()
                }
            }

            Rectangle {
                visible: root.submenuDepth > 0
                width: parent.width
                height: 1
                color: Local.Theme.border
            }

            Repeater {
                model: root.currentChildren

                Item {
                    id: rowItem
                    required property var modelData

                    width: menuCol.width
                    implicitHeight: modelData.isSeparator ? 9 : 28
                    opacity: modelData.enabled ? 1.0 : 0.45

                    Rectangle {
                        visible: rowItem.modelData.isSeparator
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: 6
                        anchors.rightMargin: 6
                        height: 1
                        color: Local.Theme.border
                    }

                    Rectangle {
                        visible: !rowItem.modelData.isSeparator
                        anchors.fill: parent
                        color: rowMouse.containsMouse && rowItem.modelData.enabled ? Local.Theme.hoverFill : "transparent"

                        BarText {
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            anchors.leftMargin: 8
                            anchors.right: subArrow.left
                            anchors.rightMargin: 6
                            text: String(rowItem.modelData.text || "")
                            font.pixelSize: Local.Theme.fontSizeSmall
                            elide: Text.ElideRight
                        }

                        BarText {
                            id: subArrow
                            visible: rowItem.modelData.hasChildren
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.right: parent.right
                            anchors.rightMargin: 8
                            text: "›"
                            color: Local.Theme.muted
                        }

                        MouseArea {
                            id: rowMouse
                            anchors.fill: parent
                            enabled: rowItem.modelData.enabled
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (rowItem.modelData.hasChildren) {
                                    root.enterSubmenu(rowItem.modelData, String(rowItem.modelData.text || ""))
                                } else {
                                    rowItem.modelData.triggered()
                                    root.close()
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
