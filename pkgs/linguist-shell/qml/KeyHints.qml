// Interactive keybinding hint bar (for example: [a]pply  [e]dit  [q]uit).
pragma ComponentBehavior: Bound

import QtQuick
import "." as Local

Row {
    id: root

    property var items: []
    signal triggered(string action)

    spacing: 11

    Repeater {
        model: root.items

        Item {
            id: chip
            required property var modelData

            width: labelRow.implicitWidth
            height: labelRow.implicitHeight

            Row {
                id: labelRow
                spacing: 0

                Text {
                    text: "[" + chip.modelData.keyLabel + "]"
                    font.family: Local.Theme.fontFamily
                    font.pixelSize: Local.Theme.fontSize - 1
                    font.weight: Font.DemiBold
                    color: hoverArea.containsMouse ? Local.Theme.foreground : Local.Theme.accent
                }

                Text {
                    text: chip.modelData.restLabel
                    font.family: Local.Theme.fontFamily
                    font.pixelSize: Local.Theme.fontSize - 1
                    color: hoverArea.containsMouse ? Local.Theme.foreground : Local.Theme.muted
                }
            }

            MouseArea {
                id: hoverArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.triggered(chip.modelData.action)
            }
        }
    }
}
