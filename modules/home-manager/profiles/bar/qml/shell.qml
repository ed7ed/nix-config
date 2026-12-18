import QtQuick
import Quickshell
import Quickshell.Io

ShellRoot {
    id: root

    property bool barHidden: false
    signal dndRefreshRequested()
    signal panelToggleRequested(string name)

    IpcHandler {
        target: "bar"

        function toggle(): void {
            root.barHidden = !root.barHidden
        }

        function refreshDnd(): void {
            root.dndRefreshRequested()
        }

        function togglePanel(name: string): void {
            root.panelToggleRequested(name)
        }
    }

    Variants {
        model: Quickshell.screens

        BarSurface {
            required property var modelData
            screen: modelData
            shellRoot: root
        }
    }
}
