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
    readonly property color iconColor:
        isLoading   ? Local.Theme.pending
      : isUnchanged ? Local.Theme.saved
      :               Local.Theme.error

    spacing: 10

    Item {
        width: 16
        height: 16
        anchors.verticalCenter: parent.verticalCenter

        Rectangle {
            visible: root.isLoading
            anchors.centerIn: parent
            width: 16
            height: 16
            radius: 8
            color: Local.Theme.pending

            SequentialAnimation on opacity {
                running: root.isLoading
                loops: Animation.Infinite
                NumberAnimation { from: 0.45; to: 0.08; duration: 750; easing.type: Easing.InOutSine }
                NumberAnimation { from: 0.08; to: 0.45; duration: 750; easing.type: Easing.InOutSine }
            }
        }

        Rectangle {
            visible: root.isLoading
            anchors.centerIn: parent
            width: 8
            height: 8
            radius: 4
            color: Local.Theme.pending
        }

        Text {
            visible: !root.isLoading
            anchors.centerIn: parent
            text: root.isUnchanged ? "󰄬" : "󰀨"
            font.family: Local.Theme.fontFamily
            font.pixelSize: Local.Theme.fontSize + 3
            color: root.iconColor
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
        items: root.isLoading
            ? [ { action: "quit", keyLabel: "q", restLabel: "uit" } ]
            : root.isUnchanged
            ? [
                { action: "edit", keyLabel: "e", restLabel: "dit" },
                { action: "quit", keyLabel: "q", restLabel: "uit" }
              ]
            : [
                { action: "retry", keyLabel: "r", restLabel: "etry" },
                { action: "edit",  keyLabel: "e", restLabel: "dit" },
                { action: "quit",  keyLabel: "q", restLabel: "uit" }
              ]
        onTriggered: function(act) { root.actionRequested(act); }
    }
}
