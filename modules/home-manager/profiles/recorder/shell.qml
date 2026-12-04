import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "." as Local

ShellRoot {
    PanelWindow {
        id: panel

        property string recorderState: "recording"
        property int elapsedSec: 0
        property bool shown: false
        property bool closing: false

        readonly property bool isRecording: recorderState === "recording"
        readonly property bool isSaved: recorderState === "saved"
        readonly property color stateColor:
            isSaved ? Local.Theme.saved : Local.Theme.recording

        readonly property string statePath: {
            const custom = Quickshell.env("WM_RECORDER_STATE_FILE");
            if (custom && custom.length > 0) return custom;
            const xdg = Quickshell.env("XDG_RUNTIME_DIR") || "/run/user/1000";
            return xdg + "/wm-recorder/state";
        }

        function formatDuration(s) {
            const mins = Math.floor(s / 60);
            const secs = s % 60;
            return (mins < 10 ? "0" : "") + mins + ":" + (secs < 10 ? "0" : "") + secs;
        }

        anchors.bottom: true
        margins.bottom: 36
        implicitWidth: 340
        implicitHeight: 68
        color: "transparent"

        WlrLayershell.namespace: "wm-recorder-osd"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        exclusionMode: ExclusionMode.Ignore

        mask: Region {
            intersection: Intersection.Subtract
            x: 0
            y: 0
            width: panel.width
            height: panel.height
        }

        Component.onCompleted: shown = true

        FileView {
            path: panel.statePath
            watchChanges: true
            printErrors: false

            onLoaded: {
                const next = (text() || "").trim();
                if (!next || next === panel.recorderState) return;
                panel.recorderState = next;
                if (next !== "recording") {
                    closeDelayTimer.interval = next === "saved" ? 1400 : 1800;
                    closeDelayTimer.restart();
                }
            }

            onFileChanged: reload()
        }

        Timer {
            interval: 1000
            repeat: true
            running: panel.isRecording && !panel.closing
            onTriggered: panel.elapsedSec += 1
        }

        Timer {
            id: closeDelayTimer
            repeat: false
            onTriggered: {
                panel.closing = true;
                quitTimer.restart();
            }
        }

        Timer {
            id: quitTimer
            interval: 220
            repeat: false
            onTriggered: Qt.quit()
        }

        Rectangle {
            id: pill
            anchors.centerIn: parent
            width: contentRow.implicitWidth + 32
            height: 44
            radius: height / 2
            color: Local.Theme.background
            border.width: 1.5
            border.color: Qt.rgba(panel.stateColor.r, panel.stateColor.g, panel.stateColor.b, 0.75)

            opacity: panel.closing ? 0.0 : (panel.shown ? 1.0 : 0.0)
            scale: panel.closing ? 0.94 : (panel.shown ? 1.0 : 0.92)
            transform: Translate {
                y: panel.closing ? 10 : (panel.shown ? 0 : 12)
                Behavior on y { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
            }

            Behavior on width { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
            Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
            Behavior on border.color { ColorAnimation { duration: 180 } }

            Row {
                id: contentRow
                anchors.centerIn: parent
                spacing: 10

                // Pulsing rec beacon while recording, checkmark/alert once stopped.
                Item {
                    width: 18
                    height: 18
                    anchors.verticalCenter: parent.verticalCenter

                    Rectangle {
                        visible: panel.isRecording
                        anchors.centerIn: parent
                        width: 18
                        height: 18
                        radius: 9
                        color: Local.Theme.recording

                        SequentialAnimation on opacity {
                            running: panel.isRecording
                            loops: Animation.Infinite
                            NumberAnimation { from: 0.45; to: 0.08; duration: 750; easing.type: Easing.InOutSine }
                            NumberAnimation { from: 0.08; to: 0.45; duration: 750; easing.type: Easing.InOutSine }
                        }
                    }

                    Rectangle {
                        visible: panel.isRecording
                        anchors.centerIn: parent
                        width: 9
                        height: 9
                        radius: 4.5
                        color: Local.Theme.recording
                    }

                    Text {
                        visible: !panel.isRecording
                        anchors.centerIn: parent
                        text: panel.isSaved ? "󰄬" : "󰀨"
                        font.family: Local.Theme.fontFamily
                        font.pixelSize: 16
                        color: panel.stateColor
                    }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: panel.isRecording ? "Recording"
                        : panel.isSaved     ? "Saved & copied"
                        :                     "Recording failed"
                    font.family: Local.Theme.fontFamily
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    color: Local.Theme.foreground
                }

                Text {
                    visible: panel.isRecording || panel.isSaved
                    anchors.verticalCenter: parent.verticalCenter
                    text: "· " + panel.formatDuration(panel.elapsedSec)
                    font.family: Local.Theme.fontFamily
                    font.pixelSize: 13
                    color: Local.Theme.muted
                }
            }
        }
    }
}
