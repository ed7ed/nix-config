import QtQuick
import Quickshell
import Quickshell.Io
import "." as Local

Item {
    id: root

    required property PanelWindow bar
    property bool online: false
    property bool opened: false
    property var report: null
    property string city: Local.Theme.weatherCity
    property string lat: Local.Theme.weatherLat
    property string lon: Local.Theme.weatherLon
    property int retryAttempt: 0
    property double lastSuccessMs: 0

    readonly property bool hasCoords: lat !== "" && lon !== ""

    visible: report !== null
    implicitWidth: report !== null ? button.implicitWidth : 0
    implicitHeight: bar.barHeight

    onOnlineChanged: {
        if (!online)
            return
        retryAttempt = 0
        if (report === null || (Date.now() - lastSuccessMs) >= 60000)
            refresh()
    }

    function toggle() { if (opened) close(); else open() }
    function open() { opened = true; refresh() }
    function close() { opened = false }

    function clearRetry() {
        retryTimer.stop()
        retryAttempt = 0
    }

    function scheduleRetry() {
        if (retryTimer.running)
            return
        if (!online && report !== null)
            return
        const delays = [3000, 6000, 15000, 30000, 60000]
        retryTimer.interval = delays[Math.min(retryAttempt, delays.length - 1)]
        retryAttempt++
        retryTimer.restart()
    }

    function refresh() {
        retryTimer.stop()
        if (hasCoords) fetchForecast()
        else if (!geoProc.running) geoProc.running = true
    }

    function fetchForecast() {
        if (!hasCoords || forecastProc.running)
            return
        retryTimer.stop()
        const url = "https://api.open-meteo.com/v1/forecast"
            + "?latitude=" + encodeURIComponent(lat)
            + "&longitude=" + encodeURIComponent(lon)
            + "&current=temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,wind_speed_10m,is_day"
            + "&daily=weather_code,temperature_2m_max,temperature_2m_min,sunrise,sunset"
            + "&forecast_days=5&timezone=auto"
        forecastProc.command = ["curl", "-fsS", "--max-time", "8", "-A", "nix-wm-bar", url]
        forecastProc.running = true
    }

    function wmoInfo(code, isDay) {
        if (code === 0) return { icon: isDay ? "" : "", desc: "Clear" }
        if (code === 1) return { icon: isDay ? "" : "", desc: "Mostly clear" }
        if (code === 2) return { icon: isDay ? "" : "", desc: "Partly cloudy" }
        if (code === 3) return { icon: "", desc: "Overcast" }
        if (code === 45 || code === 48) return { icon: "", desc: "Fog" }
        if (code >= 51 && code <= 57) return { icon: isDay ? "" : "", desc: "Drizzle" }
        if (code >= 61 && code <= 67) return { icon: "", desc: "Rain" }
        if (code >= 71 && code <= 77) return { icon: "", desc: "Snow" }
        if (code >= 80 && code <= 82) return { icon: "", desc: "Showers" }
        if (code === 85 || code === 86) return { icon: "", desc: "Snow showers" }
        if (code >= 95) return { icon: "", desc: "Thunderstorm" }
        return { icon: "", desc: "Cloudy" }
    }

    function shortDay(isoDate, idx) {
        if (idx === 0) return "Today"
        const p = isoDate.split("-")
        return Qt.formatDate(new Date(Number(p[0]), Number(p[1]) - 1, Number(p[2]), 12), "ddd")
    }

    Component.onCompleted: refresh()

    Timer {
        interval: 900000
        repeat: true
        running: true
        onTriggered: root.refresh()
    }

    Timer {
        id: retryTimer
        repeat: false
        onTriggered: root.refresh()
    }

    Process {
        id: geoProc
        command: ["curl", "-fsS", "--max-time", "6", "https://get.geojs.io/v1/ip/geo.json"]
        onExited: function(exitCode) {
            if (exitCode !== 0)
                root.scheduleRetry()
        }
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                try {
                    const data = JSON.parse(text)
                    if (data.latitude && data.longitude) {
                        root.lat = String(data.latitude)
                        root.lon = String(data.longitude)
                        root.city = String(data.city || "")
                        root.fetchForecast()
                        return
                    }
                } catch (e) {}
                root.scheduleRetry()
            }
        }
    }

    Process {
        id: forecastProc
        onExited: function(exitCode) {
            if (exitCode !== 0)
                root.scheduleRetry()
        }
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                try {
                    const data = JSON.parse(text)
                    const cur = data.current
                    const daily = data.daily
                    const nowInfo = root.wmoInfo(cur.weather_code, cur.is_day === 1)
                    const hm = function(iso) { const i = iso.indexOf("T"); return i !== -1 ? iso.slice(i + 1, i + 6) : "" }
                    const nextReport = {
                        icon: nowInfo.icon,
                        desc: nowInfo.desc,
                        temp: Math.round(cur.temperature_2m),
                        feels: Math.round(cur.apparent_temperature),
                        humidity: Math.round(cur.relative_humidity_2m),
                        wind: Math.round(cur.wind_speed_10m),
                        sunrise: hm(daily.sunrise[0]),
                        sunset: hm(daily.sunset[0]),
                        days: daily.time.map(function(t, i) {
                            const info = root.wmoInfo(daily.weather_code[i], true)
                            return {
                                day: root.shortDay(t, i),
                                icon: info.icon,
                                desc: info.desc,
                                hi: Math.round(daily.temperature_2m_max[i]),
                                lo: Math.round(daily.temperature_2m_min[i])
                            }
                        })
                    }
                    root.lastSuccessMs = Date.now()
                    root.clearRetry()
                    root.report = nextReport
                    return
                } catch (e) {}
                root.scheduleRetry()
            }
        }
    }

    BarButton {
        id: button
        anchors.fill: parent
        bar: root.bar
        text: root.report ? (root.report.icon + " " + root.report.temp + "°") : ""
        active: root.opened
        horizontalPadding: 7

        onPressed: function(btn) {
            if (btn === Qt.LeftButton) {
                root.toggle()
            } else if (btn === Qt.MiddleButton) {
                root.refresh()
            } else if (btn === Qt.RightButton && root.report) {
                const r = root.report
                const place = root.city ? (root.city + "  ·  ") : ""
                root.bar.runArgv(["notify-send", "-u", "low",
                    r.icon + "  " + place + r.temp + "°C  ·  " + r.desc + "  ·  Wind " + r.wind + " km/h"])
            }
        }
    }

    PopupCard {
        anchorItem: button
        bar: root.bar
        owner: root
        open: root.opened
        cardWidth: 320
        contentHeight: weatherCol.implicitHeight

        Column {
            id: weatherCol
            width: parent.width
            spacing: 12

            Row {
                width: parent.width
                spacing: 12

                BarText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.report ? root.report.icon : ""
                    color: Local.Theme.accent
                    font.pixelSize: 32
                }

                Column {
                    width: parent.width - 76
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    Row {
                        spacing: 8

                        BarText {
                            id: tempText
                            text: root.report ? (root.report.temp + "°C") : ""
                            font.pixelSize: Local.Theme.fontSize + 8
                            font.bold: true
                        }

                        BarText {
                            anchors.baseline: tempText.baseline
                            text: root.report ? root.report.desc : ""
                            color: Local.Theme.muted
                        }
                    }

                    BarText {
                        visible: root.city !== ""
                        text: root.city
                        color: Local.Theme.muted
                        font.pixelSize: Local.Theme.fontSizeSmall
                    }
                }

                ChipButton {
                    fixedWidth: 24
                    anchors.top: parent.top
                    text: "󰑐"
                    textColor: Local.Theme.muted
                    fontSize: Local.Theme.fontSize
                    onClicked: root.refresh()
                }
            }

            Grid {
                width: parent.width
                columns: 2
                rowSpacing: 4
                columnSpacing: 12

                Repeater {
                    model: root.report ? [
                        { k: "Feels like", v: root.report.feels + "°C" },
                        { k: "Wind", v: root.report.wind + " km/h" },
                        { k: "Humidity", v: root.report.humidity + "%" },
                        { k: "Sun", v: root.report.sunrise + " / " + root.report.sunset }
                    ] : []

                    Row {
                        required property var modelData
                        width: (weatherCol.width - 12) / 2
                        spacing: 6

                        BarText { text: modelData.k; color: Local.Theme.muted; font.pixelSize: Local.Theme.fontSizeSmall }
                        BarText { text: modelData.v; font.pixelSize: Local.Theme.fontSizeSmall }
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: 1
                color: Local.Theme.border
            }

            Column {
                width: parent.width
                spacing: 6

                Repeater {
                    model: root.report ? root.report.days : []

                    Row {
                        required property var modelData
                        width: parent.width
                        spacing: 8

                        BarText { width: 48; text: modelData.day; font.pixelSize: Local.Theme.fontSizeSmall }
                        BarText { width: 22; horizontalAlignment: Text.AlignHCenter; text: modelData.icon; color: Local.Theme.accent; font.pixelSize: Local.Theme.fontSize + 1 }
                        BarText { width: parent.width - 146; text: modelData.desc; color: Local.Theme.muted; font.pixelSize: Local.Theme.fontSizeSmall; elide: Text.ElideRight }
                        BarText { width: 60; horizontalAlignment: Text.AlignRight; text: modelData.lo + "° / " + modelData.hi + "°"; font.pixelSize: Local.Theme.fontSizeSmall }
                    }
                }
            }
        }
    }
}
