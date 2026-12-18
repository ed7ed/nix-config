import QtQuick
import Quickshell
import Quickshell.Io
import "." as Local

BarButton {
    id: root

    required property ShellRoot shellRoot
    property bool reveal: false
    property bool silenced: false
    property bool revealHeld: false

    text: "󰂛"
    textColor: silenced ? Local.Theme.urgent : Local.Theme.foreground
    contentOpacity: silenced ? 1.0 : (hovered ? 0.9 : (reveal || revealHeld ? 0.5 : 0.25))
    tooltipText: silenced ? "Allow notifications" : "Silence notifications"

    Behavior on contentOpacity {
        NumberAnimation {
            duration: 140
            easing.type: Easing.OutCubic
        }
    }

    onPressed: function(btn) {
        if (btn === Qt.LeftButton)
            bar.runArgv(["wm-toggle-notification-silencing"])
    }

    onRevealChanged: {
        if (reveal) {
            holdTimer.stop()
            revealHeld = true
        } else {
            holdTimer.restart()
        }
    }

    Component.onCompleted: probe.running = true

    Timer {
        id: holdTimer
        interval: 250
        onTriggered: root.revealHeld = false
    }

    Connections {
        target: shellRoot
        function onDndRefreshRequested() {
            if (!probe.running)
                probe.running = true
        }
    }

    Process {
        id: probe
        command: ["makoctl", "mode"]
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: root.silenced = text.indexOf("do-not-disturb") !== -1
        }
    }
}
