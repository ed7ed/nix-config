import QtQuick
import Quickshell
import "." as Local

BarButton {
    text: "󱄅"
    fontSize: Local.Theme.fontSize + 2
    horizontalPadding: 7
    tooltipText: "About\nSuper + Ctrl + M"

    onPressed: function(button) {
        if (button === Qt.RightButton)
            bar.runArgv(["wm-launch-or-focus-tui", "btop"])
        else if (button === Qt.LeftButton)
            bar.runArgv(["wm-launch-about"])
    }
}
