import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import "." as Local

PanelWindow {
    id: surface

    required property ShellRoot shellRoot

    readonly property var monitor: Hyprland.monitorFor(screen)
    readonly property int barHeight: Local.Theme.barHeight

    property var activePopup: null
    property Item tooltipTarget: null
    property string tooltipText: ""

    function requestPopup(owner) {
        if (activePopup && activePopup !== owner)
            activePopup.close()
        activePopup = owner
        hideTooltip()
    }

    function releasePopup(owner) {
        if (activePopup === owner)
            activePopup = null
    }

    function showTooltip(target, text) {
        if (!text || activePopup) {
            hideTooltip()
            return
        }
        tooltipTarget = target
        tooltipText = text
    }

    function hideTooltip(target) {
        if (target && tooltipTarget !== target)
            return
        tooltipTarget = null
        tooltipText = ""
    }

    function runArgv(argv) {
        Quickshell.execDetached(argv)
    }

    anchors {
        top: true
        left: true
        right: true
    }

    visible: !shellRoot.barHidden
    implicitHeight: barHeight
    color: Local.Theme.background

    WlrLayershell.namespace: "wm-bar"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    exclusionMode: shellRoot.barHidden ? ExclusionMode.Ignore : ExclusionMode.Auto

    Connections {
        target: shellRoot
        function onPanelToggleRequested(name) {
            if (!surface.monitor || !surface.monitor.focused)
                return
            const panels = {
                clock: clockWidget,
                weather: weatherWidget,
                bluetooth: bluetoothWidget,
                audio: audioWidget,
                battery: batteryWidget
            }
            const target = panels[name]
            if (target)
                target.toggle()
        }
    }

    // Left: nix logo + workspaces.
    Row {
        anchors.left: parent.left
        anchors.leftMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2

        NixLogo { bar: surface }
        Workspaces { bar: surface }
    }

    // Center: clock anchored dead-center; DND indicator to its left, weather to its right.
    DndIndicator {
        anchors.right: centerBox.left
        anchors.rightMargin: 4
        anchors.verticalCenter: parent.verticalCenter
        bar: surface
        shellRoot: surface.shellRoot
        reveal: clockWidget.hovered
    }

    Item {
        id: centerBox
        anchors.centerIn: parent
        implicitWidth: clockWidget.implicitWidth
        implicitHeight: surface.barHeight

        ClockWidget {
            id: clockWidget
            anchors.centerIn: parent
            bar: surface
        }
    }

    WeatherWidget {
        id: weatherWidget
        anchors.left: centerBox.right
        anchors.leftMargin: 4
        anchors.verticalCenter: parent.verticalCenter
        bar: surface
        online: wifiWidget.online
    }

    // Right: tray, keyboard layout, bluetooth, wifi, audio, cpu, battery.
    Row {
        anchors.right: parent.right
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2

        TrayWidget { bar: surface }
        KeyboardLayout { bar: surface }
        BluetoothWidget { id: bluetoothWidget; bar: surface }
        WifiWidget { id: wifiWidget; bar: surface }
        AudioWidget { id: audioWidget; bar: surface }
        CpuWidget { bar: surface }
        BatteryWidget { id: batteryWidget; bar: surface }
    }

    Tooltip {
        bar: surface
        anchorItem: surface.tooltipTarget
        text: surface.tooltipText
    }
}
