import QtQuick
import "." as Local

Rectangle {
    id: root

    property string text: ""
    property color textColor: active ? Local.Theme.accent : Local.Theme.foreground
    property int fontSize: Local.Theme.fontSizeSmall
    property bool bold: false
    property bool active: false
    property int horizontalPadding: 6
    property int fixedWidth: 0

    signal clicked()

    implicitWidth: fixedWidth > 0 ? fixedWidth : label.implicitWidth + horizontalPadding * 2
    implicitHeight: 24
    color: active ? Local.Theme.selectedFill
        : (mouse.containsMouse ? Local.Theme.hoverFill : Local.Theme.surface)

    BarText {
        id: label
        anchors.centerIn: parent
        text: root.text
        color: root.textColor
        font.pixelSize: root.fontSize
        font.bold: root.bold
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
