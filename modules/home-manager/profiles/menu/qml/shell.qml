import QtQuick
import Quickshell
import Quickshell.Io

ShellRoot {
    id: root

    MenuWindow {
        id: menuWindow
    }

    IpcHandler {
        target: "menu"

        function toggle(route: string): void {
            menuWindow.toggle(route)
        }

        function open(route: string): void {
            menuWindow.openAt(route)
        }

        function close(): void {
            menuWindow.close()
        }
    }
}
