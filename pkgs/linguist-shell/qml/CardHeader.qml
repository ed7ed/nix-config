// Top bar of the expanded popup card displaying active title, diff summary, and key hints.
pragma ComponentBehavior: Bound

import QtQuick
import "." as Local

Item {
    id: root

    required property Local.Backend backend
    signal actionTriggered(string action)

    readonly property bool isUnchanged: backend.uiState === "unchanged"
    readonly property bool isReadOnly: isUnchanged || backend.uiState === "speak"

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
        if (b.canTranslate) list.push(hint("translate", "t", b.isCheck ? "ranslate" : "check"));
        if (b.isCheck) {
            if (!root.isReadOnly) list.push(hint("diff", "d", "iff"));
            list.push(hint("edit", "e", "dit"));
        }
        if (b.canReset) list.push(hint("reset", "r", "eset"));
        list.push(hint("quit", "q", "uit"));
        return list;
    }

    readonly property var inputHints: {
        const mode = root.backend.initialMode;
        const submitLabel = mode === "translate" ? " translate" : mode === "speak" ? " speak" : " check";
        const list = [hint("check", "enter", submitLabel)];
        if (root.backend.canTranslate && mode !== "translate") {
            list.push(hint("input-translate", "ctrl+t", " translate"));
        }
        if (root.backend.canSpeakInput) {
            list.push(hint("input-speak", "ctrl+s", root.backend.isSpeaking ? " stop" : " speak"));
        }
        list.push(hint("newline", "shift+enter", " line"), hint("quit", "esc", " quit"));
        return list;
    }

    height: 20

    Row {
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8

        Local.PulseDot {
            anchors.verticalCenter: parent.verticalCenter
            pulsing: root.backend.isBuffering
            color: root.backend.isBuffering ? Local.Theme.pending
                 : root.isUnchanged         ? Local.Theme.saved
                 :                            Local.Theme.accent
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
            visible: !root.backend.isInputting
                && (root.backend.isBuffering || (root.backend.isCheck && root.backend.hasPreviewRows && !root.backend.isSpeakMode))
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
