import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Hyprland
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import QtQuick.Window

Scope {
    id: root

    property bool isPrimaryInstance: false

    Process {
        id: singleInstanceLock
        stdinEnabled: true
        command: ["bash", "-c", "exec flock -n \"${XDG_RUNTIME_DIR:-/tmp}/qs-rgbcontrol-v2.lock\" bash -c 'echo OK; read -r'"]
        running: true
        stdout: SplitParser {
            onRead: data => {
                if (data.trim() === "OK") {
                    root.isPrimaryInstance = true
                }
            }
        }
        onExited: (exitCode, exitStatus) => {
            if (!root.isPrimaryInstance) {
                Qt.quit()
            }
        }
    }

    Shortcut {
        sequence: "Escape"
        context: Qt.ApplicationShortcut
        onActivated: {
            if (!root.isPrimaryInstance || root.isClosing) return
            if (root.isPickingColor) root.isPickingColor = false
            else if (root.isEditingCustom) root.isEditingCustom = false
            else root.quitApp()
        }
    }

    property string fontFamily: "Adwaita Sans"
    property string iconFontFamily: "Symbols Nerd Font, FiraCode Nerd Font, JetBrainsMono Nerd Font, sans-serif"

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

    property int themeRounding: 22
    property int themeBorderSize: 2
    property real themeBgAlpha: 0.25
    property bool animEnabled: true
    property int animDuration: 220
    property bool isClosing: false

    property color themeBackground: "#0d0e11"
    property color themeSurface: Qt.rgba(0, 0, 0, 0.42)
    property color themeBorder: "#ffb3af"
    property color themePrimary: "#ffb3af"
    property string rawThemeHex: "ffb3af"
    property color themeText: "#FFFFFF"
    property color themeTextMuted: "#D4D4D8"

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
        root.isClosing = true
        singleInstanceLock.write("exit\n")
        singleInstanceLock.running = false
        Qt.quit()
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
                    root.rawThemeHex = match[1]
                    root.themeBorder = "#" + match[1]
                    root.themePrimary = "#" + match[1]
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

    property int rgbBrightness: 2
    property int rgbSpeed: 2
    property bool rgbPowerState: false

    property string savedName: "Ocean Wave"
    property string savedType: "wave"
    property string savedColors: ""

    Process { id: actionProcess }
    Process { id: fileProcess }

    Process {
        id: initProcess
        command: ["bash", "-c", `mkdir -p "${Quickshell.env("HOME")}/.config/quickshell/json" && if [ ! -f "${Quickshell.env("HOME")}/.config/quickshell/json/rgb_custom.json" ]; then echo "[]" > "${Quickshell.env("HOME")}/.config/quickshell/json/rgb_custom.json"; fi`]
        running: root.isPrimaryInstance
        onExited: {
            customPresetsReader.path = root.customPresetsFile
            customPresetsReader.reload()
        }
    }

    function togglePower() {
        root.rgbPowerState = !root.rgbPowerState
        if (!root.rgbPowerState) {
            actionProcess.running = false
            actionProcess.command = ["bash", "-c", "legionaura off"]
            actionProcess.running = true
        } else {
            executeAuraCommand(root.savedName, root.savedType, root.savedColors, true)
        }
    }

    function applyCurrentSettings() {
        if (!root.rgbPowerState) return
        executeAuraCommand(root.savedName, root.savedType, root.savedColors, true)
    }

    function executeAuraCommand(cmdName, cmdType, cmdColors, skipSave) {
        if (!skipSave) {
            root.savedName = cmdName
            root.savedType = cmdType
            root.savedColors = cmdColors
            root.rgbPowerState = true
        }

        let finalCmd = ""
        if (cmdType === "dynamic") {
            finalCmd = `legionaura static ${root.rawThemeHex} ${root.rawThemeHex} ${root.rawThemeHex} ${root.rawThemeHex} --brightness ${root.rgbBrightness}`
        } else if (cmdType === "static") {
            finalCmd = `legionaura static ${cmdColors} --brightness ${root.rgbBrightness}`
        } else if (cmdType === "wave") {
            finalCmd = `legionaura wave ltr --speed ${root.rgbSpeed} --brightness ${root.rgbBrightness}`
        } else if (cmdType === "hue") {
            finalCmd = `legionaura hue --speed ${root.rgbSpeed} --brightness ${root.rgbBrightness}`
        } else if (cmdType === "breath") {
            finalCmd = `legionaura breath ${cmdColors} --speed ${root.rgbSpeed} --brightness ${root.rgbBrightness}`
        }

        actionProcess.running = false
        actionProcess.command = ["bash", "-c", finalCmd]
        actionProcess.running = true
    }

    function rgbToHex(r, g, b) {
        return ((1 << 24) + (r << 16) + (g << 8) + b).toString(16).slice(1).toLowerCase()
    }
    function hexToRgb(hex) {
        let clean = hex.replace("#", "")
        if (clean.length === 3) clean = clean.split('').map(c => c + c).join('')
        let num = parseInt(clean, 16)
        return {
            r: (num >> 16) & 255,
            g: (num >> 8) & 255,
            b: num & 255
        }
    }

    property string customPresetsFile: Quickshell.env("HOME") + "/.config/quickshell/json/rgb_custom.json"
    property var defaultPresets: [
        { name: "Dynamic Theme", type: "dynamic", colors: "", icon: "󰏘", isCustom: false },
        { name: "Matrix Green", type: "static", colors: "00ff44 00cc33 00ff88 00aa22", icon: "󰘧", isCustom: false },
        { name: "Cyberpunk", type: "static", colors: "ff00ff 00ffff ff00ff 00ffff", icon: "󰢹", isCustom: false },
        { name: "Hacker Red", type: "static", colors: "ff0033 cc0000 ff4444 990000", icon: "󰞋", isCustom: false },
        { name: "Neon Mix", type: "static", colors: "00ffff ff00ff 00aaff ff44cc", icon: "󰹑", isCustom: false },
        { name: "RGB Classic", type: "static", colors: "ff0000 00ff00 0000ff ffff00", icon: "󰴾", isCustom: false },
        { name: "Sunset Fire", type: "static", colors: "ff2200 ff6600 ffaa00 ffff00", icon: "󰖨", isCustom: false },
        { name: "Forest", type: "static", colors: "00ff00 228b22 32cd32 00fa9a", icon: "󰔎", isCustom: false },
        { name: "Blood Moon", type: "static", colors: "ff0000 8b0000 800000 4b0082", icon: "󰸌", isCustom: false },
        { name: "Miami", type: "static", colors: "ff00cc 00ffff ff00cc 00ffff", icon: "󰽉", isCustom: false },
        { name: "Toxic", type: "static", colors: "adff2f 7fff00 32cd32 00ff00", icon: "󰜡", isCustom: false },
        { name: "Royal Gold", type: "static", colors: "ffd700 ddaa00 ffd700 ddaa00", icon: "󰠓", isCustom: false },
        { name: "Vaporwave", type: "static", colors: "ff00ff 00ffff ff00ff 00ffff", icon: "󰽉", isCustom: false },
        { name: "Ice Frost", type: "static", colors: "aaddff ffffff aaddff ffffff", icon: "󰜡", isCustom: false },
        { name: "Lavender", type: "static", colors: "e6a8d7 c8a2c8 e6a8d7 c8a2c8", icon: "󰆤", isCustom: false },
        { name: "Cotton Candy", type: "static", colors: "ffbcd9 b2e1ff ffbcd9 b2e1ff", icon: "󰋋", isCustom: false },
        { name: "Outrun", type: "static", colors: "ff0055 5500ff ff0055 5500ff", icon: "󰐎", isCustom: false },
        { name: "Deep Sea", type: "static", colors: "000055 0055aa 00aaff 00ffff", icon: "󰝤", isCustom: false },
        { name: "Volcano", type: "static", colors: "330000 ff0000 ff5500 ffaa00", icon: "󰈸", isCustom: false },
        { name: "Aurora", type: "static", colors: "00ff88 00ffff aaffff 00ff88", icon: "󰼓", isCustom: false },
        { name: "Amethyst", type: "static", colors: "8800ff aa00ff dd00ff ff00ff", icon: "󰋉", isCustom: false },
        { name: "Emerald", type: "static", colors: "00aa55 00ff55 55ff55 00aa55", icon: "󰴿", isCustom: false },
        { name: "Ruby", type: "static", colors: "aa0022 ff0022 ff5555 aa0022", icon: "󰓎", isCustom: false },
        { name: "Silver", type: "static", colors: "aaaaaa cccccc eeeeee aaaaaa", icon: "󰢹", isCustom: false },
        { name: "Ocean Wave", type: "wave", colors: "", icon: "󰈈", isCustom: false },
        { name: "Rainbow Hue", type: "hue", colors: "", icon: "󰮯", isCustom: false },
        { name: "Breath Green", type: "breath", colors: "00ff88 00ff88 00ff88 00ff88", icon: "󰖔", isCustom: false },
        { name: "Breath Fire", type: "breath", colors: "ff2200 ff2200 ff2200 ff2200", icon: "󰖔", isCustom: false },
        { name: "Breath Ice", type: "breath", colors: "00ffff 00ffff 00ffff 00ffff", icon: "󰖔", isCustom: false },
        { name: "Breath Void", type: "breath", colors: "5500ff 5500ff 5500ff 5500ff", icon: "󰖔", isCustom: false }
    ]

    ListModel { id: presetModel }

    ListModel {
        id: customZoneModel
        ListElement { name: "Zone 1"; colorHex: "ff0000" }
        ListElement { name: "Zone 2"; colorHex: "00ff00" }
        ListElement { name: "Zone 3"; colorHex: "0000ff" }
        ListElement { name: "Zone 4"; colorHex: "ffff00" }
    }

    function rebuildPresetModel(jsonText) {
        presetModel.clear()
        defaultPresets.forEach(p => presetModel.append(p))
        if (!jsonText || jsonText.trim() === "") return

        try {
            let parsed = JSON.parse(jsonText)
            if (Array.isArray(parsed)) {
                parsed.forEach(p => {
                    if (p.name && p.type && p.colors !== undefined) {
                        presetModel.append({
                            name: p.name,
                            type: p.type,
                            colors: p.colors,
                            icon: "",
                            isCustom: true
                        })
                    }
                })
            }
        } catch(e) {}
    }

    FileView {
        id: customPresetsReader
        watchChanges: false
        onLoaded: root.rebuildPresetModel(text())
    }

    function syncCustomPresetsToFile() {
        let arr = []
        for (let i = 0; i < presetModel.count; i++) {
            let item = presetModel.get(i)
            if (item.isCustom) {
                arr.push({ name: item.name, type: item.type, colors: item.colors })
            }
        }
        let jsonStr = JSON.stringify(arr)
        let cmd = `cat << 'EOF' > "${root.customPresetsFile}"\n${jsonStr}\nEOF`
        fileProcess.running = false
        fileProcess.command = ["bash", "-c", cmd]
        fileProcess.running = true
    }

    function saveNewCustomPreset(name, type, colors) {
        let safeName = name.trim() === "" ? "Custom Preset" : name.trim()
        root.executeAuraCommand(safeName, type, colors, false)
        presetModel.append({ name: safeName, type: type, colors: colors, icon: "", isCustom: true })
        syncCustomPresetsToFile()
        root.isEditingCustom = false
    }

    function deleteCustomPreset(idx) {
        presetModel.remove(idx)
        syncCustomPresetsToFile()
    }

    Component.onCompleted: {
        root.updateTargetMonitor()
        if (root.targetMonitorName === "") fallbackMonitorTimer.start()
        colorFile.reload()
        generalConfigFile.reload()
        animConfigFile.reload()
    }

    property bool isEditingCustom: false
    property bool isPickingColor: false
    property int activeZoneIndex: -1
    property int pickerR: 255
    property int pickerG: 0
    property int pickerB: 0
    property string pickerHex: "#" + root.rgbToHex(pickerR, pickerG, pickerB)

    Variants {
        model: Quickshell.screens

        delegate: PanelWindow {
            id: win
            required property var modelData
            screen: modelData

            property bool isTargetMonitor: modelData && modelData.name === root.targetMonitorName
            visible: modelData !== null && root.isPrimaryInstance && root.targetMonitorName !== "" && isTargetMonitor && !root.isClosing

            property int cardWidth: screen ? Math.min(1100, screen.width - 48) : 1100
            property int cardHeight: screen ? Math.min(800, screen.height - 48) : 800

            WlrLayershell.namespace: "qs-rgbcontrol"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: (root.isPrimaryInstance && isTargetMonitor && !root.isClosing && !root.isEditingCustom && !root.isPickingColor) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            exclusiveZone: -1

            anchors { top: true; left: true }
            margins {
                top: screen ? Math.max(0, Math.round((screen.height - cardHeight) / 2)) : 0
                left: screen ? Math.max(0, Math.round((screen.width - cardWidth) / 2)) : 0
            }

            implicitWidth: cardWidth
            implicitHeight: cardHeight
            color: "transparent"

            Item {
                id: mainCard
                anchors.fill: parent
                focus: root.isPrimaryInstance && isTargetMonitor && !root.isEditingCustom && !root.isPickingColor
                enabled: !root.isClosing

                property bool shown: false
                property bool settled: false
                property bool panelVisible: root.isPrimaryInstance && shown && !root.isClosing

                layer.enabled: root.animEnabled && !settled && !root.isClosing
                layer.smooth: true

                Component.onCompleted: {
                    shown = true
                    if (root.isPrimaryInstance) settleTimer.start()
                    if (focus) forceActiveFocus()
                }

                Connections {
                    target: root
                    function onIsPrimaryInstanceChanged() {
                        if (root.isPrimaryInstance) settleTimer.start()
                        if (root.isPrimaryInstance && win.isTargetMonitor && !root.isEditingCustom && !root.isPickingColor) {
                            mainCard.forceActiveFocus()
                        }
                    }
                    function onIsEditingCustomChanged() {
                        if (!root.isEditingCustom && !root.isPickingColor && root.isPrimaryInstance && win.isTargetMonitor) {
                            mainCard.forceActiveFocus()
                        }
                    }
                    function onIsPickingColorChanged() {
                        if (!root.isEditingCustom && !root.isPickingColor && root.isPrimaryInstance && win.isTargetMonitor) {
                            mainCard.forceActiveFocus()
                        }
                    }
                }

                Keys.onEscapePressed: (event) => {
                    if (root.isClosing) return
                    event.accepted = true
                    if (root.isPickingColor) root.isPickingColor = false
                    else if (root.isEditingCustom) root.isEditingCustom = false
                    else root.quitApp()
                }

                Timer {
                    id: settleTimer
                    interval: animStyle.enterDuration + 40
                    repeat: false
                    onTriggered: mainCard.settled = true
                }

                opacity: panelVisible ? 1.0 : 0.0
                scale: panelVisible ? 1.0 : 0.94

                transform: Translate {
                    y: mainCard.panelVisible ? 0 : 12

                    Behavior on y {
                        NumberAnimation {
                            duration: (root.animEnabled && !root.isClosing && mainCard.panelVisible) ? animStyle.enterDuration : 0
                            easing.type: animStyle.expoEasing
                        }
                    }
                }

                Behavior on scale {
                    NumberAnimation {
                        duration: (root.animEnabled && !root.isClosing && mainCard.panelVisible) ? animStyle.enterDuration : 0
                        easing.type: animStyle.expoEasing
                    }
                }

                Behavior on opacity {
                    NumberAnimation {
                        duration: (root.animEnabled && !root.isClosing && mainCard.panelVisible) ? animStyle.fadeDuration : 0
                        easing.type: animStyle.smoothEasing
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    radius: root.themeRounding
                    border.width: root.themeBorderSize
                    border.color: Qt.alpha(root.themePrimary, 0.35)
                    color: Qt.alpha(root.themeBackground, root.themeBgAlpha)
                    antialiasing: true
                    clip: true
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 26
                    spacing: 20

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 16

                        Rectangle {
                            width: 44
                            height: 44
                            radius: Math.max(10, root.themeRounding - 8)
                            color: Qt.alpha(root.themePrimary, 0.16)
                            border.width: 1
                            border.color: Qt.alpha(root.themePrimary, 0.35)
                            antialiasing: true
                            Text {
                                anchors.centerIn: parent
                                text: "󰌌"
                                font.pixelSize: 22
                                color: root.themePrimary
                                font.family: root.iconFontFamily
                            }
                        }

                        ColumnLayout {
                            spacing: 2
                            Layout.alignment: Qt.AlignVCenter
                            Text {
                                text: "Lenovo LOQ RGB Controller"
                                font.pixelSize: 20
                                font.weight: Font.Bold
                                color: root.themeText
                                font.family: root.fontFamily
                                style: Text.Raised
                                styleColor: Qt.rgba(0, 0, 0, 0.85)
                            }
                            Text {
                                text: "Legionaura Service Integration"
                                font.pixelSize: 13
                                font.weight: Font.Medium
                                color: root.themeTextMuted
                                font.family: root.fontFamily
                                style: Text.Raised
                                styleColor: Qt.rgba(0, 0, 0, 0.75)
                            }
                        }

                        Item { Layout.fillWidth: true }

                        Rectangle {
                            width: 38
                            height: 38
                            radius: addHover.containsMouse ? 13 : 19
                            color: addHover.containsMouse ? Qt.alpha(root.themePrimary, 0.25) : Qt.rgba(0, 0, 0, 0.45)
                            border.width: 1
                            border.color: addHover.containsMouse ? root.themePrimary : Qt.rgba(255, 255, 255, 0.14)
                            antialiasing: true
                            scale: addHover.pressed ? 0.92 : (addHover.containsMouse ? 1.05 : 1.0)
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
                                text: "󰐕"
                                font.pixelSize: 18
                                color: addHover.containsMouse ? root.themePrimary : root.themeText
                                font.family: root.iconFontFamily
                                Behavior on color {
                                    ColorAnimation {
                                        duration: (root.animEnabled && !root.isClosing) ? animStyle.microDuration : 0
                                        easing.type: animStyle.smoothEasing
                                    }
                                }
                            }
                            MouseArea {
                                id: addHover
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.isEditingCustom = true
                            }
                        }

                        Rectangle {
                            width: 38
                            height: 38
                            radius: closeHover.containsMouse ? 13 : 19
                            color: closeHover.containsMouse ? Qt.alpha(root.themePrimary, 0.25) : Qt.rgba(0, 0, 0, 0.45)
                            border.width: 1
                            border.color: closeHover.containsMouse ? root.themePrimary : Qt.rgba(255, 255, 255, 0.14)
                            antialiasing: true
                            scale: closeHover.pressed ? 0.92 : (closeHover.containsMouse ? 1.05 : 1.0)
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
                                font.pixelSize: 18
                                color: closeHover.containsMouse ? root.themePrimary : root.themeText
                                font.family: root.iconFontFamily
                                Behavior on color {
                                    ColorAnimation {
                                        duration: (root.animEnabled && !root.isClosing) ? animStyle.microDuration : 0
                                        easing.type: animStyle.smoothEasing
                                    }
                                }
                            }
                            MouseArea {
                                id: closeHover
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.quitApp()
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 64
                        radius: Math.max(10, root.themeRounding - 6)
                        color: root.themeSurface
                        border.width: 1
                        border.color: Qt.rgba(255, 255, 255, 0.12)
                        antialiasing: true

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            anchors.topMargin: 12
                            anchors.bottomMargin: 12
                            spacing: 20

                            RowLayout {
                                spacing: 12
                                Text {
                                    text: "󰃠"
                                    font.pixelSize: 20
                                    color: root.themePrimary
                                    Layout.alignment: Qt.AlignVCenter
                                    font.family: root.iconFontFamily
                                }
                                Text {
                                    text: "Brightness"
                                    font.pixelSize: 14
                                    font.weight: Font.Bold
                                    color: root.themeText
                                    Layout.alignment: Qt.AlignVCenter
                                    font.family: root.fontFamily
                                    style: Text.Raised
                                    styleColor: Qt.rgba(0, 0, 0, 0.75)
                                }
                                RowLayout {
                                    spacing: 8
                                    Repeater {
                                        model: [1, 2]
                                        Rectangle {
                                            width: 40
                                            height: 34
                                            radius: Math.max(8, root.themeRounding - 12)
                                            color: root.rgbBrightness === modelData ? root.themePrimary : Qt.rgba(0, 0, 0, 0.42)
                                            border.width: 1
                                            border.color: root.rgbBrightness === modelData ? root.themePrimary : Qt.rgba(255, 255, 255, 0.12)
                                            antialiasing: true
                                            scale: briMouse.pressed ? 0.92 : (briMouse.containsMouse ? 1.05 : 1.0)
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
                                            Text {
                                                anchors.centerIn: parent
                                                text: modelData
                                                font.weight: Font.Bold
                                                font.pixelSize: 14
                                                font.family: root.fontFamily
                                                color: root.rgbBrightness === modelData ? "#000000" : "#FFFFFF"
                                                Behavior on color {
                                                    ColorAnimation {
                                                        duration: (root.animEnabled && !root.isClosing) ? animStyle.fadeDuration : 0
                                                        easing.type: animStyle.smoothEasing
                                                    }
                                                }
                                            }
                                            MouseArea {
                                                id: briMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: { root.rgbBrightness = modelData; root.applyCurrentSettings() }
                                            }
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                width: 1
                                height: 24
                                color: Qt.rgba(255, 255, 255, 0.12)
                                Layout.alignment: Qt.AlignVCenter
                            }

                            RowLayout {
                                spacing: 12
                                Text {
                                    text: "󰓅"
                                    font.pixelSize: 20
                                    color: root.themePrimary
                                    Layout.alignment: Qt.AlignVCenter
                                    font.family: root.iconFontFamily
                                }
                                Text {
                                    text: "Speed"
                                    font.pixelSize: 14
                                    font.weight: Font.Bold
                                    color: root.themeText
                                    Layout.alignment: Qt.AlignVCenter
                                    font.family: root.fontFamily
                                    style: Text.Raised
                                    styleColor: Qt.rgba(0, 0, 0, 0.75)
                                }
                                RowLayout {
                                    spacing: 8
                                    Repeater {
                                        model: [1, 2, 3, 4]
                                        Rectangle {
                                            width: 40
                                            height: 34
                                            radius: Math.max(8, root.themeRounding - 12)
                                            color: root.rgbSpeed === modelData ? root.themePrimary : Qt.rgba(0, 0, 0, 0.42)
                                            border.width: 1
                                            border.color: root.rgbSpeed === modelData ? root.themePrimary : Qt.rgba(255, 255, 255, 0.12)
                                            antialiasing: true
                                            scale: spdMouse.pressed ? 0.92 : (spdMouse.containsMouse ? 1.05 : 1.0)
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
                                            Text {
                                                anchors.centerIn: parent
                                                text: modelData
                                                font.weight: Font.Bold
                                                font.pixelSize: 14
                                                font.family: root.fontFamily
                                                color: root.rgbSpeed === modelData ? "#000000" : "#FFFFFF"
                                                Behavior on color {
                                                    ColorAnimation {
                                                        duration: (root.animEnabled && !root.isClosing) ? animStyle.fadeDuration : 0
                                                        easing.type: animStyle.smoothEasing
                                                    }
                                                }
                                            }
                                            MouseArea {
                                                id: spdMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: { root.rgbSpeed = modelData; root.applyCurrentSettings() }
                                            }
                                        }
                                    }
                                }
                            }

                            Item { Layout.fillWidth: true }

                            Rectangle {
                                Layout.alignment: Qt.AlignVCenter
                                width: 56
                                height: 36
                                radius: 18
                                color: root.rgbPowerState ? Qt.alpha(root.themePrimary, 0.25) : Qt.rgba(0, 0, 0, 0.45)
                                border.width: 1.5
                                border.color: root.rgbPowerState ? root.themePrimary : Qt.rgba(255, 255, 255, 0.14)
                                antialiasing: true
                                scale: pwrMouse.pressed ? 0.92 : (pwrMouse.containsMouse ? 1.05 : 1.0)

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

                                Text {
                                    anchors.centerIn: parent
                                    text: "󰐥"
                                    font.pixelSize: 18
                                    font.family: root.iconFontFamily
                                    color: root.rgbPowerState ? root.themePrimary : root.themeTextMuted
                                    Behavior on color {
                                        ColorAnimation {
                                            duration: (root.animEnabled && !root.isClosing) ? animStyle.fadeDuration : 0
                                            easing.type: animStyle.smoothEasing
                                        }
                                    }
                                }
                                MouseArea {
                                    id: pwrMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.togglePower()
                                }
                            }
                        }
                    }

                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        GridView {
                            id: presetGrid
                            anchors.fill: parent
                            model: presetModel
                            cellWidth: Math.floor(width / 5)
                            cellHeight: Math.floor(height / 6)
                            clip: true
                            interactive: true
                            boundsBehavior: Flickable.StopAtBounds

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
                                        from: 0.95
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

                            delegate: Item {
                                id: presetDelegate
                                property int itemIndex: index
                                width: GridView.view.cellWidth
                                height: GridView.view.cellHeight
                                z: presetMouse.containsMouse ? 10 : 1

                                Rectangle {
                                    id: cardRect
                                    anchors.fill: parent
                                    anchors.margins: 7
                                    radius: Math.max(10, root.themeRounding - 6)
                                    antialiasing: true

                                    property bool isActive: root.savedName === model.name && root.rgbPowerState

                                    color: isActive ? Qt.alpha(root.themePrimary, 0.24) : (presetMouse.containsMouse ? Qt.alpha(root.themePrimary, 0.14) : root.themeSurface)
                                    border.width: isActive ? 1.5 : 1
                                    border.color: isActive ? root.themePrimary : (presetMouse.containsMouse ? Qt.alpha(root.themePrimary, 0.45) : Qt.rgba(255, 255, 255, 0.12))

                                    scale: presetMouse.pressed ? 0.96 : (presetMouse.containsMouse ? 1.03 : 1.0)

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

                                    MouseArea {
                                        id: presetMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.executeAuraCommand(model.name, model.type, model.colors, false)
                                    }

                                    ColumnLayout {
                                        anchors.centerIn: parent
                                        width: parent.width - 20
                                        spacing: 4

                                        Text {
                                            Layout.alignment: Qt.AlignHCenter
                                            text: model.icon
                                            font.pixelSize: 26
                                            font.family: root.iconFontFamily
                                            color: cardRect.isActive || presetMouse.containsMouse ? root.themePrimary : Qt.alpha(root.themePrimary, 0.95)
                                            visible: !model.isCustom
                                            Behavior on color {
                                                ColorAnimation {
                                                    duration: (root.animEnabled && !root.isClosing) ? animStyle.fadeDuration : 0
                                                    easing.type: animStyle.smoothEasing
                                                }
                                            }
                                        }

                                        Text {
                                            Layout.alignment: Qt.AlignHCenter
                                            Layout.maximumWidth: parent.width
                                            horizontalAlignment: Text.AlignHCenter
                                            elide: Text.ElideRight
                                            text: model.name
                                            font.pixelSize: 13
                                            font.weight: cardRect.isActive ? Font.Bold : Font.DemiBold
                                            color: cardRect.isActive ? "#FFFFFF" : root.themeText
                                            font.family: root.fontFamily
                                            style: Text.Raised
                                            styleColor: Qt.rgba(0, 0, 0, 0.80)
                                            Behavior on color {
                                                ColorAnimation {
                                                    duration: (root.animEnabled && !root.isClosing) ? animStyle.fadeDuration : 0
                                                    easing.type: animStyle.smoothEasing
                                                }
                                            }
                                        }
                                    }

                                    Rectangle {
                                        width: 24
                                        height: 24
                                        radius: 12
                                        anchors { top: parent.top; right: parent.right; margins: 8 }
                                        color: delHover.containsMouse ? "#ff4b6e" : Qt.rgba(0, 0, 0, 0.45)
                                        border.width: 1
                                        border.color: delHover.containsMouse ? "#ff4b6e" : Qt.rgba(255, 255, 255, 0.14)
                                        antialiasing: true
                                        scale: delHover.pressed ? 0.90 : (delHover.containsMouse ? 1.06 : 1.0)

                                        opacity: model.isCustom && (presetMouse.containsMouse || delHover.containsMouse) ? 1.0 : 0.0
                                        visible: opacity > 0

                                        Behavior on scale {
                                            NumberAnimation {
                                                duration: (root.animEnabled && !root.isClosing) ? animStyle.scaleDuration : 0
                                                easing.type: animStyle.smoothEasing
                                            }
                                        }
                                        Behavior on opacity {
                                            NumberAnimation {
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

                                        Text {
                                            anchors.centerIn: parent
                                            text: "󰅖"
                                            font.pixelSize: 12
                                            color: "#FFFFFF"
                                            font.family: root.iconFontFamily
                                        }

                                        MouseArea {
                                            id: delHover
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            preventStealing: true
                                            propagateComposedEvents: false
                                            onClicked: (mouse) => {
                                                mouse.accepted = true
                                                root.deleteCustomPreset(presetDelegate.itemIndex)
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
    }

    Variants {
        model: Quickshell.screens

        delegate: PanelWindow {
            id: customWin
            required property var modelData
            screen: modelData

            property bool isTargetMonitor: modelData && modelData.name === root.targetMonitorName
            visible: modelData !== null && root.isPrimaryInstance && root.targetMonitorName !== "" && isTargetMonitor && root.isEditingCustom && !root.isClosing

            property int cardWidth: screen ? Math.min(600, screen.width - 96) : 600
            property int cardHeight: screen ? Math.min(460, screen.height - 96) : 460

            WlrLayershell.namespace: "qs-rgbcontrol-modal"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: (visible && !root.isPickingColor) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            exclusiveZone: -1

            anchors { top: true; left: true }
            margins {
                top: screen ? Math.max(0, Math.round((screen.height - cardHeight) / 2)) : 0
                left: screen ? Math.max(0, Math.round((screen.width - cardWidth) / 2)) : 0
            }

            implicitWidth: cardWidth
            implicitHeight: cardHeight
            color: "transparent"

            Item {
                id: customPresetEditor
                anchors.fill: parent
                focus: customWin.visible && !root.isPickingColor
                onFocusChanged: if (focus) forceActiveFocus()

                property bool settled: false
                property bool modalVisible: root.isEditingCustom && !root.isClosing
                property string customEffectType: "static"

                layer.enabled: root.animEnabled && !settled && !root.isClosing
                layer.smooth: true

                onModalVisibleChanged: {
                    if (modalVisible) {
                        settled = false
                        customSettleTimer.restart()
                    }
                }

                Timer {
                    id: customSettleTimer
                    interval: animStyle.enterDuration + 40
                    repeat: false
                    onTriggered: customPresetEditor.settled = true
                }

                Keys.onEscapePressed: (event) => {
                    if (root.isClosing) return
                    event.accepted = true
                    if (root.isPickingColor) root.isPickingColor = false
                    else root.isEditingCustom = false
                }

                opacity: modalVisible ? 1.0 : 0.0
                scale: modalVisible ? 1.0 : 0.94

                transform: Translate {
                    y: customPresetEditor.modalVisible ? 0 : 12

                    Behavior on y {
                        NumberAnimation {
                            duration: (root.animEnabled && !root.isClosing) ? (customPresetEditor.modalVisible ? animStyle.enterDuration : animStyle.exitDuration) : 0
                            easing.type: customPresetEditor.modalVisible ? animStyle.expoEasing : animStyle.exitEasing
                        }
                    }
                }

                Behavior on scale {
                    NumberAnimation {
                        duration: (root.animEnabled && !root.isClosing) ? (customPresetEditor.modalVisible ? animStyle.enterDuration : animStyle.exitDuration) : 0
                        easing.type: customPresetEditor.modalVisible ? animStyle.expoEasing : animStyle.exitEasing
                    }
                }

                Behavior on opacity {
                    NumberAnimation {
                        duration: (root.animEnabled && !root.isClosing) ? animStyle.fadeDuration : 0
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

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 32
                    spacing: 22

                    Text {
                        text: "Create Custom 4-Zone Preset"
                        font.pixelSize: 20
                        font.weight: Font.Bold
                        color: root.themeText
                        font.family: root.fontFamily
                        style: Text.Raised
                        styleColor: Qt.rgba(0, 0, 0, 0.85)
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 46
                        color: root.themeSurface
                        radius: Math.max(10, root.themeRounding - 10)
                        border.width: 1
                        border.color: customNameInput.activeFocus ? root.themePrimary : Qt.rgba(255, 255, 255, 0.12)
                        antialiasing: true
                        Behavior on border.color {
                            ColorAnimation {
                                duration: (root.animEnabled && !root.isClosing) ? animStyle.fadeDuration : 0
                                easing.type: animStyle.smoothEasing
                            }
                        }
                        TextInput {
                            id: customNameInput
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14
                            anchors.topMargin: 4
                            anchors.bottomMargin: 4
                            verticalAlignment: TextInput.AlignVCenter
                            color: root.themeText
                            font.pixelSize: 15
                            font.family: root.fontFamily
                            text: "My Custom Preset"
                            selectByMouse: true
                            clip: true
                            Keys.onEscapePressed: (event) => {
                                if (root.isClosing) return
                                event.accepted = true
                                root.isEditingCustom = false
                            }
                        }
                    }

                    RowLayout {
                        spacing: 16
                        Text {
                            text: "Animation:"
                            color: root.themeTextMuted
                            font.pixelSize: 15
                            font.weight: Font.DemiBold
                            font.family: root.fontFamily
                            style: Text.Raised
                            styleColor: Qt.rgba(0, 0, 0, 0.75)
                        }
                        Repeater {
                            model: ["static", "breath"]
                            Rectangle {
                                width: 100
                                height: 38
                                radius: Math.max(10, root.themeRounding - 10)
                                color: customPresetEditor.customEffectType === modelData ? root.themePrimary : root.themeSurface
                                border.width: 1
                                border.color: customPresetEditor.customEffectType === modelData ? root.themePrimary : Qt.rgba(255, 255, 255, 0.12)
                                antialiasing: true
                                scale: effMouse.pressed ? 0.93 : (effMouse.containsMouse ? 1.04 : 1.0)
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
                                Text {
                                    anchors.centerIn: parent
                                    text: modelData.charAt(0).toUpperCase() + modelData.slice(1)
                                    font.weight: Font.Bold
                                    font.family: root.fontFamily
                                    color: customPresetEditor.customEffectType === modelData ? "#000000" : root.themeText
                                    Behavior on color {
                                        ColorAnimation {
                                            duration: (root.animEnabled && !root.isClosing) ? animStyle.fadeDuration : 0
                                            easing.type: animStyle.smoothEasing
                                        }
                                    }
                                }
                                MouseArea {
                                    id: effMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: customPresetEditor.customEffectType = modelData
                                }
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignHCenter
                        spacing: 24

                        Repeater {
                            model: customZoneModel
                            ColumnLayout {
                                spacing: 10
                                Text {
                                    text: model.name
                                    color: root.themeTextMuted
                                    font.pixelSize: 14
                                    font.weight: Font.DemiBold
                                    font.family: root.fontFamily
                                    Layout.alignment: Qt.AlignHCenter
                                    style: Text.Raised
                                    styleColor: Qt.rgba(0, 0, 0, 0.75)
                                }

                                Rectangle {
                                    width: 90
                                    height: 50
                                    radius: 10
                                    color: "#" + model.colorHex
                                    border.width: 1
                                    border.color: Qt.rgba(255, 255, 255, 0.25)
                                    antialiasing: true
                                    scale: zoneMouse.pressed ? 0.93 : (zoneMouse.containsMouse ? 1.05 : 1.0)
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

                                    MouseArea {
                                        id: zoneMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            root.activeZoneIndex = index
                                            let rgb = root.hexToRgb(model.colorHex)
                                            root.pickerR = rgb.r
                                            root.pickerG = rgb.g
                                            root.pickerB = rgb.b
                                            root.isPickingColor = true
                                        }
                                    }
                                }
                                Text {
                                    text: "#" + model.colorHex.toUpperCase()
                                    color: root.themeText
                                    font.pixelSize: 14
                                    font.family: root.fontFamily
                                    Layout.alignment: Qt.AlignHCenter
                                    style: Text.Raised
                                    styleColor: Qt.rgba(0, 0, 0, 0.75)
                                }
                            }
                        }
                    }

                    Item { Layout.fillHeight: true }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignRight
                        spacing: 12
                        Rectangle {
                            width: 100
                            height: 42
                            radius: Math.max(10, root.themeRounding - 10)
                            color: cancelEditMouse.containsMouse ? Qt.rgba(255, 255, 255, 0.12) : root.themeSurface
                            border.width: 1
                            border.color: Qt.rgba(255, 255, 255, 0.14)
                            antialiasing: true
                            scale: cancelEditMouse.pressed ? 0.93 : (cancelEditMouse.containsMouse ? 1.04 : 1.0)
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
                            Text {
                                anchors.centerIn: parent
                                text: "Cancel"
                                font.pixelSize: 15
                                font.family: root.fontFamily
                                color: root.themeText
                            }
                            MouseArea {
                                id: cancelEditMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.isEditingCustom = false
                            }
                        }
                        Rectangle {
                            width: 140
                            height: 42
                            radius: Math.max(10, root.themeRounding - 10)
                            color: saveEditMouse.containsMouse ? Qt.alpha(root.themePrimary, 0.28) : Qt.alpha(root.themePrimary, 0.18)
                            border.width: 1
                            border.color: root.themePrimary
                            antialiasing: true
                            scale: saveEditMouse.pressed ? 0.93 : (saveEditMouse.containsMouse ? 1.04 : 1.0)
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
                            Text {
                                anchors.centerIn: parent
                                text: "Save Preset"
                                font.pixelSize: 15
                                font.weight: Font.Bold
                                font.family: root.fontFamily
                                color: root.themePrimary
                            }
                            MouseArea {
                                id: saveEditMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    let c1 = customZoneModel.get(0).colorHex
                                    let c2 = customZoneModel.get(1).colorHex
                                    let c3 = customZoneModel.get(2).colorHex
                                    let c4 = customZoneModel.get(3).colorHex
                                    let finalColors = `${c1} ${c2} ${c3} ${c4}`

                                    root.saveNewCustomPreset(customNameInput.text, customPresetEditor.customEffectType, finalColors)

                                    customNameInput.text = "My Custom Preset"
                                    customPresetEditor.customEffectType = "static"
                                    customZoneModel.setProperty(0, "colorHex", "ff0000")
                                    customZoneModel.setProperty(1, "colorHex", "00ff00")
                                    customZoneModel.setProperty(2, "colorHex", "0000ff")
                                    customZoneModel.setProperty(3, "colorHex", "ffff00")
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    Variants {
        model: Quickshell.screens

        delegate: PanelWindow {
            id: pickerWin
            required property var modelData
            screen: modelData

            property bool isTargetMonitor: modelData && modelData.name === root.targetMonitorName
            visible: modelData !== null && root.isPrimaryInstance && root.targetMonitorName !== "" && isTargetMonitor && root.isPickingColor && !root.isClosing

            property int cardWidth: screen ? Math.min(440, screen.width - 96) : 440
            property int cardHeight: screen ? Math.min(380, screen.height - 96) : 380

            WlrLayershell.namespace: "qs-rgbcontrol-modal"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            exclusiveZone: -1

            anchors { top: true; left: true }
            margins {
                top: screen ? Math.max(0, Math.round((screen.height - cardHeight) / 2)) : 0
                left: screen ? Math.max(0, Math.round((screen.width - cardWidth) / 2)) : 0
            }

            implicitWidth: cardWidth
            implicitHeight: cardHeight
            color: "transparent"

            Item {
                id: colorPickerCard
                anchors.fill: parent
                focus: pickerWin.visible
                onFocusChanged: if (focus) forceActiveFocus()

                property bool settled: false
                property bool modalVisible: root.isPickingColor && !root.isClosing

                layer.enabled: root.animEnabled && !settled && !root.isClosing
                layer.smooth: true

                onModalVisibleChanged: {
                    if (modalVisible) {
                        settled = false
                        pickerSettleTimer.restart()
                    }
                }

                Timer {
                    id: pickerSettleTimer
                    interval: animStyle.enterDuration + 40
                    repeat: false
                    onTriggered: colorPickerCard.settled = true
                }

                Keys.onEscapePressed: (event) => {
                    if (root.isClosing) return
                    event.accepted = true
                    root.isPickingColor = false
                }

                opacity: modalVisible ? 1.0 : 0.0
                scale: modalVisible ? 1.0 : 0.94

                transform: Translate {
                    y: colorPickerCard.modalVisible ? 0 : 12

                    Behavior on y {
                        NumberAnimation {
                            duration: (root.animEnabled && !root.isClosing) ? (colorPickerCard.modalVisible ? animStyle.enterDuration : animStyle.exitDuration) : 0
                            easing.type: colorPickerCard.modalVisible ? animStyle.expoEasing : animStyle.exitEasing
                        }
                    }
                }

                Behavior on scale {
                    NumberAnimation {
                        duration: (root.animEnabled && !root.isClosing) ? (colorPickerCard.modalVisible ? animStyle.enterDuration : animStyle.exitDuration) : 0
                        easing.type: colorPickerCard.modalVisible ? animStyle.expoEasing : animStyle.exitEasing
                    }
                }

                Behavior on opacity {
                    NumberAnimation {
                        duration: (root.animEnabled && !root.isClosing) ? animStyle.fadeDuration : 0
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

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 30
                    spacing: 18

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 18
                        Rectangle {
                            width: 58
                            height: 58
                            radius: 12
                            color: root.pickerHex
                            border.width: 1
                            border.color: Qt.rgba(255, 255, 255, 0.25)
                            antialiasing: true
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 4
                            Text {
                                text: "Select Zone Color"
                                color: root.themeText
                                font.pixelSize: 18
                                font.weight: Font.Bold
                                font.family: root.fontFamily
                                style: Text.Raised
                                styleColor: Qt.rgba(0, 0, 0, 0.85)
                            }
                            Text {
                                text: root.pickerHex.toUpperCase()
                                color: root.themeTextMuted
                                font.pixelSize: 14
                                font.family: root.fontFamily
                                style: Text.Raised
                                styleColor: Qt.rgba(0, 0, 0, 0.75)
                            }
                        }
                    }

                    Item { Layout.preferredHeight: 6 }

                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 32
                        RowLayout {
                            anchors.fill: parent
                            spacing: 12
                            Text {
                                text: "R"
                                color: root.themeTextMuted
                                font.weight: Font.Bold
                                font.pixelSize: 15
                                font.family: root.fontFamily
                                Layout.preferredWidth: 16
                            }
                            Item {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width
                                    height: 10
                                    radius: 5
                                    color: "#ff0000"
                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 5
                                        gradient: Gradient {
                                            orientation: Gradient.Horizontal
                                            GradientStop { position: 0.0; color: "#FF000000" }
                                            GradientStop { position: 1.0; color: "#00000000" }
                                        }
                                    }
                                }
                                Rectangle {
                                    width: 22
                                    height: 22
                                    radius: 11
                                    anchors.verticalCenter: parent.verticalCenter
                                    x: Math.max(0, Math.min(parent.width - 22, (root.pickerR / 255) * (parent.width - 22)))
                                    color: "#ffffff"
                                    border.width: 2
                                    border.color: "#333333"
                                    antialiasing: true
                                    scale: rSliderMouse.pressed ? 1.15 : (rSliderMouse.containsMouse ? 1.08 : 1.0)
                                    Behavior on scale {
                                        NumberAnimation {
                                            duration: (root.animEnabled && !root.isClosing) ? animStyle.microDuration : 0
                                            easing.type: animStyle.smoothEasing
                                        }
                                    }
                                }
                                MouseArea {
                                    id: rSliderMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    preventStealing: true
                                    function updateVal(mx) { root.pickerR = Math.round((Math.max(0, Math.min(mx - 11, width - 22)) / Math.max(1, width - 22)) * 255) }
                                    onPressed: updateVal(mouseX)
                                    onPositionChanged: if (pressed) updateVal(mouseX)
                                }
                            }
                            Text {
                                text: root.pickerR.toString().padStart(3, '0')
                                color: root.themeText
                                font.pixelSize: 14
                                font.family: root.fontFamily
                                Layout.preferredWidth: 32
                                horizontalAlignment: Text.AlignRight
                            }
                        }
                    }

                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 32
                        RowLayout {
                            anchors.fill: parent
                            spacing: 12
                            Text {
                                text: "G"
                                color: root.themeTextMuted
                                font.weight: Font.Bold
                                font.pixelSize: 15
                                font.family: root.fontFamily
                                Layout.preferredWidth: 16
                            }
                            Item {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width
                                    height: 10
                                    radius: 5
                                    color: "#00ff00"
                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 5
                                        gradient: Gradient {
                                            orientation: Gradient.Horizontal
                                            GradientStop { position: 0.0; color: "#FF000000" }
                                            GradientStop { position: 1.0; color: "#00000000" }
                                        }
                                    }
                                }
                                Rectangle {
                                    width: 22
                                    height: 22
                                    radius: 11
                                    anchors.verticalCenter: parent.verticalCenter
                                    x: Math.max(0, Math.min(parent.width - 22, (root.pickerG / 255) * (parent.width - 22)))
                                    color: "#ffffff"
                                    border.width: 2
                                    border.color: "#333333"
                                    antialiasing: true
                                    scale: gSliderMouse.pressed ? 1.15 : (gSliderMouse.containsMouse ? 1.08 : 1.0)
                                    Behavior on scale {
                                        NumberAnimation {
                                            duration: (root.animEnabled && !root.isClosing) ? animStyle.microDuration : 0
                                            easing.type: animStyle.smoothEasing
                                        }
                                    }
                                }
                                MouseArea {
                                    id: gSliderMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    preventStealing: true
                                    function updateVal(mx) { root.pickerG = Math.round((Math.max(0, Math.min(mx - 11, width - 22)) / Math.max(1, width - 22)) * 255) }
                                    onPressed: updateVal(mouseX)
                                    onPositionChanged: if (pressed) updateVal(mouseX)
                                }
                            }
                            Text {
                                text: root.pickerG.toString().padStart(3, '0')
                                color: root.themeText
                                font.pixelSize: 14
                                font.family: root.fontFamily
                                Layout.preferredWidth: 32
                                horizontalAlignment: Text.AlignRight
                            }
                        }
                    }

                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 32
                        RowLayout {
                            anchors.fill: parent
                            spacing: 12
                            Text {
                                text: "B"
                                color: root.themeTextMuted
                                font.weight: Font.Bold
                                font.pixelSize: 15
                                font.family: root.fontFamily
                                Layout.preferredWidth: 16
                            }
                            Item {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width
                                    height: 10
                                    radius: 5
                                    color: "#0000ff"
                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 5
                                        gradient: Gradient {
                                            orientation: Gradient.Horizontal
                                            GradientStop { position: 0.0; color: "#FF000000" }
                                            GradientStop { position: 1.0; color: "#00000000" }
                                        }
                                    }
                                }
                                Rectangle {
                                    width: 22
                                    height: 22
                                    radius: 11
                                    anchors.verticalCenter: parent.verticalCenter
                                    x: Math.max(0, Math.min(parent.width - 22, (root.pickerB / 255) * (parent.width - 22)))
                                    color: "#ffffff"
                                    border.width: 2
                                    border.color: "#333333"
                                    antialiasing: true
                                    scale: bSliderMouse.pressed ? 1.15 : (bSliderMouse.containsMouse ? 1.08 : 1.0)
                                    Behavior on scale {
                                        NumberAnimation {
                                            duration: (root.animEnabled && !root.isClosing) ? animStyle.microDuration : 0
                                            easing.type: animStyle.smoothEasing
                                        }
                                    }
                                }
                                MouseArea {
                                    id: bSliderMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    preventStealing: true
                                    function updateVal(mx) { root.pickerB = Math.round((Math.max(0, Math.min(mx - 11, width - 22)) / Math.max(1, width - 22)) * 255) }
                                    onPressed: updateVal(mouseX)
                                    onPositionChanged: if (pressed) updateVal(mouseX)
                                }
                            }
                            Text {
                                text: root.pickerB.toString().padStart(3, '0')
                                color: root.themeText
                                font.pixelSize: 14
                                font.family: root.fontFamily
                                Layout.preferredWidth: 32
                                horizontalAlignment: Text.AlignRight
                            }
                        }
                    }

                    Item { Layout.fillHeight: true }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignRight
                        spacing: 12
                        Rectangle {
                            width: 100
                            height: 42
                            radius: Math.max(10, root.themeRounding - 10)
                            color: cancelPickMouse.containsMouse ? Qt.rgba(255, 255, 255, 0.12) : root.themeSurface
                            border.width: 1
                            border.color: Qt.rgba(255, 255, 255, 0.14)
                            antialiasing: true
                            scale: cancelPickMouse.pressed ? 0.93 : (cancelPickMouse.containsMouse ? 1.04 : 1.0)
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
                            Text {
                                anchors.centerIn: parent
                                text: "Cancel"
                                font.pixelSize: 15
                                font.family: root.fontFamily
                                color: root.themeText
                            }
                            MouseArea {
                                id: cancelPickMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.isPickingColor = false
                            }
                        }
                        Rectangle {
                            width: 120
                            height: 42
                            radius: Math.max(10, root.themeRounding - 10)
                            color: applyPickMouse.containsMouse ? Qt.alpha(root.themePrimary, 0.28) : Qt.alpha(root.themePrimary, 0.18)
                            border.width: 1
                            border.color: root.themePrimary
                            antialiasing: true
                            scale: applyPickMouse.pressed ? 0.93 : (applyPickMouse.containsMouse ? 1.04 : 1.0)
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
                            Text {
                                anchors.centerIn: parent
                                text: "Apply"
                                font.pixelSize: 15
                                font.weight: Font.Bold
                                font.family: root.fontFamily
                                color: root.themePrimary
                            }
                            MouseArea {
                                id: applyPickMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (root.activeZoneIndex >= 0) {
                                        customZoneModel.setProperty(root.activeZoneIndex, "colorHex", root.rgbToHex(root.pickerR, root.pickerG, root.pickerB))
                                    }
                                    root.isPickingColor = false
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}