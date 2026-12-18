import QtQuick
import Quickshell
import "." as Local

PopupWindow {
    id: root

    required property PanelWindow bar
    property Item anchorItem: null
    property string text: ""

    visible: anchorItem !== null && text !== "" && bar.activePopup === null
    color: "transparent"
    implicitWidth: label.implicitWidth + 16
    implicitHeight: label.implicitHeight + 10

    anchor {
        window: bar
        adjustment: PopupAdjustment.Slide
        edges: Edges.Top | Edges.Left
        gravity: Edges.Bottom | Edges.Right
        rect.width: 1
        rect.height: 1

        onAnchoring: {
            if (!root.anchorItem)
                return
            const mapped = bar.contentItem.mapFromItem(root.anchorItem, root.anchorItem.width / 2, bar.barHeight + 6)
            root.anchor.rect.x = Math.round(Math.max(6, Math.min(mapped.x - root.implicitWidth / 2, bar.width - root.implicitWidth - 6)))
            root.anchor.rect.y = Math.round(mapped.y)
        }
    }

    Rectangle {
        anchors.fill: parent
        color: Local.Theme.background
        border.width: 1
        border.color: Local.Theme.border

        BarText {
            id: label
            anchors.centerIn: parent
            text: root.text
            font.pixelSize: Local.Theme.fontSizeSmall
        }
    }
}
