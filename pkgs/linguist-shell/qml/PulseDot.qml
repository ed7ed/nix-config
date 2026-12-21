// Status indicator dot with optional pulsing halo.
pragma ComponentBehavior: Bound

import QtQuick
import "." as Local

Item {
    id: root

    property bool pulsing: false
    property real size: 14
    property color color: Local.Theme.pending

    width: size
    height: size

    Rectangle {
        visible: root.pulsing
        anchors.centerIn: parent
        width: root.size
        height: root.size
        radius: root.size / 2
        color: Local.Theme.pending

        SequentialAnimation on opacity {
            running: root.pulsing
            loops: Animation.Infinite
            NumberAnimation { from: 0.45; to: 0.08; duration: 750; easing.type: Easing.InOutSine }
            NumberAnimation { from: 0.08; to: 0.45; duration: 750; easing.type: Easing.InOutSine }
        }
    }

    Rectangle {
        anchors.centerIn: parent
        width: root.size / 2
        height: root.size / 2
        radius: root.size / 4
        color: root.color
    }
}
