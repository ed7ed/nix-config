// Reusable multiline text editor used for both empty-selection input and prompt editing.
pragma ComponentBehavior: Bound

import QtQuick
import "." as Local

Column {
    id: root

    property bool showHeader: true
    property string headerText: ""
    property string placeholderText: ""
    property string submitRestLabel: " run"
    property string cancelRestLabel: " back"
    property real minBoxHeight: 52
    property real maxBoxHeight: 140

    property bool allowTranslateShortcut: false

    signal submitted(string content)
    signal translateSubmitted(string content)
    signal cancelled()

    spacing: 8

    function activate(initialText) {
        input.text = initialText;
        input.forceActiveFocus();
        input.cursorPosition = input.length;
    }

    function insertNewline() {
        input.insert(input.cursorPosition, "\n");
    }

    function submitCurrent() {
        if (input.text.trim().length > 0) {
            root.submitted(input.text);
        }
    }

    function submitTranslate() {
        if (input.text.trim().length > 0) {
            root.translateSubmitted(input.text);
        }
    }

    Item {
        visible: root.showHeader
        width: parent.width
        height: 18

        Text {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            text: root.headerText
            font.family: Local.Theme.fontFamily
            font.pixelSize: Local.Theme.fontSize - 1
            font.weight: Font.DemiBold
            color: Local.Theme.accent
        }

        Local.KeyHints {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            items: [
                { action: "run",  keyLabel: "enter",       restLabel: root.submitRestLabel },
                { action: "line", keyLabel: "shift+enter", restLabel: " line" },
                { action: "back", keyLabel: "esc",         restLabel: root.cancelRestLabel }
            ]
            onTriggered: function(act) {
                if (act === "run") root.submitCurrent();
                else if (act === "line") root.insertNewline();
                else if (act === "back") root.cancelled();
            }
        }
    }

    Rectangle {
        width: parent.width
        height: Math.min(root.maxBoxHeight, Math.max(root.minBoxHeight, input.contentHeight + 16))
        radius: 8
        color: Local.Theme.surface
        border.width: Local.Theme.borderWidth
        border.color: Local.Theme.accent

        Flickable {
            id: editFlick
            anchors.fill: parent
            anchors.margins: 8
            contentWidth: width
            contentHeight: input.contentHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            function ensureVisible(rect) {
                if (contentY >= rect.y) {
                    contentY = rect.y;
                } else if (contentY + height <= rect.y + rect.height) {
                    contentY = rect.y + rect.height - height;
                }
            }

            Text {
                visible: input.length === 0 && root.placeholderText.length > 0
                width: editFlick.width
                text: root.placeholderText
                wrapMode: Text.Wrap
                font.family: Local.Theme.fontFamily
                font.pixelSize: Local.Theme.fontSize
                color: Local.Theme.muted
            }

            TextEdit {
                id: input
                width: editFlick.width
                height: Math.max(editFlick.height, paintedHeight)
                wrapMode: TextEdit.Wrap
                selectByMouse: true
                font.family: Local.Theme.fontFamily
                font.pixelSize: Local.Theme.fontSize
                color: Local.Theme.foreground
                selectionColor: Local.Theme.selectionBg
                selectedTextColor: Local.Theme.selectionFg

                onCursorRectangleChanged: editFlick.ensureVisible(cursorRectangle)

                Keys.onPressed: function(event) {
                    if (event.key === Qt.Key_Escape) {
                        event.accepted = true;
                        root.cancelled();
                        return;
                    }
                    if (root.allowTranslateShortcut
                            && (event.modifiers & Qt.ControlModifier)
                            && (event.key === Qt.Key_T || event.nativeScanCode === 28)) {
                        event.accepted = true;
                        root.submitTranslate();
                        return;
                    }
                    const isEnter = event.key === Qt.Key_Return || event.key === Qt.Key_Enter;
                    if (isEnter && !(event.modifiers & Qt.ShiftModifier)) {
                        event.accepted = true;
                        root.submitCurrent();
                    }
                }
            }
        }
    }
}
