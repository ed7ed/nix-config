import QtQuick
import Quickshell
import Quickshell.Wayland
import "." as Local

PanelWindow {
    id: root

    required property Item anchorItem
    required property PanelWindow bar
    required property Item owner

    property bool open: false
    property int cardWidth: 320
    property int contentHeight: 200
    property int maxCardHeight: 480
    property int cardPadding: 14
    property bool centerOnBar: false
    property bool focusPrimed: false

    default property alias contentItem: contentHolder.children

    readonly property int gap: Local.Theme.gapsOut
    readonly property int screenMaxHeight: Math.max(160, screen.height - bar.barHeight - gap * 2)
    readonly property int resolvedWidth: Math.min(cardWidth, screen.width - gap * 2)
    readonly property int resolvedHeight: Math.min(contentHeight + cardPadding * 2, Math.min(maxCardHeight, screenMaxHeight))

    readonly property int cardX: {
        if (centerOnBar)
            return Math.round((screen.width - resolvedWidth) / 2)
        const mapped = bar.contentItem.mapFromItem(anchorItem, anchorItem.width / 2, 0)
        const ideal = mapped.x - resolvedWidth / 2
        return Math.round(Math.max(gap, Math.min(ideal, screen.width - resolvedWidth - gap)))
    }

    screen: bar.screen
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    visible: open || card.opacity > 0
    color: "transparent"

    WlrLayershell.namespace: "wm-bar-popup"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: !open
        ? WlrKeyboardFocus.None
        : (focusPrimed ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand)
    exclusionMode: ExclusionMode.Ignore

    // Exclude the top bar strip so clicking another bar widget switches directly to it.
    mask: Region {
        x: 0
        y: bar.barHeight
        width: root.width
        height: root.open ? Math.max(0, root.height - bar.barHeight) : 0
    }

    Timer {
        id: focusPrimeTimer
        interval: 40
        onTriggered: root.focusPrimed = false
    }

    onOpenChanged: {
        if (open) {
            bar.requestPopup(owner)
            flick.contentY = 0
            focusPrimed = true
            focusPrimeTimer.restart()
            keyTrap.forceActiveFocus()
        } else {
            focusPrimed = false
            focusPrimeTimer.stop()
            bar.releasePopup(owner)
        }
    }

    MouseArea {
        anchors.fill: parent
        enabled: root.open
        onPressed: owner.close()
    }

    Rectangle {
        id: card

        x: root.cardX
        y: bar.barHeight + root.gap
        width: root.resolvedWidth
        height: root.resolvedHeight
        color: Local.Theme.background
        border.width: Local.Theme.borderWidth
        border.color: Local.Theme.accent

        property real shown: root.open ? 1 : 0
        Behavior on shown {
            NumberAnimation {
                duration: root.open ? 150 : 100
                easing.type: Easing.OutCubic
            }
        }

        opacity: shown
        scale: 0.97 + 0.03 * shown
        transformOrigin: Item.Top

        // Swallow clicks inside the card so the backdrop MouseArea doesn't close it.
        MouseArea {
            anchors.fill: parent
        }

        FocusScope {
            id: keyTrap
            anchors.fill: parent
            focus: true

            Keys.onEscapePressed: function(event) {
                owner.close()
                event.accepted = true
            }

            Flickable {
                id: flick
                anchors.fill: parent
                anchors.margins: root.cardPadding
                contentWidth: width
                contentHeight: root.contentHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                interactive: contentHeight > height

                Item {
                    id: contentHolder
                    width: flick.width
                    height: root.contentHeight
                }
            }
        }
    }
}
