// Top bar of the expanded popup card displaying active title, diff summary, and key hints.
pragma ComponentBehavior: Bound

import QtQuick
import "." as Local

Item {
    id: root

    required property Local.Backend backend
    signal actionTriggered(string action)

    readonly property bool isUnchanged: backend.uiState === "unchanged"
    readonly property bool isReadOnly: isUnchanged || backend.uiState === "speech"

    function hint(action, keyLabel, restLabel) {
        return { action: action, keyLabel: keyLabel, restLabel: restLabel };
    }

    readonly property var previewHints: {
        const b = root.backend;
        const list = [];
        if (!root.isReadOnly) {
            if (b.canPaste) {
                list.push(hint("apply", "a", "pply"), hint("copy", "y", "ank"));
            } else {
                list.push(hint("copy", "a", "pply (copy)"));
            }
        }
        if (b.canSpeak) list.push(hint("speak", "s", b.isSpeaking ? "top" : "peak"));
        if (b.canTranslate) list.push(hint("translate", "t", b.isGrammar ? "ranslate" : "check"));
        if (b.isGrammar) {
            if (!root.isReadOnly) list.push(hint("diff", "d", "iff"));
            list.push(hint("edit", "e", "dit"));
        }
        list.push(hint("quit", "q", "uit"));
        return list;
    }

    readonly property var inputHints: {
        const mode = root.backend.initialMode;
        const submitLabel = mode === "translate" ? " translate" : mode === "speech" ? " speak" : " check";
        const list = [hint("check", "enter", submitLabel)];
        if (root.backend.canTranslate && mode !== "translate") {
            list.push(hint("input-translate", "ctrl+t", " translate"));
        }
        list.push(hint("newline", "shift+enter", " line"), hint("quit", "esc", " quit"));
        return list;
    }

    height: 20

    Row {
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8

        Item {
            width: 14
            height: 14
            anchors.verticalCenter: parent.verticalCenter

            Rectangle {
                visible: root.backend.isBuffering
                anchors.centerIn: parent
                width: 14
                height: 14
                radius: 7
                color: Local.Theme.pending

                SequentialAnimation on opacity {
                    running: root.backend.isBuffering
                    loops: Animation.Infinite
                    NumberAnimation { from: 0.45; to: 0.08; duration: 750; easing.type: Easing.InOutSine }
                    NumberAnimation { from: 0.08; to: 0.45; duration: 750; easing.type: Easing.InOutSine }
                }
            }

            Rectangle {
                anchors.centerIn: parent
                width: 7
                height: 7
                radius: 3.5
                color: root.backend.isBuffering ? Local.Theme.pending
                     : root.isUnchanged         ? Local.Theme.saved
                     :                            Local.Theme.accent
            }
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.backend.titleText
            font.family: Local.Theme.fontFamily
            font.pixelSize: Local.Theme.fontSize + 1
            font.weight: Font.DemiBold
            color: Local.Theme.foreground
        }

        Text {
            visible: root.backend.isGrammar
                && !root.backend.isInputting
                && (root.backend.isBuffering || (root.backend.hasPreviewRows && !root.backend.isSpeechMode))
            anchors.verticalCenter: parent.verticalCenter
            text: root.backend.isBuffering
                ? "· buffering..."
                : root.isUnchanged
                ? "· no changes needed"
                : ("· " + root.backend.changeCount
                    + (root.backend.changeCount === 1 ? " line" : " lines")
                    + " · " + root.backend.diffMode)
            font.family: Local.Theme.fontFamily
            font.pixelSize: Local.Theme.fontSize - 1
            color: root.backend.isBuffering ? Local.Theme.pending
                 : root.isUnchanged         ? Local.Theme.saved
                 :                            Local.Theme.muted
        }
    }

    Local.KeyHints {
        visible: !root.backend.isEditing
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        items: root.backend.isInputting ? root.inputHints : root.previewHints
        onTriggered: function(act) { root.actionTriggered(act); }
    }
}
