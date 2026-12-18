// Scrollable diff renderer supporting per-line and inline per-word html spans.
pragma ComponentBehavior: Bound

import QtQuick
import "." as Local

Item {
    id: root

    property var rows: []
    readonly property bool showGutter: rows.some(function(r) { return r.kind !== "context"; })
    property real maxViewHeight: Local.Theme.widgetMaxHeight

    implicitHeight: Math.min(Math.max(22, diffColumn.implicitHeight), maxViewHeight)

    function scrollBy(delta) {
        const maxY = Math.max(0, flick.contentHeight - flick.height);
        flick.contentY = Math.max(0, Math.min(maxY, flick.contentY + delta));
    }

    function pageBy(factor) {
        scrollBy(flick.height * factor);
    }

    function resetScroll() {
        flick.contentY = 0;
    }

    function ensureRowVisible(index) {
        const item = rowRepeater.itemAt(index);
        if (!item) return;
        const pad = 12;
        if (item.y < flick.contentY + pad) {
            flick.contentY = Math.max(0, item.y - pad);
        } else if (item.y + item.height > flick.contentY + flick.height - pad) {
            flick.contentY = Math.min(
                Math.max(0, flick.contentHeight - flick.height),
                item.y + item.height - flick.height + pad
            );
        }
    }

    Flickable {
        id: flick
        anchors.fill: parent
        contentWidth: width
        contentHeight: diffColumn.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: diffColumn
            width: flick.width - (scrollTrack.visible ? 8 : 0)
            spacing: 2

            Repeater {
                id: rowRepeater
                model: root.rows

                Rectangle {
                    id: rowBox
                    required property var modelData

                    readonly property bool isAdd: modelData.kind === "add"
                    readonly property bool isDel: modelData.kind === "delete"
                    readonly property bool isWord: modelData.kind === "word"
                    readonly property color accentColor:
                        isAdd  ? Local.Theme.diffAddFg
                      : isDel  ? Local.Theme.diffDelFg
                      : isWord ? Local.Theme.accent
                      :          Local.Theme.muted

                    width: diffColumn.width
                    height: Math.max(20, bodyText.implicitHeight + 6)
                    radius: 4
                    color: isAdd  ? Local.Theme.diffAddBg
                         : isDel  ? Local.Theme.diffDelBg
                         : isWord ? Local.Theme.surface
                         :          "transparent"

                    Rectangle {
                        visible: rowBox.isAdd || rowBox.isDel || rowBox.isWord
                        width: 3
                        radius: 1.5
                        anchors { top: parent.top; bottom: parent.bottom; left: parent.left }
                        color: rowBox.accentColor
                    }

                    Text {
                        visible: root.showGutter
                        x: 9
                        y: 3
                        width: 12
                        text: rowBox.modelData.sign
                        font.family: Local.Theme.fontFamily
                        font.pixelSize: Local.Theme.fontSize
                        font.weight: Font.Bold
                        color: rowBox.accentColor
                    }

                    Text {
                        id: bodyText
                        x: root.showGutter ? 23 : 2
                        y: 3
                        width: Math.max(40, parent.width - (root.showGutter ? 32 : 4))
                        textFormat: Text.RichText
                        wrapMode: Text.Wrap
                        font.family: Local.Theme.fontFamily
                        font.pixelSize: Local.Theme.fontSize
                        color: rowBox.isAdd ? Local.Theme.diffAddText
                             : rowBox.isDel ? Local.Theme.diffDelText
                             :                Local.Theme.foreground
                        text: rowBox.modelData.html
                    }
                }
            }
        }
    }

    Rectangle {
        id: scrollTrack
        visible: flick.contentHeight > flick.height + 1
        width: 3
        radius: 1.5
        anchors {
            top: parent.top
            bottom: parent.bottom
            right: parent.right
        }
        color: Local.Theme.surface

        Rectangle {
            width: parent.width
            radius: parent.radius
            color: Local.Theme.muted
            height: Math.max(16, parent.height * (flick.height / Math.max(1, flick.contentHeight)))
            y: (parent.height - height) * (flick.contentY / Math.max(1, flick.contentHeight - flick.height))
        }
    }
}
