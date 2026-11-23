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

    function mixColor(c1, c2, ratio, alphaVal) {
        let col1 = Qt.color(c1)
        let col2 = Qt.color(c2)
        let r = col1.r * (1 - ratio) + col2.r * ratio
        let g = col1.g * (1 - ratio) + col2.g * ratio
        let b = col1.b * (1 - ratio) + col2.b * ratio
        return Qt.rgba(r, g, b, alphaVal)
    }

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

    property bool isOpened: false
    property bool isClosing: false
    property bool panelVisible: isOpened && !isClosing
    property string pendingCommand: ""
    property string targetMonitorName: ""
    property int selectedIndex: 3
    property string uptimeString: "System Active"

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

    property string scriptPath: Quickshell.env("HOME") + "/.config/hypr/scripts/qs_dialog.sh"

    Process {
        id: uptimeProcess
        command: [
            "bash", "-c",
            "UP=$(uptime -p 2>/dev/null | sed 's/^up //; s/ hours\\?/h/; s/ minutes\\?/m/; s/ days\\?/d/; s/,//g'); [ -z \"$UP\" ] && UP='Active'; printf 'Uptime: %s\\n' \"$UP\""
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                let s = text.trim()
                if (s !== "") root.uptimeString = s
            }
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
                    root.themeBorder = "#" + match[1]
                    root.themePrimary = "#" + match[1]
                }
                let bgMatch = content.match(/background\s*=\s*"rgb\(([a-fA-F0-9]{6})\)"/) || content.match(/background\s*=\s*"#([a-fA-F0-9]{6})"/)
                if (bgMatch && bgMatch[1]) {
                    root.themeBackground = "#" + bgMatch[1]
                }
            } catch (e) {}
        }
    }

    FileView {
        id: generalFile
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

    Timer {
        id: openAnimTimer
        interval: 16
        repeat: false
        onTriggered: root.isOpened = true
    }

    Component.onCompleted: {
        root.updateTargetMonitor()
        if (root.targetMonitorName === "") {
            fallbackMonitorTimer.start()
        }

        colorFile.reload()
        generalFile.reload()
        animConfigFile.reload()
        uptimeProcess.running = true
        openAnimTimer.start()
    }

    function executeCommand(cmd) {
        if (root.isClosing) return
        root.isClosing = true
        root.pendingCommand = cmd
        if (cmd !== "") {
            let envPrefix = "export HYPRLAND_INSTANCE_SIGNATURE='" + (Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") || "") + "'; " +
                             "export WAYLAND_DISPLAY='" + (Quickshell.env("WAYLAND_DISPLAY") || "") + "'; " +
                             "export XDG_RUNTIME_DIR='" + (Quickshell.env("XDG_RUNTIME_DIR") || "") + "'; "

            Quickshell.execDetached(["bash", "-c", envPrefix + "nohup " + cmd + " >/dev/null 2>&1 &"])
        }
        Qt.quit()
    }

    function executeByIndex(idx) {
        switch (idx) {
            case 0:
                root.executeCommand(root.scriptPath + " lockscreen open")
                break
            case 1:
                root.executeCommand("loginctl terminate-user $USER")
                break
            case 2:
                root.executeCommand("systemctl reboot")
                break
            case 3:
                root.executeCommand("systemctl poweroff")
                break
        }
    }

    function dismissMenu() {
        if (root.isClosing) return
        root.isClosing = true
        Qt.quit()
    }

    Shortcut {
        sequence: "Escape"
        context: Qt.ApplicationShortcut
        onActivated: root.dismissMenu()
    }

    component PowerBtn : Item {
        id: btnRoot
        property int btnIndex: 0
        property string iconText: ""
        property string labelText: ""
        property string shortcutKey: ""
        property string cmd: ""
        property color hoverColor: root.themePrimary
        property bool isSelected: root.selectedIndex === btnIndex
        property bool isHighlighted: (btnMouse.containsMouse || btnRoot.isSelected) && !root.isClosing

        width: 118
        height: 146
        z: isHighlighted ? 10 : 1

        scale: btnMouse.pressed ? 0.96 : (isHighlighted ? 1.035 : 1.0)
        Behavior on scale {
            NumberAnimation {
                duration: (root.animEnabled && !root.isClosing) ? animStyle.scaleDuration : 0
                easing.type: animStyle.smoothEasing
            }
        }

        Rectangle {
            anchors.fill: parent
            radius: Math.max(10, root.themeRounding - 6)
            color: btnRoot.isHighlighted
                   ? Qt.alpha(btnRoot.hoverColor, 0.22)
                   : root.themeSurface
            border.width: btnRoot.isHighlighted ? 1.5 : 1
            border.color: btnRoot.isHighlighted
                          ? btnRoot.hoverColor
                          : Qt.rgba(255, 255, 255, 0.12)
            antialiasing: true

            Behavior on color {
                ColorAnimation { duration: (root.animEnabled && !root.isClosing) ? animStyle.fadeDuration : 0; easing.type: animStyle.smoothEasing }
            }
            Behavior on border.color {
                ColorAnimation { duration: (root.animEnabled && !root.isClosing) ? animStyle.fadeDuration : 0; easing.type: animStyle.smoothEasing }
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.topMargin: 16
                anchors.bottomMargin: 14
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 10

                Rectangle {
                    Layout.alignment: Qt.AlignHCenter
                    width: 48
                    height: 48
                    radius: btnRoot.isHighlighted ? 15 : 13
                    color: btnRoot.isHighlighted
                           ? Qt.alpha(btnRoot.hoverColor, 0.26)
                           : Qt.alpha(btnRoot.hoverColor, 0.14)
                    border.width: 1
                    border.color: btnRoot.isHighlighted
                                  ? btnRoot.hoverColor
                                  : Qt.alpha(btnRoot.hoverColor, 0.35)
                    antialiasing: true

                    scale: btnRoot.isHighlighted ? 1.06 : 1.0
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
                        ColorAnimation { duration: (root.animEnabled && !root.isClosing) ? animStyle.fadeDuration : 0; easing.type: animStyle.smoothEasing }
                    }
                    Behavior on border.color {
                        ColorAnimation { duration: (root.animEnabled && !root.isClosing) ? animStyle.fadeDuration : 0; easing.type: animStyle.smoothEasing }
                    }

                    Text {
                        anchors.centerIn: parent
                        text: btnRoot.iconText
                        font.family: root.iconFontFamily
                        color: btnRoot.isHighlighted ? btnRoot.hoverColor : root.themeText
                        font.pixelSize: 24
                        style: Text.Raised
                        styleColor: Qt.rgba(0, 0, 0, 0.85)
                        Behavior on color {
                            ColorAnimation { duration: (root.animEnabled && !root.isClosing) ? animStyle.fadeDuration : 0; easing.type: animStyle.smoothEasing }
                        }
                    }
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: btnRoot.labelText
                    font.family: root.fontFamily
                    color: btnRoot.isHighlighted ? btnRoot.hoverColor : root.themeText
                    font.pixelSize: 13
                    font.weight: Font.Bold
                    style: Text.Raised
                    styleColor: Qt.rgba(0, 0, 0, 0.85)
                    Behavior on color {
                        ColorAnimation { duration: (root.animEnabled && !root.isClosing) ? animStyle.fadeDuration : 0; easing.type: animStyle.smoothEasing }
                    }
                }

                Rectangle {
                    Layout.alignment: Qt.AlignHCenter
                    width: 28
                    height: 20
                    radius: 6
                    color: btnRoot.isHighlighted
                           ? Qt.alpha(btnRoot.hoverColor, 0.28)
                           : Qt.rgba(0, 0, 0, 0.45)
                    border.width: 1
                    border.color: btnRoot.isHighlighted
                                  ? btnRoot.hoverColor
                                  : Qt.rgba(255, 255, 255, 0.14)
                    antialiasing: true

                    Behavior on color {
                        ColorAnimation { duration: (root.animEnabled && !root.isClosing) ? animStyle.fadeDuration : 0; easing.type: animStyle.smoothEasing }
                    }
                    Behavior on border.color {
                        ColorAnimation { duration: (root.animEnabled && !root.isClosing) ? animStyle.fadeDuration : 0; easing.type: animStyle.smoothEasing }
                    }

                    Text {
                        anchors.centerIn: parent
                        text: btnRoot.shortcutKey
                        font.family: root.fontFamily
                        color: btnRoot.isHighlighted ? root.themeText : root.themeTextMuted
                        font.pixelSize: 10
                        font.weight: Font.Bold
                        style: Text.Raised
                        styleColor: Qt.rgba(0, 0, 0, 0.85)
                        Behavior on color {
                            ColorAnimation { duration: (root.animEnabled && !root.isClosing) ? animStyle.fadeDuration : 0; easing.type: animStyle.smoothEasing }
                        }
                    }
                }
            }
        }

        MouseArea {
            id: btnMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: root.selectedIndex = btnRoot.btnIndex
            onClicked: root.executeCommand(btnRoot.cmd)
        }
    }

    Variants {
        model: Quickshell.screens

        delegate: PanelWindow {
            id: powerWindow
            required property var modelData
            screen: modelData

            property bool isTargetMonitor: modelData && modelData.name === root.targetMonitorName

            property int cardWidth: Math.max(1, Math.round(mainColumn.implicitWidth + 48))
            property int cardHeight: Math.max(1, Math.round(mainColumn.implicitHeight + 44))

            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "qs-power-menu"
            WlrLayershell.keyboardFocus: (isTargetMonitor && !root.isClosing) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            exclusiveZone: -1

            visible: modelData !== null && root.targetMonitorName !== "" && isTargetMonitor && !root.isClosing

            anchors {
                top: true
                left: true
            }

            margins {
                top: screen ? Math.max(0, Math.round((screen.height - cardHeight) / 2)) : 0
                left: screen ? Math.max(0, Math.round((screen.width - cardWidth) / 2)) : 0
            }

            implicitWidth: cardWidth
            implicitHeight: cardHeight
            color: "transparent"

            onVisibleChanged: {
                if (visible && isTargetMonitor) {
                    keyHandlerItem.forceActiveFocus()
                }
            }

            Shortcut {
                sequence: "Escape"
                context: Qt.ApplicationShortcut
                onActivated: root.dismissMenu()
            }

            Item {
                id: keyHandlerItem
                anchors.fill: parent
                focus: isTargetMonitor
                enabled: !root.isClosing

                property bool settled: false
                property bool activeVisibility: root.panelVisible

                layer.enabled: root.animEnabled && !settled && !root.isClosing
                layer.smooth: true

                Component.onCompleted: {
                    if (isTargetMonitor) forceActiveFocus()
                }

                onActiveVisibilityChanged: {
                    if (activeVisibility) {
                        settled = false
                        settleTimer.restart()
                    }
                }

                Timer {
                    id: settleTimer
                    interval: animStyle.enterDuration + 40
                    repeat: false
                    onTriggered: keyHandlerItem.settled = true
                }

                Keys.onPressed: (event) => {
                    if (root.isClosing) return
                    if (event.key === Qt.Key_Escape) {
                        root.dismissMenu()
                        event.accepted = true
                    } else if (event.key === Qt.Key_Left || event.key === Qt.Key_Backtab) {
                        root.selectedIndex = (root.selectedIndex - 1 + 4) % 4
                        event.accepted = true
                    } else if (event.key === Qt.Key_Right || event.key === Qt.Key_Tab) {
                        root.selectedIndex = (root.selectedIndex + 1) % 4
                        event.accepted = true
                    } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                        root.executeByIndex(root.selectedIndex)
                        event.accepted = true
                    } else if (event.key === Qt.Key_P || event.text.toLowerCase() === "p") {
                        root.selectedIndex = 3
                        root.executeCommand("systemctl poweroff")
                        event.accepted = true
                    } else if (event.key === Qt.Key_R || event.text.toLowerCase() === "r") {
                        root.selectedIndex = 2
                        root.executeCommand("systemctl reboot")
                        event.accepted = true
                    } else if (event.key === Qt.Key_L || event.text.toLowerCase() === "l") {
                        root.selectedIndex = 0
                        root.executeCommand(root.scriptPath + " lockscreen open")
                        event.accepted = true
                    } else if (event.key === Qt.Key_E || event.text.toLowerCase() === "e") {
                        root.selectedIndex = 1
                        root.executeCommand("loginctl terminate-user $USER")
                        event.accepted = true
                    }
                }

                opacity: root.panelVisible ? 1.0 : 0.0
                scale: root.panelVisible ? 1.0 : 0.94

                transform: Translate {
                    y: root.panelVisible ? 0 : 12

                    Behavior on y {
                        NumberAnimation {
                            duration: (root.animEnabled && !root.isClosing && root.panelVisible) ? animStyle.enterDuration : 0
                            easing.type: animStyle.expoEasing
                        }
                    }
                }

                Behavior on scale {
                    NumberAnimation {
                        duration: (root.animEnabled && !root.isClosing && root.panelVisible) ? animStyle.enterDuration : 0
                        easing.type: animStyle.expoEasing
                    }
                }

                Behavior on opacity {
                    NumberAnimation {
                        duration: (root.animEnabled && !root.isClosing && root.panelVisible) ? animStyle.fadeDuration : 0
                        easing.type: animStyle.smoothEasing
                    }
                }

                Rectangle {
                    id: cardRect
                    anchors.fill: parent
                    radius: root.themeRounding
                    color: Qt.alpha(root.themeBackground, root.themeBgAlpha)
                    border.width: root.themeBorderSize
                    border.color: Qt.alpha(root.themePrimary, 0.35)
                    antialiasing: true
                    clip: true

                    Behavior on border.color {
                        ColorAnimation {
                            duration: (root.animEnabled && !root.isClosing) ? animStyle.fadeDuration : 0
                            easing.type: animStyle.smoothEasing
                        }
                    }
                }

                ColumnLayout {
                    id: mainColumn
                    anchors.centerIn: parent
                    spacing: 18

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        Rectangle {
                            width: 38
                            height: 38
                            radius: headerIconHover.hovered ? 13 : 11
                            color: Qt.alpha(root.themePrimary, headerIconHover.hovered ? 0.24 : 0.16)
                            border.width: 1
                            border.color: Qt.alpha(root.themePrimary, headerIconHover.hovered ? 0.65 : 0.35)
                            antialiasing: true
                            scale: headerIconHover.hovered ? 1.05 : 1.0

                            HoverHandler { id: headerIconHover }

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
                                ColorAnimation { duration: (root.animEnabled && !root.isClosing) ? animStyle.fadeDuration : 0; easing.type: animStyle.smoothEasing }
                            }
                            Behavior on border.color {
                                ColorAnimation { duration: (root.animEnabled && !root.isClosing) ? animStyle.fadeDuration : 0; easing.type: animStyle.smoothEasing }
                            }

                            Text {
                                anchors.centerIn: parent
                                text: "󰐥"
                                font.family: root.iconFontFamily
                                color: root.themePrimary
                                font.pixelSize: 17
                                style: Text.Raised
                                styleColor: Qt.rgba(0, 0, 0, 0.85)
                                Behavior on color {
                                    ColorAnimation { duration: (root.animEnabled && !root.isClosing) ? animStyle.fadeDuration : 0; easing.type: animStyle.smoothEasing }
                                }
                            }
                        }

                        ColumnLayout {
                            spacing: 2
                            Layout.alignment: Qt.AlignVCenter

                            Text {
                                text: "Power Menu"
                                font.family: root.fontFamily
                                color: root.themeText
                                font.pixelSize: 16
                                font.weight: Font.Bold
                                style: Text.Raised
                                styleColor: Qt.rgba(0, 0, 0, 0.85)
                            }

                            Text {
                                text: root.uptimeString
                                font.family: root.fontFamily
                                color: root.themeTextMuted
                                font.pixelSize: 11
                                font.weight: Font.Medium
                                style: Text.Raised
                                styleColor: Qt.rgba(0, 0, 0, 0.75)
                            }
                        }

                        Item { Layout.fillWidth: true }

                        Rectangle {
                            Layout.preferredWidth: escRow.implicitWidth + 18
                            Layout.preferredHeight: 32
                            radius: escMouse.containsMouse ? 11 : 9
                            color: escMouse.containsMouse ? Qt.alpha(root.themePrimary, 0.25) : root.themeSurface
                            border.width: 1
                            border.color: escMouse.containsMouse ? root.themePrimary : Qt.rgba(255, 255, 255, 0.12)
                            antialiasing: true

                            scale: escMouse.pressed ? 0.92 : (escMouse.containsMouse ? 1.05 : 1.0)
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
                                ColorAnimation { duration: (root.animEnabled && !root.isClosing) ? animStyle.microDuration : 0; easing.type: animStyle.smoothEasing }
                            }
                            Behavior on border.color {
                                ColorAnimation { duration: (root.animEnabled && !root.isClosing) ? animStyle.microDuration : 0; easing.type: animStyle.smoothEasing }
                            }

                            RowLayout {
                                id: escRow
                                anchors.centerIn: parent
                                spacing: 6

                                Rectangle {
                                    width: 28
                                    height: 18
                                    radius: 5
                                    color: Qt.alpha(root.themePrimary, 0.20)
                                    border.width: 1
                                    border.color: Qt.alpha(root.themePrimary, 0.45)

                                    Text {
                                        anchors.centerIn: parent
                                        text: "ESC"
                                        font.family: root.fontFamily
                                        color: root.themePrimary
                                        font.pixelSize: 9
                                        font.weight: Font.Bold
                                    }
                                }

                                Text {
                                    text: "Cancel"
                                    font.family: root.fontFamily
                                    color: root.themeText
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                    style: Text.Raised
                                    styleColor: Qt.rgba(0, 0, 0, 0.75)
                                }
                            }

                            MouseArea {
                                id: escMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.dismissMenu()
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 1
                        color: Qt.rgba(255, 255, 255, 0.12)
                    }

                    RowLayout {
                        id: powerLayout
                        Layout.alignment: Qt.AlignHCenter
                        spacing: 14

                        PowerBtn {
                            btnIndex: 0
                            iconText: "󰌾"
                            labelText: "Lock"
                            shortcutKey: "L"
                            cmd: root.scriptPath + " lockscreen open"
                        }

                        PowerBtn {
                            btnIndex: 1
                            iconText: "󰍃"
                            labelText: "Logout"
                            shortcutKey: "E"
                            cmd: "loginctl terminate-user $USER"
                        }

                        Rectangle {
                            Layout.preferredWidth: 1
                            Layout.preferredHeight: 88
                            Layout.alignment: Qt.AlignVCenter
                            color: Qt.rgba(255, 255, 255, 0.12)
                            Layout.leftMargin: 4
                            Layout.rightMargin: 4
                        }

                        PowerBtn {
                            btnIndex: 2
                            iconText: "󰜉"
                            labelText: "Reboot"
                            shortcutKey: "R"
                            cmd: "systemctl reboot"
                            hoverColor: "#FFCC00"
                        }

                        PowerBtn {
                            btnIndex: 3
                            iconText: "󰐥"
                            labelText: "Shutdown"
                            shortcutKey: "P"
                            cmd: "systemctl poweroff"
                            hoverColor: "#FF453A"
                        }
                    }
                }
            }
        }
    }
}