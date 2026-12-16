// Top bar of the expanded popup card displaying active title, diff summary, and key hints.
pragma ComponentBehavior: Bound

import QtQuick
import "." as Local

Item {
    id: root

    required property Local.Backend backend
    signal actionTriggered(string action)

    readonly property bool isUnchanged: backend.uiState === "unchanged"

    readonly property var previewHints: {
        const b = root.backend;
        const list = [];
        if (!root.isUnchanged) {
            if (b.canPaste) {
                list.push({ action: "apply", keyLabel: "a", restLabel: "pply" });
                list.push({ action: "copy",  keyLabel: "y", restLabel: "ank" });
            } else {
                list.push({ action: "copy", keyLabel: "a", restLabel: "pply (copy)" });
            }
        }
        if (b.canSpeak) {
            list.push({ action: "speak", keyLabel: "s", restLabel: "peak" });
        }
        if (b.canTranslate) {
            list.push({
                action: "translate",
                keyLabel: "t",
                restLabel: b.activeAction === "translate" ? "check" : "ranslate"
            });
        }
        if (!root.isUnchanged) {
            list.push({ action: "diff", keyLabel: "d", restLabel: "iff" });
        }
        list.push({ action: "edit", keyLabel: "e", restLabel: "dit" });
        list.push({ action: "quit", keyLabel: "q", restLabel: "uit" });
        return list;
    }

    readonly property var inputHints: {
        const list = [ { action: "check", keyLabel: "enter", restLabel: " check" } ];
        if (root.backend.canTranslate) {
            list.push({ action: "input-translate", keyLabel: "ctrl+t", restLabel: " translate" });
        }
        list.push({ action: "newline", keyLabel: "shift+enter", restLabel: " line" });
        list.push({ action: "quit",    keyLabel: "esc",         restLabel: " quit" });
        return list;
    }

    height: 20

    Row {
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8

        Rectangle {
            width: 7
            height: 7
            radius: 3.5
            anchors.verticalCenter: parent.verticalCenter
            color: root.isUnchanged ? Local.Theme.saved : Local.Theme.accent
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
            visible: root.backend.hasPreviewRows && !root.backend.isInputting
            anchors.verticalCenter: parent.verticalCenter
            text: root.isUnchanged
                ? "· no changes needed"
                : ("· " + root.backend.changeCount
                    + (root.backend.changeCount === 1 ? " line" : " lines")
                    + " · " + root.backend.diffMode)
            font.family: Local.Theme.fontFamily
            font.pixelSize: Local.Theme.fontSize - 1
            color: root.isUnchanged ? Local.Theme.saved : Local.Theme.muted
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
