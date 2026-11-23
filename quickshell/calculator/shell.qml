import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Hyprland
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Window

Scope {
    id: root

    property string fontFamily: "Adwaita Sans"
    property string iconFontFamily: "Symbols Nerd Font, FiraCode Nerd Font, JetBrainsMono Nerd Font, sans-serif"

    property bool animEnabled: true
    property int animDuration: 220
    property bool isClosing: false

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

    function quitApp() {
        if (root.isClosing) return
        if (!isCalculated && calcInput.trim() !== "" && calcResult !== "Error") {
            calculate()
        }
        root.isClosing = true
        Qt.quit()
    }

    Shortcut {
        sequence: "Escape"
        context: Qt.ApplicationShortcut
        onActivated: root.quitApp()
    }

    property color themeBorder: "#ffb3af"
    property color themePrimary: "#ffb3af"
    property color themeText: "#FFFFFF"
    property color themeTextMuted: "#D4D4D8"

    property int themeRounding: 22
    property int themeBorderSize: 2
    property real themeBgAlpha: 0.25

    property color themeBackground: "#0d0e11"
    property color themeSurface: Qt.rgba(0, 0, 0, 0.42)
    property color themeSurfaceHover: Qt.rgba(0, 0, 0, 0.62)

    function mixColor(c1, c2, ratio, alphaVal) {
        let col1 = Qt.color(c1)
        let col2 = Qt.color(c2)
        let r = col1.r * (1 - ratio) + col2.r * ratio
        let g = col1.g * (1 - ratio) + col2.g * ratio
        let b = col1.b * (1 - ratio) + col2.b * ratio
        return Qt.rgba(r, g, b, alphaVal)
    }

    property string targetMonitorName: ""

    function updateTargetMonitor() {
        if (root.targetMonitorName !== "") return
        if (Hyprland.focusedMonitor && Hyprland.focusedMonitor.name) {
            root.targetMonitorName = Hyprland.focusedMonitor.name
        }
    }

    Timer {
        id: fallbackMonitorTimer
        interval: 150
        repeat: false
        onTriggered: {
            if (root.targetMonitorName === "" && Quickshell.screens.length > 0) {
                root.targetMonitorName = Quickshell.screens[0].name
            }
        }
    }

    Connections {
        target: Hyprland
        function onFocusedMonitorChanged() {
            root.updateTargetMonitor()
        }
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

    property string calcInput: ""
    property string calcResult: ""
    property string prevExpr: ""
    property bool isCalculated: true
    property bool isExpertMode: false
    property bool showHistory: false

    ListModel { id: historyModel }

    FileView {
        id: historyFile
        path: Quickshell.env("HOME") + "/.config/quickshell/calculator_history.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                let data = JSON.parse(text())
                historyModel.clear()
                for (let i = 0; i < data.length; i++) {
                    historyModel.append(data[i])
                }
            } catch (e) {
                historyModel.clear()
            }
        }
    }

    Process { id: saveHistoryProcess; running: false }

    function saveHistoryToFile() {
        let arr = []
        for (let i = 0; i < historyModel.count; i++) {
            arr.push({ expr: historyModel.get(i).expr, res: historyModel.get(i).res, time: historyModel.get(i).time })
        }
        let safeJson = JSON.stringify(arr)
        let path = Quickshell.env("HOME") + "/.config/quickshell/calculator_history.json"

        saveHistoryProcess.running = false
        saveHistoryProcess.command = [
            "python3", "-c",
            "import sys, os; os.makedirs(os.path.dirname(sys.argv[1]), exist_ok=True); open(sys.argv[1], 'w', encoding='utf-8').write(sys.argv[2])",
            path,
            safeJson
        ]
        saveHistoryProcess.running = true
    }

    function clearHistory() {
        historyModel.clear()
        saveHistoryToFile()
    }

    function formatTimeAgo(timestamp) {
        if (!timestamp) return ""
        let diff = Math.floor(Date.now() / 1000) - timestamp
        if (diff < 60) return "Just now"
        if (diff < 3600) return Math.floor(diff / 60) + "m ago"
        if (diff < 86400) return Math.floor(diff / 3600) + "h ago"
        return Math.floor(diff / 86400) + "d ago"
    }

    function handleInput(val, type) {
        if (calcResult === "Error") calcResult = ""

        if (type === "clear") {
            if (!isCalculated && calcInput.trim() !== "") {
                calculate()
            }
            calcInput = ""
            calcResult = ""
            prevExpr = ""
            isCalculated = true
        } else if (type === "backspace") {
            if (isCalculated) {
                calcInput = ""
                prevExpr = ""
                isCalculated = false
            } else {
                calcInput = calcInput.slice(0, -1)
            }
        } else if (type === "equals") {
            calculate()
        } else {
            if (isCalculated && type === "num") {
                prevExpr = ""
                calcInput = val
            } else {
                calcInput += val
            }
            isCalculated = false
        }
    }

    function calculate() {
        if (calcInput.trim() === "") return
        if (isCalculated) return

        let safeExpr = calcInput.replace(/÷/g, "/")
                                .replace(/×/g, "*")
                                .replace(/π/g, "Math.PI")
                                .replace(/e/g, "Math.E")
                                .replace(/sin\(/g, "Math.sin(")
                                .replace(/cos\(/g, "Math.cos(")
                                .replace(/tan\(/g, "Math.tan(")
                                .replace(/√\(/g, "Math.sqrt(")
                                .replace(/ln\(/g, "Math.log(")
                                .replace(/log\(/g, "Math.log10(")
                                .replace(/\^/g, "**")
                                .replace(/%/g, "/100")

        try {
            let res = Function('"use strict";return (' + safeExpr + ')')()
            if (res === undefined || isNaN(res) || !isFinite(res)) throw "Error"

            res = parseFloat(res.toFixed(10)).toString()
            calcResult = res
            prevExpr = calcInput + " ="

            historyModel.insert(0, {
                expr: calcInput,
                res: calcResult,
                time: Math.floor(Date.now() / 1000)
            })
            saveHistoryToFile()

            calcInput = res
            calcResult = ""
            isCalculated = true
        } catch (err) {
            calcResult = "Error"
            isCalculated = false
        }
    }

    Component.onCompleted: {
        root.updateTargetMonitor()
        if (root.targetMonitorName === "") fallbackMonitorTimer.start()
        colorFile.reload()
        generalConfigFile.reload()
        animConfigFile.reload()
        historyFile.reload()
    }

    Variants {
        model: Quickshell.screens
        delegate: PanelWindow {
            id: win
            required property var modelData
            screen: modelData

            property bool isTargetMonitor: modelData && modelData.name === root.targetMonitorName
            visible: modelData !== null && root.targetMonitorName !== "" && isTargetMonitor && !root.isClosing

            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "qs-calculator"
            WlrLayershell.keyboardFocus: (isTargetMonitor && !root.isClosing) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            exclusiveZone: -1

            anchors {
                top: true
                left: true
            }

            margins {
                top: screen ? Math.max(0, Math.round((screen.height - implicitHeight) / 2)) : 0
                left: screen ? Math.max(0, Math.round((screen.width - implicitWidth) / 2)) : 0
            }

            implicitWidth: Math.max(1, Math.round(container.width))
            implicitHeight: Math.max(1, Math.round(container.height))
            color: "transparent"

            Item {
                id: container
                width: mainLayout.implicitWidth + 40
                height: mainLayout.implicitHeight + 40
                focus: isTargetMonitor
                enabled: !root.isClosing

                property bool shown: false
                property bool settled: false
                property bool panelVisible: shown && !root.isClosing

                layer.enabled: root.animEnabled && !settled && !root.isClosing
                layer.smooth: true

                Component.onCompleted: {
                    enterTriggerTimer.start()
                    settleTimer.start()
                    if (isTargetMonitor) forceActiveFocus()
                }

                onFocusChanged: {
                    if (isTargetMonitor && !focus) forceActiveFocus()
                }

                Connections {
                    target: root
                    function onIsExpertModeChanged() {
                        container.settled = false
                        settleTimer.restart()
                    }
                    function onShowHistoryChanged() {
                        container.settled = false
                        settleTimer.restart()
                    }
                }

                Timer {
                    id: enterTriggerTimer
                    interval: 16
                    repeat: false
                    onTriggered: container.shown = true
                }

                Timer {
                    id: settleTimer
                    interval: animStyle.morphDuration + 40
                    repeat: false
                    onTriggered: container.settled = true
                }

                Keys.onPressed: (event) => {
                    if (root.isClosing) return
                    let k = event.key
                    let t = event.text

                    if (k === Qt.Key_Escape) root.quitApp()
                    else if ((t >= "0" && t <= "9") || t === ".") root.handleInput(t, "num")
                    else if (t === "+" || t === "-") root.handleInput(t, "op")
                    else if (t === "*" || k === Qt.Key_Asterisk) root.handleInput("×", "op")
                    else if (t === "/" || k === Qt.Key_Slash) root.handleInput("÷", "op")
                    else if (t === "(" || t === ")") root.handleInput(t, "op")
                    else if (k === Qt.Key_Enter || k === Qt.Key_Return || t === "=") root.handleInput("", "equals")
                    else if (k === Qt.Key_Backspace) root.handleInput("", "backspace")
                    else if (k === Qt.Key_Delete || t === "c" || t === "C") root.handleInput("", "clear")
                    else return

                    event.accepted = true
                }

                opacity: panelVisible ? 1.0 : 0.0
                scale: panelVisible ? 1.0 : 0.94

                transform: Translate {
                    y: container.panelVisible ? 0 : 12

                    Behavior on y {
                        NumberAnimation {
                            duration: (root.animEnabled && !root.isClosing && container.panelVisible) ? animStyle.enterDuration : 0
                            easing.type: animStyle.expoEasing
                        }
                    }
                }

                Behavior on scale {
                    NumberAnimation {
                        duration: (root.animEnabled && !root.isClosing && container.panelVisible) ? animStyle.enterDuration : 0
                        easing.type: animStyle.expoEasing
                    }
                }

                Behavior on opacity {
                    NumberAnimation {
                        duration: (root.animEnabled && !root.isClosing && container.panelVisible) ? animStyle.fadeDuration : 0
                        easing.type: animStyle.smoothEasing
                    }
                }

                Behavior on width {
                    NumberAnimation {
                        duration: (root.animEnabled && !root.isClosing) ? animStyle.morphDuration : 0
                        easing.type: animStyle.expoEasing
                    }
                }

                Behavior on height {
                    NumberAnimation {
                        duration: (root.animEnabled && !root.isClosing) ? animStyle.morphDuration : 0
                        easing.type: animStyle.expoEasing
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

                ColumnLayout {
                    id: mainLayout
                    anchors.centerIn: parent
                    spacing: 18

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 14

                        ColumnLayout {
                            spacing: 14

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 10

                                Rectangle {
                                    Layout.alignment: Qt.AlignVCenter
                                    width: 36
                                    height: 36
                                    radius: 10
                                    color: Qt.alpha(root.themePrimary, 0.16)
                                    border.width: 1
                                    border.color: Qt.alpha(root.themePrimary, 0.35)
                                    antialiasing: true

                                    Text {
                                        anchors.centerIn: parent
                                        text: "󰪚"
                                        color: root.themePrimary
                                        font.pixelSize: 18
                                        font.family: root.iconFontFamily
                                    }
                                }

                                Text {
                                    text: "Calculator"
                                    color: root.themeText
                                    font.pixelSize: 18
                                    font.weight: Font.Bold
                                    font.family: root.fontFamily
                                    style: Text.Raised
                                    styleColor: Qt.rgba(0, 0, 0, 0.85)
                                    Layout.fillWidth: true
                                }

                                Rectangle {
                                    width: 88
                                    height: 34
                                    radius: modeArea.containsMouse ? 11 : 9
                                    color: root.isExpertMode
                                           ? root.mixColor(root.themeBackground, root.themePrimary, 0.22, 0.65)
                                           : (modeArea.containsMouse ? root.themeSurfaceHover : root.themeSurface)
                                    border.width: 1
                                    border.color: root.isExpertMode ? root.themePrimary : Qt.rgba(255, 255, 255, 0.12)
                                    antialiasing: true
                                    scale: modeArea.pressed ? 0.95 : (modeArea.containsMouse ? 1.03 : 1.0)

                                    Behavior on scale {
                                        NumberAnimation {
                                            duration: (root.animEnabled && !root.isClosing) ? animStyle.scaleDuration : 0
                                            easing.type: animStyle.smoothEasing
                                        }
                                    }
                                    Behavior on radius {
                                        NumberAnimation {
                                            duration: (root.animEnabled && !root.isClosing) ? animStyle.microDuration : 0
                                            easing.type: animStyle.smoothEasing
                                        }
                                    }
                                    Behavior on color {
                                        ColorAnimation {
                                            duration: (root.animEnabled && !root.isClosing) ? animStyle.fadeDuration : 0
                                            easing.type: animStyle.smoothEasing
                                        }
                                    }
                                    Behavior on border.color {
                                        ColorAnimation {
                                            duration: (root.animEnabled && !root.isClosing) ? animStyle.fadeDuration : 0
                                            easing.type: animStyle.smoothEasing
                                        }
                                    }

                                    RowLayout {
                                        anchors.centerIn: parent
                                        spacing: 6

                                        Rectangle {
                                            width: 6
                                            height: 6
                                            radius: 3
                                            color: root.isExpertMode ? root.themePrimary : root.themeTextMuted
                                            Behavior on color {
                                                ColorAnimation {
                                                    duration: (root.animEnabled && !root.isClosing) ? animStyle.fadeDuration : 0
                                                    easing.type: animStyle.smoothEasing
                                                }
                                            }
                                        }

                                        Text {
                                            text: root.isExpertMode ? "Expert" : "Basic"
                                            color: root.isExpertMode ? root.themePrimary : root.themeText
                                            font.pixelSize: 12
                                            font.weight: Font.Bold
                                            font.family: root.fontFamily
                                            style: Text.Raised
                                            styleColor: Qt.rgba(0, 0, 0, 0.75)
                                            Behavior on color {
                                                ColorAnimation {
                                                    duration: (root.animEnabled && !root.isClosing) ? animStyle.fadeDuration : 0
                                                    easing.type: animStyle.smoothEasing
                                                }
                                            }
                                        }
                                    }

                                    MouseArea {
                                        id: modeArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.isExpertMode = !root.isExpertMode
                                    }
                                }

                                Rectangle {
                                    width: 34
                                    height: 34
                                    radius: histArea.containsMouse ? 11 : 9
                                    color: root.showHistory
                                           ? root.mixColor(root.themeBackground, root.themePrimary, 0.22, 0.65)
                                           : (histArea.containsMouse ? root.themeSurfaceHover : root.themeSurface)
                                    border.width: 1
                                    border.color: root.showHistory ? root.themePrimary : Qt.rgba(255, 255, 255, 0.12)
                                    antialiasing: true
                                    scale: histArea.pressed ? 0.95 : (histArea.containsMouse ? 1.05 : 1.0)

                                    Behavior on scale {
                                        NumberAnimation {
                                            duration: (root.animEnabled && !root.isClosing) ? animStyle.scaleDuration : 0
                                            easing.type: animStyle.smoothEasing
                                        }
                                    }
                                    Behavior on radius {
                                        NumberAnimation {
                                            duration: (root.animEnabled && !root.isClosing) ? animStyle.microDuration : 0
                                            easing.type: animStyle.smoothEasing
                                        }
                                    }
                                    Behavior on color {
                                        ColorAnimation {
                                            duration: (root.animEnabled && !root.isClosing) ? animStyle.fadeDuration : 0
                                            easing.type: animStyle.smoothEasing
                                        }
                                    }
                                    Behavior on border.color {
                                        ColorAnimation {
                                            duration: (root.animEnabled && !root.isClosing) ? animStyle.fadeDuration : 0
                                            easing.type: animStyle.smoothEasing
                                        }
                                    }

                                    Text {
                                        anchors.centerIn: parent
                                        text: "󰋚"
                                        color: root.showHistory ? root.themePrimary : root.themeText
                                        font.pixelSize: 16
                                        font.family: root.iconFontFamily
                                        style: Text.Raised
                                        styleColor: Qt.rgba(0, 0, 0, 0.75)
                                        Behavior on color {
                                            ColorAnimation {
                                                duration: (root.animEnabled && !root.isClosing) ? animStyle.fadeDuration : 0
                                                easing.type: animStyle.smoothEasing
                                            }
                                        }
                                    }

                                    MouseArea {
                                        id: histArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.showHistory = !root.showHistory
                                    }
                                }

                                Rectangle {
                                    width: 34
                                    height: 34
                                    radius: closeArea.containsMouse ? 11 : 9
                                    color: closeArea.containsMouse ? Qt.alpha(root.themePrimary, 0.25) : root.themeSurface
                                    border.width: 1
                                    border.color: closeArea.containsMouse ? root.themePrimary : Qt.rgba(255, 255, 255, 0.12)
                                    antialiasing: true
                                    scale: closeArea.pressed ? 0.92 : (closeArea.containsMouse ? 1.05 : 1.0)

                                    Behavior on scale {
                                        NumberAnimation {
                                            duration: (root.animEnabled && !root.isClosing) ? animStyle.scaleDuration : 0
                                            easing.type: animStyle.smoothEasing
                                        }
                                    }
                                    Behavior on radius {
                                        NumberAnimation {
                                            duration: (root.animEnabled && !root.isClosing) ? animStyle.microDuration : 0
                                            easing.type: animStyle.smoothEasing
                                        }
                                    }
                                    Behavior on color {
                                        ColorAnimation {
                                            duration: (root.animEnabled && !root.isClosing) ? animStyle.fadeDuration : 0
                                            easing.type: animStyle.smoothEasing
                                        }
                                    }
                                    Behavior on border.color {
                                        ColorAnimation {
                                            duration: (root.animEnabled && !root.isClosing) ? animStyle.fadeDuration : 0
                                            easing.type: animStyle.smoothEasing
                                        }
                                    }

                                    Text {
                                        anchors.centerIn: parent
                                        text: "󰅖"
                                        color: closeArea.containsMouse ? root.themePrimary : root.themeTextMuted
                                        font.pixelSize: 14
                                        font.family: root.iconFontFamily
                                    }

                                    MouseArea {
                                        id: closeArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.quitApp()
                                    }
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 112
                                radius: Math.max(10, root.themeRounding - 6)
                                color: root.themeSurface
                                border.width: 1
                                border.color: Qt.rgba(255, 255, 255, 0.12)
                                antialiasing: true

                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 18
                                    anchors.rightMargin: 18
                                    anchors.topMargin: 14
                                    anchors.bottomMargin: 14
                                    spacing: 4

                                    Text {
                                        Layout.fillWidth: true
                                        Layout.alignment: Qt.AlignRight
                                        text: root.calcResult !== "" ? root.calcInput : (root.prevExpr !== "" ? root.prevExpr : " ")
                                        color: root.themePrimary
                                        opacity: 0.85
                                        font.pixelSize: 14
                                        font.weight: Font.Medium
                                        font.family: root.fontFamily
                                        horizontalAlignment: Text.AlignRight
                                        elide: Text.ElideLeft
                                        style: Text.Raised
                                        styleColor: Qt.rgba(0, 0, 0, 0.75)

                                        Behavior on color {
                                            ColorAnimation {
                                                duration: (root.animEnabled && !root.isClosing) ? animStyle.fadeDuration : 0
                                                easing.type: animStyle.smoothEasing
                                            }
                                        }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        Layout.alignment: Qt.AlignRight
                                        text: root.calcResult !== "" ? root.calcResult : (root.calcInput !== "" ? root.calcInput : "0")
                                        color: root.calcResult === "Error" ? "#ff6b6b" : root.themeText
                                        font.pixelSize: root.calcInput.length > 12 ? 28 : 40
                                        font.weight: Font.Bold
                                        font.family: root.fontFamily
                                        horizontalAlignment: Text.AlignRight
                                        verticalAlignment: Text.AlignVCenter
                                        elide: Text.ElideLeft
                                        style: Text.Raised
                                        styleColor: Qt.rgba(0, 0, 0, 0.85)

                                        Behavior on font.pixelSize {
                                            NumberAnimation {
                                                duration: (root.animEnabled && !root.isClosing) ? animStyle.morphDuration : 0
                                                easing.type: animStyle.expoEasing
                                            }
                                        }
                                        Behavior on color {
                                            ColorAnimation {
                                                duration: (root.animEnabled && !root.isClosing) ? animStyle.fadeDuration : 0
                                                easing.type: animStyle.smoothEasing
                                            }
                                        }
                                    }
                                }
                            }

                            RowLayout {
                                spacing: 10

                                GridLayout {
                                    opacity: root.isExpertMode ? 1.0 : 0.0
                                    visible: opacity > 0
                                    columns: 2
                                    columnSpacing: 10
                                    rowSpacing: 10

                                    Behavior on opacity {
                                        NumberAnimation {
                                            duration: (root.animEnabled && !root.isClosing) ? animStyle.fadeDuration : 0
                                            easing.type: animStyle.smoothEasing
                                        }
                                    }

                                    Repeater {
                                        model: [
                                            {t: "sin", v: "sin(", c: "expert"}, {t: "cos", v: "cos(", c: "expert"},
                                            {t: "tan", v: "tan(", c: "expert"}, {t: "√x", v: "√(", c: "expert"},
                                            {t: "ln", v: "ln(", c: "expert"}, {t: "log", v: "log(", c: "expert"},
                                            {t: "π", v: "π", c: "expert"}, {t: "e", v: "e", c: "expert"},
                                            {t: "x²", v: "^2", c: "expert"}, {t: "xʸ", v: "^", c: "expert"}
                                        ]
                                        delegate: calcBtnDelegate
                                    }
                                }

                                GridLayout {
                                    columns: 4
                                    columnSpacing: 10
                                    rowSpacing: 10

                                    Repeater {
                                        model: [
                                            {t: "AC", v: "", c: "clear", type: "clear"}, {t: "(", v: "(", c: "op"}, {t: ")", v: ")", c: "op"}, {t: "÷", v: "÷", c: "op"},
                                            {t: "7", v: "7", c: "num"}, {t: "8", v: "8", c: "num"}, {t: "9", v: "9", c: "num"}, {t: "×", v: "×", c: "op"},
                                            {t: "4", v: "4", c: "num"}, {t: "5", v: "5", c: "num"}, {t: "6", v: "6", c: "num"}, {t: "-", v: "-", c: "op"},
                                            {t: "1", v: "1", c: "num"}, {t: "2", v: "2", c: "num"}, {t: "3", v: "3", c: "num"}, {t: "+", v: "+", c: "op"},
                                            {t: "0", v: "0", c: "num"}, {t: ".", v: ".", c: "num"}, {t: "󰁮", v: "", c: "action", type: "backspace"}, {t: "=", v: "", c: "equal", type: "equals"}
                                        ]
                                        delegate: calcBtnDelegate
                                    }
                                }
                            }
                        }

                        Rectangle {
                            opacity: root.showHistory ? 1.0 : 0.0
                            visible: opacity > 0
                            Layout.preferredWidth: 1
                            Layout.fillHeight: true
                            color: Qt.rgba(255, 255, 255, 0.12)

                            Behavior on opacity {
                                NumberAnimation {
                                    duration: (root.animEnabled && !root.isClosing) ? animStyle.fadeDuration : 0
                                    easing.type: animStyle.smoothEasing
                                }
                            }
                        }

                        ColumnLayout {
                            Layout.preferredWidth: root.showHistory ? 320 : 0
                            opacity: root.showHistory ? 1.0 : 0.0
                            visible: Layout.preferredWidth > 0 || opacity > 0
                            Layout.fillHeight: true
                            spacing: 12
                            clip: true

                            Behavior on Layout.preferredWidth {
                                NumberAnimation {
                                    duration: (root.animEnabled && !root.isClosing) ? animStyle.morphDuration : 0
                                    easing.type: animStyle.expoEasing
                                }
                            }

                            Behavior on opacity {
                                NumberAnimation {
                                    duration: (root.animEnabled && !root.isClosing) ? animStyle.fadeDuration : 0
                                    easing.type: animStyle.smoothEasing
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                Layout.leftMargin: 4
                                Layout.rightMargin: 4
                                spacing: 8

                                Text {
                                    text: "History"
                                    color: root.themeText
                                    font.pixelSize: 17
                                    font.weight: Font.Bold
                                    font.family: root.fontFamily
                                    style: Text.Raised
                                    styleColor: Qt.rgba(0, 0, 0, 0.85)
                                    Layout.fillWidth: true
                                }

                                Rectangle {
                                    visible: historyModel.count > 0
                                    width: clearRow.implicitWidth + 20
                                    height: 30
                                    radius: 9
                                    color: trashArea.containsMouse
                                           ? Qt.rgba(0.93, 0.26, 0.26, 0.32)
                                           : root.themeSurface
                                    border.width: 1
                                    border.color: trashArea.containsMouse ? "#ff6b6b" : Qt.rgba(255, 255, 255, 0.12)
                                    antialiasing: true
                                    scale: trashArea.pressed ? 0.95 : (trashArea.containsMouse ? 1.04 : 1.0)

                                    Behavior on scale {
                                        NumberAnimation {
                                            duration: (root.animEnabled && !root.isClosing) ? animStyle.scaleDuration : 0
                                            easing.type: animStyle.smoothEasing
                                        }
                                    }
                                    Behavior on color {
                                        ColorAnimation {
                                            duration: (root.animEnabled && !root.isClosing) ? animStyle.fadeDuration : 0
                                            easing.type: animStyle.smoothEasing
                                        }
                                    }
                                    Behavior on border.color {
                                        ColorAnimation {
                                            duration: (root.animEnabled && !root.isClosing) ? animStyle.fadeDuration : 0
                                            easing.type: animStyle.smoothEasing
                                        }
                                    }

                                    RowLayout {
                                        id: clearRow
                                        anchors.centerIn: parent
                                        spacing: 6
                                        Text {
                                            text: "󰆴"
                                            color: trashArea.containsMouse ? "#ff6b6b" : root.themeTextMuted
                                            font.pixelSize: 13
                                            font.family: root.iconFontFamily
                                            Behavior on color {
                                                ColorAnimation {
                                                    duration: (root.animEnabled && !root.isClosing) ? animStyle.microDuration : 0
                                                    easing.type: animStyle.smoothEasing
                                                }
                                            }
                                        }
                                        Text {
                                            text: "Clear"
                                            color: trashArea.containsMouse ? "#ff6b6b" : root.themeText
                                            font.pixelSize: 11
                                            font.weight: Font.Bold
                                            font.family: root.fontFamily
                                            style: Text.Raised
                                            styleColor: Qt.rgba(0, 0, 0, 0.65)
                                            Behavior on color {
                                                ColorAnimation {
                                                    duration: (root.animEnabled && !root.isClosing) ? animStyle.microDuration : 0
                                                    easing.type: animStyle.smoothEasing
                                                }
                                            }
                                        }
                                    }
                                    MouseArea {
                                        id: trashArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.clearHistory()
                                    }
                                }
                            }

                            ListView {
                                id: histList
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                model: historyModel
                                spacing: 4
                                clip: true

                                add: Transition {
                                    ParallelAnimation {
                                        NumberAnimation {
                                            property: "opacity"
                                            from: 0.0
                                            to: 1.0
                                            duration: (root.animEnabled && !root.isClosing) ? animStyle.fadeDuration : 0
                                            easing.type: animStyle.smoothEasing
                                        }
                                        NumberAnimation {
                                            property: "scale"
                                            from: 0.96
                                            to: 1.0
                                            duration: (root.animEnabled && !root.isClosing) ? animStyle.morphDuration : 0
                                            easing.type: animStyle.expoEasing
                                        }
                                    }
                                }

                                displaced: Transition {
                                    NumberAnimation {
                                        properties: "x,y"
                                        duration: (root.animEnabled && !root.isClosing) ? animStyle.morphDuration : 0
                                        easing.type: animStyle.expoEasing
                                    }
                                }

                                ScrollBar.vertical: ScrollBar {
                                    id: vbar
                                    active: histList.moving || histList.flicking || hovered
                                    policy: ScrollBar.AsNeeded
                                    contentItem: Rectangle {
                                        implicitWidth: 4
                                        radius: 2
                                        color: vbar.pressed ? root.themePrimary : Qt.alpha(root.themeTextMuted, 0.35)
                                    }
                                }

                                delegate: Item {
                                    width: histList.width
                                    implicitHeight: histCard.implicitHeight + 6

                                    Rectangle {
                                        id: histCard
                                        anchors.fill: parent
                                        anchors.leftMargin: 4
                                        anchors.rightMargin: vbar.visible ? 12 : 4
                                        anchors.topMargin: 3
                                        anchors.bottomMargin: 3
                                        implicitHeight: histCardLayout.implicitHeight + 22

                                        radius: Math.max(10, root.themeRounding - 6)
                                        color: histItemArea.containsMouse
                                               ? root.mixColor(root.themeBackground, root.themePrimary, 0.16, 0.58)
                                               : root.themeSurface
                                        border.width: 1
                                        border.color: histItemArea.containsMouse ? Qt.alpha(root.themePrimary, 0.65) : Qt.rgba(255, 255, 255, 0.12)
                                        antialiasing: true

                                        scale: histItemArea.pressed ? 0.97 : (histItemArea.containsMouse ? 1.015 : 1.0)

                                        Behavior on scale {
                                            NumberAnimation {
                                                duration: (root.animEnabled && !root.isClosing) ? animStyle.scaleDuration : 0
                                                easing.type: animStyle.smoothEasing
                                            }
                                        }
                                        Behavior on border.color {
                                            ColorAnimation {
                                                duration: (root.animEnabled && !root.isClosing) ? animStyle.fadeDuration : 0
                                                easing.type: animStyle.smoothEasing
                                            }
                                        }
                                        Behavior on color {
                                            ColorAnimation {
                                                duration: (root.animEnabled && !root.isClosing) ? animStyle.fadeDuration : 0
                                                easing.type: animStyle.smoothEasing
                                            }
                                        }

                                        RowLayout {
                                            id: histCardLayout
                                            anchors.fill: parent
                                            anchors.leftMargin: 14
                                            anchors.rightMargin: 14
                                            anchors.topMargin: 11
                                            anchors.bottomMargin: 11
                                            spacing: 12

                                            Rectangle {
                                                Layout.alignment: Qt.AlignVCenter
                                                width: 34
                                                height: 34
                                                radius: 10
                                                color: Qt.alpha(root.themePrimary, 0.16)
                                                border.width: 1
                                                border.color: Qt.alpha(root.themePrimary, 0.35)
                                                antialiasing: true

                                                Text {
                                                    anchors.centerIn: parent
                                                    text: "󰪚"
                                                    color: root.themePrimary
                                                    font.pixelSize: 16
                                                    font.family: root.iconFontFamily
                                                }
                                            }

                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 3

                                                RowLayout {
                                                    Layout.fillWidth: true

                                                    Text {
                                                        text: root.formatTimeAgo(model.time)
                                                        color: root.themeTextMuted
                                                        font.pixelSize: 10
                                                        font.weight: Font.Medium
                                                        font.family: root.fontFamily
                                                        style: Text.Raised
                                                        styleColor: Qt.rgba(0, 0, 0, 0.65)
                                                    }

                                                    Item { Layout.fillWidth: true }

                                                    Text {
                                                        text: model.expr + " ="
                                                        color: root.themePrimary
                                                        opacity: 0.85
                                                        font.pixelSize: 12
                                                        font.family: root.fontFamily
                                                        horizontalAlignment: Text.AlignRight
                                                        elide: Text.ElideLeft
                                                        style: Text.Raised
                                                        styleColor: Qt.rgba(0, 0, 0, 0.65)
                                                    }
                                                }

                                                Text {
                                                    Layout.fillWidth: true
                                                    Layout.alignment: Qt.AlignRight
                                                    text: model.res
                                                    color: root.themeText
                                                    font.pixelSize: 20
                                                    font.weight: Font.Bold
                                                    font.family: root.fontFamily
                                                    horizontalAlignment: Text.AlignRight
                                                    elide: Text.ElideLeft
                                                    style: Text.Raised
                                                    styleColor: Qt.rgba(0, 0, 0, 0.85)
                                                }
                                            }
                                        }

                                        MouseArea {
                                            id: histItemArea
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                root.prevExpr = model.expr + " ="
                                                root.calcInput = model.res
                                                root.calcResult = ""
                                                root.isCalculated = true
                                            }
                                        }
                                    }
                                }
                            }

                            Item {
                                visible: historyModel.count === 0
                                Layout.fillWidth: true
                                Layout.fillHeight: true

                                ColumnLayout {
                                    anchors.centerIn: parent
                                    spacing: 12
                                    Rectangle {
                                        Layout.alignment: Qt.AlignHCenter
                                        width: 54
                                        height: 54
                                        radius: 16
                                        color: root.themeSurface
                                        border.width: 1
                                        border.color: Qt.alpha(root.themePrimary, 0.35)
                                        antialiasing: true
                                        Text {
                                            anchors.centerIn: parent
                                            text: "󰋚"
                                            color: root.themePrimary
                                            opacity: 0.75
                                            font.pixelSize: 24
                                            font.family: root.iconFontFamily
                                        }
                                    }
                                    ColumnLayout {
                                        spacing: 3
                                        Layout.alignment: Qt.AlignHCenter
                                        Text {
                                            Layout.alignment: Qt.AlignHCenter
                                            text: "No History Yet"
                                            color: root.themeText
                                            font.pixelSize: 14
                                            font.weight: Font.Bold
                                            font.family: root.fontFamily
                                            style: Text.Raised
                                            styleColor: Qt.rgba(0, 0, 0, 0.8)
                                        }
                                        Text {
                                            Layout.alignment: Qt.AlignHCenter
                                            text: "Calculations will appear here"
                                            color: root.themeTextMuted
                                            font.pixelSize: 11
                                            font.family: root.fontFamily
                                            style: Text.Raised
                                            styleColor: Qt.rgba(0, 0, 0, 0.65)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    Component {
        id: calcBtnDelegate
        Rectangle {
            property string btnCategory: modelData.c
            property string btnType: modelData.type !== undefined ? modelData.type : "default"

            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumWidth: 68
            Layout.minimumHeight: 56

            radius: Math.max(10, root.themeRounding - 8)
            antialiasing: true

            scale: btnArea.pressed ? 0.93 : (btnArea.containsMouse ? 1.04 : 1.0)

            Behavior on scale {
                NumberAnimation {
                    duration: (root.animEnabled && !root.isClosing) ? animStyle.scaleDuration : 0
                    easing.type: animStyle.smoothEasing
                }
            }

            color: {
                if (btnCategory === "equal") {
                    return btnArea.containsMouse ? Qt.lighter(root.themePrimary, 1.1) : root.themePrimary
                }
                if (btnCategory === "clear") {
                    return btnArea.containsMouse
                           ? Qt.rgba(0.93, 0.26, 0.26, 0.32)
                           : Qt.rgba(0.93, 0.26, 0.26, 0.18)
                }
                if (btnCategory === "op") {
                    return btnArea.containsMouse
                           ? root.mixColor(root.themeBackground, root.themePrimary, 0.28, 0.65)
                           : root.mixColor(root.themeBackground, root.themePrimary, 0.18, 0.55)
                }
                if (btnCategory === "expert") {
                    return btnArea.containsMouse
                           ? root.mixColor(root.themeBackground, root.themePrimary, 0.22, 0.60)
                           : root.themeSurface
                }
                return btnArea.containsMouse ? root.themeSurfaceHover : root.themeSurface
            }

            border.width: 1
            border.color: {
                if (btnCategory === "equal") return Qt.rgba(255, 255, 255, 0.35)
                if (btnCategory === "clear") return Qt.rgba(0.93, 0.26, 0.26, btnArea.containsMouse ? 0.65 : 0.38)
                if (btnCategory === "op") return Qt.alpha(root.themePrimary, btnArea.containsMouse ? 0.65 : 0.35)
                if (btnCategory === "expert") return Qt.alpha(root.themePrimary, btnArea.containsMouse ? 0.55 : 0.25)
                return btnArea.containsMouse ? Qt.alpha(root.themePrimary, 0.45) : Qt.rgba(255, 255, 255, 0.12)
            }

            Behavior on color {
                ColorAnimation {
                    duration: (root.animEnabled && !root.isClosing) ? animStyle.fadeDuration : 0
                    easing.type: animStyle.smoothEasing
                }
            }
            Behavior on border.color {
                ColorAnimation {
                    duration: (root.animEnabled && !root.isClosing) ? animStyle.fadeDuration : 0
                    easing.type: animStyle.smoothEasing
                }
            }

            Text {
                anchors.centerIn: parent
                text: modelData.t
                font.family: btnType === "backspace" ? root.iconFontFamily : root.fontFamily
                font.pixelSize: (btnCategory === "expert") ? 15 : 18
                font.weight: (btnCategory === "equal" || btnCategory === "clear" || btnCategory === "num" || btnCategory === "op") ? Font.Bold : Font.DemiBold
                style: btnCategory === "equal" ? Text.Normal : Text.Raised
                styleColor: Qt.rgba(0, 0, 0, 0.75)
                color: {
                    if (btnCategory === "equal") return "#0d0e11"
                    if (btnCategory === "clear") return "#ff6b6b"
                    if (btnCategory === "op") return root.themePrimary
                    if (btnCategory === "expert") return Qt.lighter(root.themePrimary, 1.15)
                    return root.themeText
                }

                scale: btnArea.containsMouse ? 1.06 : 1.0

                Behavior on scale {
                    NumberAnimation {
                        duration: (root.animEnabled && !root.isClosing) ? animStyle.microDuration : 0
                        easing.type: animStyle.smoothEasing
                    }
                }
                Behavior on color {
                    ColorAnimation {
                        duration: (root.animEnabled && !root.isClosing) ? animStyle.microDuration : 0
                        easing.type: animStyle.smoothEasing
                    }
                }
            }

            MouseArea {
                id: btnArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    root.handleInput(modelData.v, btnType)
                }
            }
        }
    }
}