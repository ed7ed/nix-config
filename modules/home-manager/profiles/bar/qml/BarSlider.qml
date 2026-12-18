import QtQuick
import "." as Local

Item {
    id: root

    property real value: 0
    property real from: 0
    property real to: 1
    property bool muted: false
    readonly property bool dragging: dragArea.pressed

    signal moved(real newValue)

    implicitWidth: 180
    implicitHeight: 20

    readonly property real fraction: Math.max(0, Math.min(1, (value - from) / Math.max(0.0001, to - from)))

    function setFromX(mouseX) {
        const ratio = Math.max(0, Math.min(1, mouseX / Math.max(1, width)))
        moved(from + ratio * (to - from))
    }

    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: 4
        color: Local.Theme.surface

        Rectangle {
            width: parent.width * root.fraction
            height: parent.height
            color: root.muted ? Local.Theme.muted : Local.Theme.accent
        }
    }

    Rectangle {
        x: Math.round(root.fraction * (root.width - width))
        anchors.verticalCenter: parent.verticalCenter
        width: 10
        height: 12
        color: root.muted ? Local.Theme.muted : Local.Theme.foreground
    }

    MouseArea {
        id: dragArea
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onPressed: function(mouse) { root.setFromX(mouse.x) }
        onPositionChanged: function(mouse) {
            if (pressed)
                root.setFromX(mouse.x)
        }
        onWheel: function(wheel) {
            const step = (root.to - root.from) * 0.05
            const next = root.value + (wheel.angleDelta.y > 0 ? step : -step)
            root.moved(Math.max(root.from, Math.min(root.to, next)))
        }
    }
}
