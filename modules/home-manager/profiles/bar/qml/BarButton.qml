import QtQuick
import Quickshell
import "." as Local

Item {
    id: root

    required property PanelWindow bar

    property string text: ""
    property color textColor: Local.Theme.foreground
    property int fontSize: Local.Theme.fontSize
    property int horizontalPadding: 7
    property int minWidth: 24
    property real contentOpacity: 1.0
    property bool active: false
    property string tooltipText: ""
    readonly property bool hovered: mouseArea.containsMouse

    signal pressed(int button)
    signal wheelMoved(int deltaY)

    implicitWidth: Math.max(minWidth, label.implicitWidth + horizontalPadding * 2)
    implicitHeight: bar.barHeight

    Rectangle {
        anchors.fill: parent
        color: mouseArea.containsMouse ? Local.Theme.hoverFill : "transparent"
    }

    Rectangle {
        visible: root.active
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.max(8, root.width - 8)
        height: 2
        color: Local.Theme.accent
    }

    BarText {
        id: label
        anchors.centerIn: parent
        text: root.text
        color: root.textColor
        opacity: root.contentOpacity
        font.pixelSize: root.fontSize
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        cursorShape: Qt.PointingHandCursor

        onEntered: if (root.tooltipText) bar.showTooltip(root, root.tooltipText)
        onExited: bar.hideTooltip(root)
        onClicked: function(mouse) { root.pressed(mouse.button) }
        onWheel: function(wheel) { root.wheelMoved(wheel.angleDelta.y) }
    }

    onTooltipTextChanged: if (mouseArea.containsMouse) bar.showTooltip(root, tooltipText)
}
