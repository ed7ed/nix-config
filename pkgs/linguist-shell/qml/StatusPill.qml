// Compact status pill for loading, minimal unchanged, and error states.
pragma ComponentBehavior: Bound

import QtQuick
import "." as Local

Row {
    id: root

    required property Local.Backend backend
    signal actionRequested(string action)

    readonly property bool isLoading: backend.uiState === "loading"
    readonly property bool isUnchanged: backend.uiState === "unchanged"

    spacing: 10

    Item {
        width: 16
        height: 16
        anchors.verticalCenter: parent.verticalCenter

        Local.PulseDot {
            visible: root.isLoading
            anchors.centerIn: parent
            pulsing: root.isLoading
            size: 16
        }

        Text {
            visible: !root.isLoading
            anchors.centerIn: parent
            text: root.isUnchanged ? "󰄬" : "󰀨"
            font.family: Local.Theme.fontFamily
            font.pixelSize: Local.Theme.fontSize + 3
            color: root.isUnchanged ? Local.Theme.saved : Local.Theme.error
        }
    }

    Text {
        anchors.verticalCenter: parent.verticalCenter
        width: root.backend.uiState === "error" ? Math.min(implicitWidth, 420) : implicitWidth
        elide: Text.ElideRight
        text: root.isLoading   ? (root.backend.titleText + "...")
            : root.isUnchanged ? "No changes needed"
            :                    root.backend.errorText
        font.family: Local.Theme.fontFamily
        font.pixelSize: Local.Theme.fontSize
        font.weight: Font.DemiBold
        color: Local.Theme.foreground
    }

    Text {
        anchors.verticalCenter: parent.verticalCenter
        text: "·"
        font.family: Local.Theme.fontFamily
        font.pixelSize: Local.Theme.fontSize
        color: Local.Theme.muted
    }

    Local.KeyHints {
        anchors.verticalCenter: parent.verticalCenter
        items: {
            const list = [];
            if (!root.isLoading && !root.isUnchanged) {
                list.push({ action: "retry", keyLabel: "r", restLabel: "etry" });
            }
            if (!root.isLoading && root.backend.isGrammar) {
                list.push({ action: "edit", keyLabel: "e", restLabel: "dit" });
            }
            list.push({ action: "quit", keyLabel: "q", restLabel: "uit" });
            return list;
        }
        onTriggered: function(act) { root.actionRequested(act); }
    }
}
