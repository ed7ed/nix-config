import QtQuick
import Quickshell
import Quickshell.Io
import "." as Local

BarButton {
    id: root

    property int cpuPercent: 0
    property string memText: ""
    property real prevIdle: 0
    property real prevTotal: 0

    text: "󰍛"
    tooltipText: "CPU " + cpuPercent + "%" + (memText ? ("  ·  RAM " + memText) : "")

    onPressed: function(btn) {
        if (btn === Qt.LeftButton)
            bar.runArgv(["wm-launch-or-focus-tui", "btop"])
        else if (btn === Qt.RightButton)
            bar.runArgv(["wm-terminal"])
    }

    FileView {
        id: statFile
        path: "/proc/stat"
        printErrors: false
        onLoaded: {
            const line = text().split("\n")[0] || ""
            const nums = line.trim().split(/\s+/).slice(1).map(Number)
            if (nums.length < 4)
                return
            const idle = nums[3] + (nums[4] || 0)
            let total = 0
            for (let i = 0; i < nums.length; i++)
                total += nums[i]
            if (root.prevTotal > 0 && total > root.prevTotal) {
                const diffTotal = total - root.prevTotal
                const diffIdle = idle - root.prevIdle
                root.cpuPercent = Math.round(100 * (1 - diffIdle / diffTotal))
            }
            root.prevIdle = idle
            root.prevTotal = total
        }
    }

    FileView {
        id: memFile
        path: "/proc/meminfo"
        printErrors: false
        onLoaded: {
            const t = text()
            const totalM = t.match(/^MemTotal:\s+(\d+)/m)
            const availM = t.match(/^MemAvailable:\s+(\d+)/m)
            if (!totalM || !availM)
                return
            const totalGb = parseInt(totalM[1], 10) / 1048576
            const usedGb = (parseInt(totalM[1], 10) - parseInt(availM[1], 10)) / 1048576
            root.memText = usedGb.toFixed(1) + " / " + totalGb.toFixed(1) + " GiB"
        }
    }

    Timer {
        interval: 5000
        repeat: true
        running: true
        onTriggered: {
            statFile.reload()
            memFile.reload()
        }
    }
}
