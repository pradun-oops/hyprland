import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Window

Scope {
    id: root

    property string fontFamily: "Adwaita Sans"
    property string iconFontFamily: "Symbols Nerd Font, FiraCode Nerd Font, JetBrainsMono Nerd Font, sans-serif"

    property int savedMarginTop: 50
    property int savedMarginRight: 50

    property string userName: Quickshell.env("USER") || "User"

    FileView {
        id: posConfigFile
        path: Quickshell.env("HOME") + "/.config/quickshell/json/dashboard_pos.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                let raw = text().trim()
                if (!raw) return
                let data = JSON.parse(raw)
                if (data.marginTop !== undefined && !isNaN(data.marginTop)) {
                    root.savedMarginTop = Math.max(0, parseInt(data.marginTop))
                }
                if (data.marginRight !== undefined && !isNaN(data.marginRight)) {
                    root.savedMarginRight = Math.max(0, parseInt(data.marginRight))
                }
            } catch (e) {}
        }
    }

    function savePosition(top, right) {
        let validTop = Math.max(0, Math.round(top))
        let validRight = Math.max(0, Math.round(right))

        root.savedMarginTop = validTop
        root.savedMarginRight = validRight

        let jsonDir = Quickshell.env("HOME") + "/.config/quickshell/json"
        let jsonFile = jsonDir + "/dashboard_pos.json"
        let jsonTmp = jsonFile + ".tmp"
        let jsonStr = JSON.stringify({ marginTop: validTop, marginRight: validRight })

        let cmd = "mkdir -p '" + jsonDir + "' && printf '%s\\n' '" + jsonStr + "' > '" + jsonTmp + "' && mv '" + jsonTmp + "' '" + jsonFile + "'"
        Quickshell.execDetached(["bash", "-c", cmd])
    }

    property color themeBorder: "#ffb3af"
    property color themePrimary: "#ffb3af"
    property color themeText: "#FFFFFF"
    property color themeTextMuted: "#D4D4D8"

    property int themeRounding: 22
    property int themeBorderSize: 2
    property real themeBgAlpha: 0.25
    property bool animEnabled: true
    property int animDuration: 220

    property color themeBackground: "#0d0e11"
    property color themeSurface: Qt.rgba(0, 0, 0, 0.42)

    QtObject {
        id: animStyle
        property int base: root.animDuration > 0 ? Math.min(root.animDuration, 260) : 220
        property int enterDuration: Math.round(base * 1.35)
        property int exitDuration: Math.round(base * 1.05)
        property int animDuration: base
        property int morphDuration: Math.round(base * 1.25)
        property int fadeDuration: Math.round(base * 0.85)
        property int microDuration: Math.round(base * 0.65)
        property int scaleDuration: Math.round(base * 1.1)
        property var smoothEasing: Easing.OutQuint
        property var expoEasing: Easing.OutExpo
        property var exitEasing: Easing.OutQuint
    }

    function mixColor(c1, c2, ratio, alphaVal) {
        let col1 = Qt.color(c1)
        let col2 = Qt.color(c2)
        let r = col1.r * (1 - ratio) + col2.r * ratio
        let g = col1.g * (1 - ratio) + col2.g * ratio
        let b = col1.b * (1 - ratio) + col2.b * ratio
        return Qt.rgba(r, g, b, alphaVal)
    }

    property string currentHour: "00"
    property string currentMinute: "00"
    property string currentPeriod: "AM"
    property string currentDate: "Loading..."
    property string currentDay: "Monday"
    property string currentTimeExact: "00:00"

    property string weatherLat: "23.3441"
    property string weatherLon: "85.3096"

    property string currentWeatherIcon: "󰖐"
    property int currentWeatherTemp: 0
    property int currentWeatherFeelsLike: 0
    property string currentWeatherDesc: "Fetching..."
    property string currentWeatherHumidity: "--"
    property string currentWeatherWind: "--"
    property string currentWeatherPressure: "--"

    property int cpuPercent: 0
    property int ramPercent: 0
    property string ramUsedTotal: "0.0 / 0.0 GB"
    property int diskPercent: 0
    property int gpuPercent: 0

    property int cpuTemp: 0
    property int ramTemp: 0
    property int gpuTemp: 0
    property int diskTemp: 0

    property var prevCpuTimes: [0, 0]

    property var audioSinks: []
    property string currentSinkName: "Audio"
    property string currentSinkFullName: "Detecting audio..."
    property string currentSinkIcon: "󰕾"
    property string currentSinkId: ""

    Process {
        id: sysInfoProcess
        command: [
            "bash", "-c",
            "NAME=$(getent passwd $USER | cut -d: -f5 | cut -d, -f1); [ -z \"$NAME\" ] && NAME=$USER; echo \"$NAME\""
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    let fName = text.trim()
                    root.userName = fName !== "" ? fName : (Quickshell.env("USER") || "User")
                } catch (e) {}
            }
        }
    }

    function getSinkInfo(name, desc) {
        let raw = (desc || name || "").trim()
        let lower = raw.toLowerCase()

        let shortName = raw
        let icon = "󰕾"

        if (lower.indexOf("hdmi") !== -1 || lower.indexOf("displayport") !== -1 || lower.indexOf("acer") !== -1) {
            icon = "󰍹"
            shortName = "Monitor"
        } else if (lower.indexOf("headphone") !== -1 || lower.indexOf("headset") !== -1 || lower.indexOf("ear") !== -1 || lower.indexOf("buds") !== -1 || lower.indexOf("iem") !== -1 || lower.indexOf("usb") !== -1 || lower.indexOf("dac") !== -1 || lower.indexOf("type-c") !== -1) {
            icon = "󰋋"
            shortName = "IEMs"
        } else if (lower.indexOf("analog") !== -1 || lower.indexOf("speaker") !== -1 || lower.indexOf("built-in") !== -1 || lower.indexOf("pci") !== -1) {
            icon = "󰓃"
            shortName = "Speakers"
        } else {
            let words = raw.split(/\s+/)
            shortName = words.length > 2 ? words.slice(0, 2).join(" ") : raw
        }

        return { shortName: shortName, icon: icon }
    }

    Process {
        id: audioPollProcess
        command: ["bash", "-c", "def=$(pactl get-default-sink 2>/dev/null); pactl list sinks 2>/dev/null | awk -v d=\"$def\" '/Name:/ {n=$2} /Description:/ {sub(/^[ \t]*Description:[ \t]*/, \"\"); print n \"\\t\" $0 \"\\t\" (n==d?1:0)}'"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    let lines = text.trim().split("\n")
                    if (lines.length === 0) return
                    let sinks = []
                    for (let i = 0; i < lines.length; i++) {
                        let p = lines[i].split("\t")
                        if (p.length >= 3) {
                            let sName = p[0]
                            let sDesc = p[1]
                            let isDef = (p[2] === "1")

                            let lower = (sDesc + " " + sName).toLowerCase()
                            if (lower.indexOf("easyeffects") !== -1 || lower.indexOf("easy effects") !== -1) {
                                continue
                            }

                            let info = root.getSinkInfo(sName, sDesc)
                            sinks.push({
                                name: sName,
                                desc: sDesc,
                                is_def: isDef,
                                shortName: info.shortName,
                                icon: info.icon
                            })
                        }
                    }
                    root.audioSinks = sinks

                    if (sinks.length > 0) {
                        let active = sinks.find(s => s.is_def)
                        if (!active && root.currentSinkId) {
                            active = sinks.find(s => s.name === root.currentSinkId)
                        }
                        if (!active) {
                            active = sinks[0]
                        }

                        root.currentSinkId = active.name
                        root.currentSinkName = active.shortName
                        root.currentSinkFullName = active.desc
                        root.currentSinkIcon = active.icon
                    } else {
                        root.currentSinkName = "No Sinks"
                        root.currentSinkFullName = "No audio sinks found"
                        root.currentSinkIcon = "󰝟"
                    }
                } catch (e) {}
            }
        }
    }

    function refreshAudio() {
        if (!audioPollProcess.running) {
            audioPollProcess.running = true
        }
    }

    Timer {
        id: audioDebounceTimer
        interval: 100
        repeat: false
        onTriggered: refreshAudio()
    }

    Process {
        id: pactlSubscriber
        command: ["pactl", "subscribe"]
        running: true
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => {
                if (data.indexOf("sink") !== -1) {
                    audioDebounceTimer.restart()
                }
            }
        }
    }

    function exec(cmd) {
        Quickshell.execDetached(["bash", "-c", cmd])
    }

    function cycleAudioSink() {
        if (!root.audioSinks || root.audioSinks.length <= 1) {
            refreshAudio()
            return
        }

        let currIdx = root.audioSinks.findIndex(s => s.is_def || s.name === root.currentSinkId)
        if (currIdx === -1) currIdx = 0

        let nextIdx = (currIdx + 1) % root.audioSinks.length
        let target = root.audioSinks[nextIdx]

        let safeDesc = target.desc.replace(/'/g, "'\\''")
        root.exec("pactl set-default-sink " + target.name + " && notify-send -a 'Audio Switcher' 'Output Changed' '" + safeDesc + "'")

        root.currentSinkId = target.name
        root.currentSinkName = target.shortName
        root.currentSinkFullName = target.desc
        root.currentSinkIcon = target.icon

        for (let i = 0; i < root.audioSinks.length; i++) {
            root.audioSinks[i].is_def = (i === nextIdx)
        }

        refreshAudio()
    }

    FileView {
        id: colorFile
        path: Quickshell.env("HOME") + "/.config/hypr/configs/colors.lua"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                let content = text()
                let match = content.match(/active_border\s*=\s*"rgb\(([a-fA-F0-9]{6})\)"/) || content.match(/active_border\s*=\s*"#([a-fA-F0-9]{6})"/)
                if (match && match[1]) {
                    let hex = "#" + match[1]
                    root.themeBorder = hex
                    root.themePrimary = hex
                }
            } catch (e) {}
        }
    }

    FileView {
        id: generalConfigFile
        path: Quickshell.env("HOME") + "/.config/hypr/configs/general.lua"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                let content = text()
                let rMatch = content.match(/rounding\s*=\s*(\d+)/)
                if (rMatch && rMatch[1]) root.themeRounding = parseInt(rMatch[1])

                let bMatch = content.match(/border_size\s*=\s*(\d+)/)
                if (bMatch && bMatch[1]) root.themeBorderSize = Math.max(2, parseInt(bMatch[1]))
            } catch (e) {}
        }
    }

    FileView {
        id: animConfigFile
        path: Quickshell.env("HOME") + "/.config/hypr/configs/animations.lua"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                let content = text()
                let enabledMatch = content.match(/animations\s*=\s*\{[\s\S]*?enabled\s*=\s*(true|false)/) || content.match(/enabled\s*=\s*(true|false)/)
                if (enabledMatch && enabledMatch[1]) root.animEnabled = (enabledMatch[1] === "true")

                let speedMatch = content.match(/speed\s*=\s*([\d.]+)/)
                if (speedMatch && speedMatch[1]) root.animDuration = Math.round(parseFloat(speedMatch[1]) * 100)
            } catch (e) {}
        }
    }

    Component.onCompleted: {
        colorFile.reload()
        generalConfigFile.reload()
        animConfigFile.reload()
        posConfigFile.reload()
        procStatFile.reload()
        procMemFile.reload()

        sysInfoProcess.running = true
        metricsProcess.running = true
        refreshAudio()

        root.fetchWeather()
        root.fetchLocation()
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            let now = new Date()
            let rawHours = now.getHours()
            root.currentPeriod = rawHours >= 12 ? "PM" : "AM"
            let hours12 = rawHours % 12 || 12

            root.currentHour = hours12.toString().padStart(2, '0')
            root.currentMinute = now.getMinutes().toString().padStart(2, '0')
            root.currentTimeExact = root.currentHour + ":" + root.currentMinute

            let days = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
            let months = ["JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"]

            root.currentDay = days[now.getDay()]
            root.currentDate = now.getDate().toString().padStart(2, '0') + " " + months[now.getMonth()] + " " + now.getFullYear()
        }
    }

    FileView {
        id: procStatFile
        path: "/proc/stat"
        onLoaded: {
            try {
                let firstLine = text().split("\n")[0]
                let parts = firstLine.trim().split(/\s+/).slice(1).map(Number)
                let idle = parts[3] + (parts[4] || 0)
                let total = parts.reduce((a, b) => a + b, 0)

                if (root.prevCpuTimes[1] > 0) {
                    let totalDiff = total - root.prevCpuTimes[1]
                    let idleDiff = idle - root.prevCpuTimes[0]
                    if (totalDiff > 0) {
                        root.cpuPercent = Math.max(0, Math.min(100, Math.round(100 * (1 - idleDiff / totalDiff))))
                    }
                }
                root.prevCpuTimes = [idle, total]
            } catch (e) {}
        }
    }

    FileView {
        id: procMemFile
        path: "/proc/meminfo"
        onLoaded: {
            try {
                let lines = text().split("\n")
                let totalKb = 0
                let availKb = 0
                for (let i = 0; i < lines.length; i++) {
                    if (lines[i].startsWith("MemTotal:")) totalKb = parseInt(lines[i].replace(/\D/g, ""))
                    else if (lines[i].startsWith("MemAvailable:")) availKb = parseInt(lines[i].replace(/\D/g, ""))
                    if (totalKb > 0 && availKb > 0) break
                }
                if (totalKb > 0) {
                    let usedKb = totalKb - availKb
                    let totalGb = totalKb / 1048576
                    let usedGb = usedKb / 1048576
                    root.ramPercent = Math.max(0, Math.min(100, Math.round((usedKb / totalKb) * 100)))
                    root.ramUsedTotal = usedGb.toFixed(1) + " / " + totalGb.toFixed(1) + " GB"
                }
            } catch (e) {}
        }
    }

    Process {
        id: metricsProcess
        command: [
            "python3", "-c",
            "import os, subprocess, json\n" +
            "data = {'cpu_t': 0, 'ram_t': 0, 'gpu_t': 0, 'disk_t': 0, 'disk_p': 0, 'gpu_u': 0}\n" +
            "try:\n" +
            "    for hw in os.listdir('/sys/class/hwmon/'):\n" +
            "        path = os.path.join('/sys/class/hwmon', hw)\n" +
            "        try:\n" +
            "            with open(os.path.join(path, 'name')) as f: name = f.read().strip().lower()\n" +
            "            if 'coretemp' in name or 'k10temp' in name:\n" +
            "                with open(os.path.join(path, 'temp1_input')) as f: data['cpu_t'] = int(f.read().strip()) // 1000\n" +
            "            elif 'spd5118' in name:\n" +
            "                with open(os.path.join(path, 'temp1_input')) as f: data['ram_t'] = int(f.read().strip()) // 1000\n" +
            "            elif 'nvme' in name:\n" +
            "                with open(os.path.join(path, 'temp1_input')) as f: data['disk_t'] = int(f.read().strip()) // 1000\n" +
            "            elif 'nvidia' in name or 'gpu' in name or 'amdgpu' in name:\n" +
            "                with open(os.path.join(path, 'temp1_input')) as f: data['gpu_t'] = int(float(f.read().strip())) // 1000\n" +
            "        except: pass\n" +
            "except: pass\n" +
            "if data['cpu_t'] == 0:\n" +
            "    try:\n" +
            "        with open('/sys/class/thermal/thermal_zone0/temp') as f: data['cpu_t'] = int(f.read().strip()) // 1000\n" +
            "    except: pass\n" +
            "if data['gpu_t'] == 0 or data['gpu_u'] == 0:\n" +
            "    try:\n" +
            "        res = subprocess.run(['nvidia-smi', '--query-gpu=utilization.gpu,temperature.gpu', '--format=csv,noheader,nounits'], capture_output=True, text=True, timeout=2)\n" +
            "        if res.returncode == 0 and res.stdout.strip():\n" +
            "            parts = res.stdout.strip().split('\\n')[0].split(',')\n" +
            "            if len(parts) >= 2:\n" +
            "                data['gpu_u'] = int(float(parts[0].strip()))\n" +
            "                data['gpu_t'] = int(float(parts[1].strip()))\n" +
            "    except: pass\n" +
            "try:\n" +
            "    st = os.statvfs('/')\n" +
            "    data['disk_p'] = int((st.f_blocks - st.f_bavail) / st.f_blocks * 100)\n" +
            "except: pass\n" +
            "print(json.dumps(data))"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    let d = JSON.parse(text.trim())
                    root.cpuTemp = d.cpu_t || 0
                    root.ramTemp = d.ram_t || 0
                    root.gpuTemp = d.gpu_t || 0
                    root.diskTemp = d.disk_t || 0
                    root.diskPercent = d.disk_p || 0
                    root.gpuPercent = d.gpu_u || 0
                } catch (e) {}
            }
        }
    }

    Timer {
        interval: 3000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            procStatFile.reload()
            procMemFile.reload()
            if (!metricsProcess.running) {
                metricsProcess.running = true
            }
            refreshAudio()
        }
    }

    function fetchWeather() {
        var xhr = new XMLHttpRequest()
        xhr.open("GET", `https://api.open-meteo.com/v1/forecast?latitude=${root.weatherLat}&longitude=${root.weatherLon}&current=temperature_2m,relative_humidity_2m,apparent_temperature,precipitation,weather_code,surface_pressure,wind_speed_10m&timezone=auto`)
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE && xhr.status === 200) {
                try {
                    var d = JSON.parse(xhr.responseText).current
                    root.currentWeatherTemp = Math.round(d.temperature_2m)
                    root.currentWeatherFeelsLike = Math.round(d.apparent_temperature)
                    root.currentWeatherHumidity = d.relative_humidity_2m + "%"
                    root.currentWeatherWind = Math.round(d.wind_speed_10m) + " km/h"
                    root.currentWeatherPressure = Math.round(d.surface_pressure) + " hPa"

                    var code = d.weather_code
                    var desc = "Clear"
                    var icon = "󰖙"

                    if (code === 1 || code === 2) { desc = "Partly Cloudy"; icon = "󰖕" }
                    else if (code === 3) { desc = "Overcast"; icon = "󰖐" }
                    else if (code >= 45 && code <= 48) { desc = "Fog"; icon = "󰖑" }
                    else if (code >= 51 && code <= 67) { desc = "Rain"; icon = "󰖗" }
                    else if (code >= 71 && code <= 77) { desc = "Snow"; icon = "󰖘" }
                    else if (code >= 95 && code <= 99) { desc = "Storm"; icon = "󰙾" }

                    root.currentWeatherDesc = desc
                    root.currentWeatherIcon = icon
                } catch (e) {}
            }
        }
        xhr.send()
    }

    function fetchLocation() {
        var xhr = new XMLHttpRequest()
        xhr.open("GET", "http://ip-api.com/json/")
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) {
                if (xhr.status === 200) {
                    try {
                        var d = JSON.parse(xhr.responseText)
                        if (d && d.lat !== undefined && d.lon !== undefined) {
                            root.weatherLat = d.lat.toString()
                            root.weatherLon = d.lon.toString()
                        }
                    } catch (e) {}
                }
                root.fetchWeather()
            }
        }
        xhr.send()
    }

    Timer {
        interval: 1800000
        running: true
        repeat: true
        onTriggered: {
            root.fetchLocation()
        }
    }

    component TelemetryCard : Rectangle {
        id: cardRoot
        property string title: "CPU"
        property string iconGlyph: ""
        property real usageValue: 0
        property int tempValue: 0
        property string subtitle: ""

        property real animatedUsage: 0
        onUsageValueChanged: animatedUsage = Math.min(Math.max(usageValue, 0), 100)

        Behavior on animatedUsage {
            NumberAnimation {
                duration: root.animEnabled ? animStyle.morphDuration : 0
                easing.type: animStyle.expoEasing
            }
        }

        function getUsageColor(val) {
            if (val < 60) return "#4ade80"
            if (val < 85) return "#facc15"
            return "#f87171"
        }

        function getTempColor(val) {
            if (val < 55) return "#4ade80"
            if (val < 80) return "#facc15"
            return "#f87171"
        }

        HoverHandler { id: cardHover }

        radius: Math.max(10, root.themeRounding - 6)
        color: root.themeSurface
        border.width: 1
        border.color: cardHover.hovered ? Qt.alpha(root.themePrimary, 0.38) : Qt.rgba(255, 255, 255, 0.12)
        antialiasing: true
        implicitHeight: 92

        Behavior on border.color {
            ColorAnimation {
                duration: root.animEnabled ? animStyle.fadeDuration : 0
                easing.type: animStyle.smoothEasing
            }
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 12
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Rectangle {
                    width: 24
                    height: 24
                    radius: 7
                    color: Qt.alpha(root.themePrimary, 0.16)
                    border.width: 1
                    border.color: Qt.alpha(root.themePrimary, 0.35)
                    antialiasing: true

                    Text {
                        anchors.centerIn: parent
                        text: cardRoot.iconGlyph
                        font.family: root.iconFontFamily
                        font.pixelSize: 12
                        color: root.themePrimary
                    }
                }

                Text {
                    text: cardRoot.title
                    color: root.themeTextMuted
                    font.family: root.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.Bold
                    font.letterSpacing: 0.6
                    Layout.fillWidth: true
                    style: Text.Raised
                    styleColor: Qt.rgba(0, 0, 0, 0.7)
                }

                Rectangle {
                    visible: cardRoot.tempValue > 0
                    Layout.preferredHeight: 20
                    Layout.preferredWidth: tempText.implicitWidth + 12
                    radius: 6
                    color: Qt.alpha(cardRoot.getTempColor(cardRoot.tempValue), 0.16)
                    border.width: 1
                    border.color: Qt.alpha(cardRoot.getTempColor(cardRoot.tempValue), 0.38)
                    antialiasing: true

                    Text {
                        id: tempText
                        anchors.centerIn: parent
                        text: cardRoot.tempValue + "°C"
                        color: cardRoot.getTempColor(cardRoot.tempValue)
                        font.family: root.fontFamily
                        font.pixelSize: 10
                        font.weight: Font.Bold
                        style: Text.Raised
                        styleColor: Qt.rgba(0, 0, 0, 0.7)
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Text {
                    text: Math.round(cardRoot.usageValue) + "%"
                    color: root.themeText
                    font.family: root.fontFamily
                    font.pixelSize: 20
                    font.weight: Font.Bold
                    style: Text.Raised
                    styleColor: Qt.rgba(0, 0, 0, 0.85)
                }

                Item { Layout.fillWidth: true }

                Text {
                    visible: cardRoot.subtitle !== ""
                    text: cardRoot.subtitle
                    color: root.themeTextMuted
                    font.family: root.fontFamily
                    font.pixelSize: 10
                    font.weight: Font.Medium
                    Layout.alignment: Qt.AlignBottom
                    Layout.bottomMargin: 2
                    style: Text.Raised
                    styleColor: Qt.rgba(0, 0, 0, 0.7)
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 6
                radius: 3
                color: Qt.rgba(255, 255, 255, 0.12)
                antialiasing: true
                clip: true

                Rectangle {
                    width: parent.width * (cardRoot.animatedUsage / 100.0)
                    height: parent.height
                    radius: 3
                    color: cardRoot.getUsageColor(cardRoot.animatedUsage)
                    antialiasing: true
                }
            }
        }
    }

    Variants {
        model: Quickshell.screens

        delegate: PanelWindow {
            id: desktopDashboard
            required property var modelData
            screen: modelData

            visible: modelData !== null

            WlrLayershell.layer: WlrLayer.Bottom
            WlrLayershell.namespace: "qs-desktop-dashboard"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            exclusiveZone: -1

            anchors {
                top: true
                right: true
            }

            margins {
                top: root.savedMarginTop
                right: root.savedMarginRight
            }

            implicitWidth: 437
            implicitHeight: cardLayout.implicitHeight + 40
            color: "transparent"

            Item {
                id: widgetCard
                anchors.fill: parent

                property bool shown: false
                property bool settled: false

                layer.enabled: root.animEnabled && !settled
                layer.smooth: true

                Component.onCompleted: {
                    shown = true
                    settleTimer.start()
                }

                Timer {
                    id: settleTimer
                    interval: animStyle.enterDuration + 40
                    repeat: false
                    onTriggered: widgetCard.settled = true
                }

                opacity: shown ? 1.0 : 0.0
                scale: shown ? 1.0 : 0.94

                transform: Translate {
                    y: widgetCard.shown ? 0 : 10
                    Behavior on y {
                        NumberAnimation {
                            duration: root.animEnabled ? animStyle.enterDuration : 0
                            easing.type: animStyle.expoEasing
                        }
                    }
                }

                Behavior on scale {
                    NumberAnimation {
                        duration: root.animEnabled ? animStyle.enterDuration : 0
                        easing.type: animStyle.expoEasing
                    }
                }

                Behavior on opacity {
                    NumberAnimation {
                        duration: root.animEnabled ? animStyle.fadeDuration : 0
                        easing.type: animStyle.smoothEasing
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    radius: root.themeRounding
                    color: Qt.alpha(root.themeBackground, root.themeBgAlpha)
                    border.width: root.themeBorderSize
                    border.color: Qt.alpha(root.themePrimary, 0.35)
                    antialiasing: true
                    clip: true
                }

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton
                    cursorShape: isDragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                    pressAndHoldInterval: 150
                    z: 1

                    property real startX: 0
                    property real startY: 0
                    property bool isDragging: false

                    onPressed: (mouse) => {
                        startX = mouse.x
                        startY = mouse.y
                    }

                    onPressAndHold: (mouse) => {
                        isDragging = true
                        startX = mouse.x
                        startY = mouse.y
                    }

                    onPositionChanged: (mouse) => {
                        if (isDragging) {
                            let dx = mouse.x - startX
                            let dy = mouse.y - startY
                            if (Math.abs(dx) > 0 || Math.abs(dy) > 0) {
                                let maxRight = desktopDashboard.screen ? Math.max(0, desktopDashboard.screen.width - desktopDashboard.width) : 9999
                                let maxTop = desktopDashboard.screen ? Math.max(0, desktopDashboard.screen.height - desktopDashboard.height) : 9999
                                root.savedMarginRight = Math.max(0, Math.min(maxRight, root.savedMarginRight - dx))
                                root.savedMarginTop = Math.max(0, Math.min(maxTop, root.savedMarginTop + dy))
                            }
                        }
                    }

                    onReleased: {
                        if (isDragging) {
                            isDragging = false
                            root.savePosition(root.savedMarginTop, root.savedMarginRight)
                        }
                    }
                }

                ColumnLayout {
                    id: cardLayout
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.margins: 20
                    spacing: 12
                    z: 10

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12

                        Item {
                            width: 46
                            height: 46
                            Layout.alignment: Qt.AlignVCenter
                            scale: avatarHover.hovered ? 1.05 : 1.0

                            HoverHandler { id: avatarHover }

                            Behavior on scale {
                                NumberAnimation {
                                    duration: root.animEnabled ? animStyle.scaleDuration : 0
                                    easing.type: animStyle.smoothEasing
                                }
                            }

                            Rectangle {
                                anchors.fill: parent
                                radius: 23
                                color: root.themeSurface
                                border.color: Qt.alpha(root.themePrimary, avatarHover.hovered ? 0.85 : 0.55)
                                border.width: 1.5
                                antialiasing: true

                                Image {
                                    id: profilePic
                                    source: "file://" + Quickshell.env("HOME") + "/.face.icon"
                                    visible: false

                                    onStatusChanged: {
                                        if (status === Image.Error) {
                                            let currentSource = source.toString()
                                            if (currentSource.indexOf(".face.icon") !== -1) {
                                                source = "file://" + Quickshell.env("HOME") + "/.face"
                                            } else if (currentSource.indexOf(".face") !== -1) {
                                                source = "file:///var/lib/AccountsService/icons/" + (Quickshell.env("USER") || "pradun")
                                            } else {
                                                fallbackText.visible = true
                                            }
                                        } else if (status === Image.Ready) {
                                            fallbackText.visible = false
                                            avatarCanvas.loadImage(source)
                                        }
                                    }
                                }

                                Canvas {
                                    id: avatarCanvas
                                    anchors.fill: parent
                                    anchors.margins: 2
                                    antialiasing: true
                                    renderTarget: Canvas.FramebufferObject

                                    onImageLoaded: requestPaint()
                                    onPaint: {
                                        if (profilePic.status !== Image.Ready) return
                                        var ctx = getContext("2d")
                                        ctx.reset()
                                        ctx.imageSmoothingEnabled = true

                                        var r = width / 2
                                        ctx.beginPath()
                                        ctx.arc(r, r, r, 0, 2 * Math.PI)
                                        ctx.clip()

                                        ctx.drawImage(profilePic.source, 0, 0, width, height)
                                    }
                                }

                                Text {
                                    id: fallbackText
                                    anchors.centerIn: parent
                                    text: root.userName.charAt(0).toUpperCase()
                                    color: root.themePrimary
                                    font.family: root.fontFamily
                                    font.pixelSize: 18
                                    font.weight: Font.Bold
                                    visible: false
                                    style: Text.Raised
                                    styleColor: Qt.rgba(0, 0, 0, 0.7)
                                }
                            }

                            Rectangle {
                                width: 12
                                height: 12
                                radius: 6
                                color: "#4ade80"
                                border.width: 2
                                border.color: "#0d0e11"
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                antialiasing: true
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            spacing: 2

                            Text {
                                text: "CONTROL CENTER"
                                color: root.themePrimary
                                font.family: root.fontFamily
                                font.pixelSize: 10
                                font.weight: Font.Bold
                                font.letterSpacing: 1.1
                                style: Text.Raised
                                styleColor: Qt.rgba(0, 0, 0, 0.75)
                            }

                            Text {
                                Layout.fillWidth: true
                                text: root.userName
                                color: root.themeText
                                font.family: root.fontFamily
                                font.pixelSize: 17
                                font.weight: Font.Bold
                                style: Text.Raised
                                styleColor: Qt.rgba(0, 0, 0, 0.85)
                                elide: Text.ElideRight
                            }
                        }

                        Rectangle {
                            id: audioSwitchBtn
                            Layout.alignment: Qt.AlignVCenter
                            Layout.preferredHeight: 34
                            Layout.preferredWidth: audioBtnLayout.implicitWidth + 18
                            radius: audioBtnMouse.containsMouse ? 12 : 10
                            color: audioBtnMouse.containsMouse
                                   ? Qt.alpha(root.themePrimary, 0.25)
                                   : Qt.rgba(0, 0, 0, 0.45)
                            border.width: 1
                            border.color: audioBtnMouse.containsMouse
                                          ? root.themePrimary
                                          : Qt.rgba(255, 255, 255, 0.14)
                            scale: audioBtnMouse.pressed ? 0.93 : (audioBtnMouse.containsMouse ? 1.04 : 1.0)
                            antialiasing: true

                            Behavior on scale {
                                NumberAnimation {
                                    duration: root.animEnabled ? animStyle.scaleDuration : 0
                                    easing.type: animStyle.smoothEasing
                                }
                            }
                            Behavior on radius {
                                NumberAnimation {
                                    duration: root.animEnabled ? animStyle.microDuration : 0
                                    easing.type: animStyle.smoothEasing
                                }
                            }
                            Behavior on color {
                                ColorAnimation {
                                    duration: root.animEnabled ? animStyle.fadeDuration : 0
                                    easing.type: animStyle.smoothEasing
                                }
                            }
                            Behavior on border.color {
                                ColorAnimation {
                                    duration: root.animEnabled ? animStyle.fadeDuration : 0
                                    easing.type: animStyle.smoothEasing
                                }
                            }

                            RowLayout {
                                id: audioBtnLayout
                                anchors.centerIn: parent
                                spacing: 7

                                Rectangle {
                                    width: 22
                                    height: 22
                                    radius: 6
                                    color: Qt.alpha(root.themePrimary, 0.18)
                                    Layout.alignment: Qt.AlignVCenter
                                    antialiasing: true

                                    Text {
                                        anchors.centerIn: parent
                                        text: root.currentSinkIcon
                                        font.family: root.iconFontFamily
                                        font.pixelSize: 12
                                        color: root.themePrimary
                                    }
                                }

                                Text {
                                    text: root.currentSinkName
                                    color: root.themeText
                                    font.family: root.fontFamily
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                    Layout.maximumWidth: 96
                                    elide: Text.ElideRight
                                    Layout.alignment: Qt.AlignVCenter
                                    style: Text.Raised
                                    styleColor: Qt.rgba(0, 0, 0, 0.75)
                                }

                                Text {
                                    text: "󰓦"
                                    color: audioBtnMouse.containsMouse ? root.themePrimary : root.themeTextMuted
                                    font.family: root.iconFontFamily
                                    font.pixelSize: 13
                                    Layout.alignment: Qt.AlignVCenter
                                    style: Text.Raised
                                    styleColor: Qt.rgba(0, 0, 0, 0.6)
                                }
                            }

                            MouseArea {
                                id: audioBtnMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.cycleAudioSink()
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1.25
                            implicitHeight: clockCol.implicitHeight + 24
                            radius: Math.max(10, root.themeRounding - 6)
                            color: root.themeSurface
                            border.width: 1
                            border.color: Qt.rgba(255, 255, 255, 0.12)
                            antialiasing: true

                            ColumnLayout {
                                id: clockCol
                                anchors.fill: parent
                                anchors.margins: 14
                                spacing: 4

                                RowLayout {
                                    spacing: 6

                                    Text {
                                        text: root.currentTimeExact
                                        color: root.themeText
                                        font.family: root.fontFamily
                                        font.pixelSize: 38
                                        font.weight: Font.Bold
                                        style: Text.Raised
                                        styleColor: Qt.rgba(0, 0, 0, 0.85)
                                    }

                                    Rectangle {
                                        Layout.preferredWidth: periodText.implicitWidth + 10
                                        Layout.preferredHeight: 20
                                        radius: 6
                                        color: Qt.alpha(root.themePrimary, 0.18)
                                        border.width: 1
                                        border.color: Qt.alpha(root.themePrimary, 0.35)
                                        Layout.alignment: Qt.AlignBottom
                                        Layout.bottomMargin: 6
                                        antialiasing: true

                                        Text {
                                            id: periodText
                                            anchors.centerIn: parent
                                            text: root.currentPeriod
                                            color: root.themePrimary
                                            font.family: root.fontFamily
                                            font.pixelSize: 10
                                            font.weight: Font.Black
                                        }
                                    }
                                }

                                Text {
                                    text: root.currentDay
                                    color: root.themePrimary
                                    font.family: root.fontFamily
                                    font.pixelSize: 12
                                    font.weight: Font.Bold
                                    style: Text.Raised
                                    styleColor: Qt.rgba(0, 0, 0, 0.7)
                                }

                                Text {
                                    text: root.currentDate
                                    color: root.themeTextMuted
                                    font.family: root.fontFamily
                                    font.pixelSize: 11
                                    font.weight: Font.Medium
                                    font.letterSpacing: 0.5
                                    style: Text.Raised
                                    styleColor: Qt.rgba(0, 0, 0, 0.75)
                                }
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1.0
                            Layout.fillHeight: true
                            radius: Math.max(10, root.themeRounding - 6)
                            color: root.themeSurface
                            border.width: 1
                            border.color: weatherMouse.containsMouse ? Qt.alpha(root.themePrimary, 0.45) : Qt.rgba(255, 255, 255, 0.12)
                            antialiasing: true
                            scale: weatherMouse.pressed ? 0.97 : 1.0

                            Behavior on scale {
                                NumberAnimation {
                                    duration: root.animEnabled ? animStyle.scaleDuration : 0
                                    easing.type: animStyle.smoothEasing
                                }
                            }
                            Behavior on border.color {
                                ColorAnimation {
                                    duration: root.animEnabled ? animStyle.fadeDuration : 0
                                    easing.type: animStyle.smoothEasing
                                }
                            }

                            MouseArea {
                                id: weatherMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.fetchLocation()
                            }

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 14
                                spacing: 4

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    Rectangle {
                                        width: 36
                                        height: 36
                                        radius: 10
                                        color: Qt.alpha(root.themePrimary, 0.16)
                                        border.width: 1
                                        border.color: Qt.alpha(root.themePrimary, 0.35)
                                        antialiasing: true

                                        Text {
                                            anchors.centerIn: parent
                                            text: root.currentWeatherIcon
                                            font.family: root.iconFontFamily
                                            font.pixelSize: 20
                                            color: root.themePrimary
                                        }
                                    }

                                    Item { Layout.fillWidth: true }

                                    Text {
                                        text: root.currentWeatherTemp + "°"
                                        color: root.themeText
                                        font.family: root.fontFamily
                                        font.pixelSize: 30
                                        font.weight: Font.Bold
                                        style: Text.Raised
                                        styleColor: Qt.rgba(0, 0, 0, 0.85)
                                    }
                                }

                                Item { Layout.fillHeight: true }

                                Text {
                                    text: root.currentWeatherDesc
                                    color: root.themeText
                                    font.family: root.fontFamily
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                    Layout.alignment: Qt.AlignRight
                                    elide: Text.ElideRight
                                    Layout.maximumWidth: 140
                                    style: Text.Raised
                                    styleColor: Qt.rgba(0, 0, 0, 0.75)
                                }

                                Text {
                                    text: "Feels like " + root.currentWeatherFeelsLike + "°C"
                                    color: root.themeTextMuted
                                    font.family: root.fontFamily
                                    font.pixelSize: 11
                                    font.weight: Font.Medium
                                    Layout.alignment: Qt.AlignRight
                                    style: Text.Raised
                                    styleColor: Qt.rgba(0, 0, 0, 0.65)
                                }
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: envRow.implicitHeight + 18
                        radius: Math.max(10, root.themeRounding - 6)
                        color: root.themeSurface
                        border.width: 1
                        border.color: Qt.rgba(255, 255, 255, 0.12)
                        antialiasing: true

                        RowLayout {
                            id: envRow
                            anchors.fill: parent
                            anchors.margins: 9
                            spacing: 6

                            RowLayout {
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                spacing: 8

                                Item { Layout.fillWidth: true }

                                Text {
                                    text: "󰖌"
                                    font.family: root.iconFontFamily
                                    font.pixelSize: 15
                                    color: root.themePrimary
                                }

                                ColumnLayout {
                                    spacing: 1
                                    Text {
                                        text: "HUMIDITY"
                                        color: root.themeTextMuted
                                        font.family: root.fontFamily
                                        font.pixelSize: 9
                                        font.weight: Font.Bold
                                        font.letterSpacing: 0.5
                                        style: Text.Raised
                                        styleColor: Qt.rgba(0, 0, 0, 0.65)
                                    }
                                    Text {
                                        text: root.currentWeatherHumidity
                                        color: root.themeText
                                        font.family: root.fontFamily
                                        font.pixelSize: 12
                                        font.weight: Font.Bold
                                        style: Text.Raised
                                        styleColor: Qt.rgba(0, 0, 0, 0.75)
                                    }
                                }

                                Item { Layout.fillWidth: true }
                            }

                            Rectangle {
                                width: 1
                                Layout.fillHeight: true
                                Layout.topMargin: 4
                                Layout.bottomMargin: 4
                                color: Qt.rgba(255, 255, 255, 0.12)
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                spacing: 8

                                Item { Layout.fillWidth: true }

                                Text {
                                    text: "󰖝"
                                    font.family: root.iconFontFamily
                                    font.pixelSize: 15
                                    color: root.themePrimary
                                }

                                ColumnLayout {
                                    spacing: 1
                                    Text {
                                        text: "WIND"
                                        color: root.themeTextMuted
                                        font.family: root.fontFamily
                                        font.pixelSize: 9
                                        font.weight: Font.Bold
                                        font.letterSpacing: 0.5
                                        style: Text.Raised
                                        styleColor: Qt.rgba(0, 0, 0, 0.65)
                                    }
                                    Text {
                                        text: root.currentWeatherWind
                                        color: root.themeText
                                        font.family: root.fontFamily
                                        font.pixelSize: 12
                                        font.weight: Font.Bold
                                        style: Text.Raised
                                        styleColor: Qt.rgba(0, 0, 0, 0.75)
                                    }
                                }

                                Item { Layout.fillWidth: true }
                            }

                            Rectangle {
                                width: 1
                                Layout.fillHeight: true
                                Layout.topMargin: 4
                                Layout.bottomMargin: 4
                                color: Qt.rgba(255, 255, 255, 0.12)
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                spacing: 8

                                Item { Layout.fillWidth: true }

                                Text {
                                    text: "󰡳"
                                    font.family: root.iconFontFamily
                                    font.pixelSize: 15
                                    color: root.themePrimary
                                }

                                ColumnLayout {
                                    spacing: 1
                                    Text {
                                        text: "PRESSURE"
                                        color: root.themeTextMuted
                                        font.family: root.fontFamily
                                        font.pixelSize: 9
                                        font.weight: Font.Bold
                                        font.letterSpacing: 0.5
                                        style: Text.Raised
                                        styleColor: Qt.rgba(0, 0, 0, 0.65)
                                    }
                                    Text {
                                        text: root.currentWeatherPressure
                                        color: root.themeText
                                        font.family: root.fontFamily
                                        font.pixelSize: 12
                                        font.weight: Font.Bold
                                        style: Text.Raised
                                        styleColor: Qt.rgba(0, 0, 0, 0.75)
                                    }
                                }

                                Item { Layout.fillWidth: true }
                            }
                        }
                    }

                    GridLayout {
                        Layout.fillWidth: true
                        columns: 2
                        rowSpacing: 10
                        columnSpacing: 10

                        TelemetryCard {
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            title: "CPU"
                            iconGlyph: ""
                            usageValue: root.cpuPercent
                            tempValue: root.cpuTemp
                        }

                        TelemetryCard {
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            title: "MEMORY"
                            iconGlyph: ""
                            usageValue: root.ramPercent
                            tempValue: root.ramTemp
                            subtitle: root.ramUsedTotal
                        }

                        TelemetryCard {
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            title: "GPU"
                            iconGlyph: "󰢮"
                            usageValue: root.gpuPercent
                            tempValue: root.gpuTemp
                        }

                        TelemetryCard {
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            title: "STORAGE"
                            iconGlyph: "󰋊"
                            usageValue: root.diskPercent
                            tempValue: root.diskTemp
                        }
                    }
                }
            }
        }
    }
}