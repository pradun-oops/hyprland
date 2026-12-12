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

    function rgbaStr(c, a) {
        let col = Qt.color(c)
        return "rgba(" + Math.round(col.r * 255) + "," + Math.round(col.g * 255) + "," + Math.round(col.b * 255) + "," + a + ")"
    }

    QtObject {
        id: animStyle
        property int base: root.animDuration > 0 ? Math.min(root.animDuration, 260) : 220
        property int enterDuration: Math.round(base * 1.35)
        property int animDuration: base
        property int morphDuration: Math.round(base * 1.25)
        property int fadeDuration: Math.round(base * 0.85)
        property int microDuration: Math.round(base * 0.65)
        property int scaleDuration: Math.round(base * 1.1)
        property var smoothEasing: Easing.OutQuint
        property var expoEasing: Easing.OutExpo
    }

    property bool isOpened: false
    property bool isClosing: false
    property bool isActionTriggered: false
    property bool showActionStage: false
    property int triggeredIndex: -1
    property bool panelVisible: isOpened && !isClosing
    property string pendingCommand: ""
    property string targetMonitorName: ""
    property int selectedIndex: 3
    property string uptimeString: "System Active"

    property string activeActionIcon: "󰐥"
    property string activeActionTitle: ""
    property string activeActionSubtitle: ""
    property color activeActionColor: root.themePrimary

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

    Timer {
        id: morphStartTimer
        interval: 90
        repeat: false
        onTriggered: {
            root.showActionStage = true
            executeFinishTimer.start()
        }
    }

    Timer {
        id: executeFinishTimer
        interval: 620
        repeat: false
        onTriggered: root.finalizeAndQuit()
    }

    Timer {
        id: quitTimer
        interval: 20
        repeat: false
        onTriggered: Qt.quit()
    }

    function finalizeAndQuit() {
        if (root.isClosing) return
        root.isClosing = true
        if (root.pendingCommand !== "") {
            let envPrefix = "export HYPRLAND_INSTANCE_SIGNATURE='" + (Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") || "") + "'; " +
                            "export WAYLAND_DISPLAY='" + (Quickshell.env("WAYLAND_DISPLAY") || "") + "'; " +
                            "export XDG_RUNTIME_DIR='" + (Quickshell.env("XDG_RUNTIME_DIR") || "") + "'; "

            Quickshell.execDetached(["bash", "-c", envPrefix + "nohup " + root.pendingCommand + " >/dev/null 2>&1 &"])
        }
        quitTimer.start()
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

    function triggerAction(idx, cmd) {
        if (root.isActionTriggered || root.isClosing) return
        root.isActionTriggered = true
        root.selectedIndex = idx
        root.triggeredIndex = idx
        root.pendingCommand = cmd

        if (idx === 0) {
            root.activeActionIcon = "󰌾"
            root.activeActionTitle = "Locking Session"
            root.activeActionSubtitle = "Securing your workspace..."
            root.activeActionColor = root.themePrimary
        } else if (idx === 1) {
            root.activeActionIcon = "󰍃"
            root.activeActionTitle = "Logging Out"
            root.activeActionSubtitle = "Closing active session..."
            root.activeActionColor = root.themePrimary
        } else if (idx === 2) {
            root.activeActionIcon = "󰜉"
            root.activeActionTitle = "Restarting System"
            root.activeActionSubtitle = "Preparing clean reboot..."
            root.activeActionColor = "#FFCC00"
        } else {
            root.activeActionIcon = "󰐥"
            root.activeActionTitle = "Shutting Down"
            root.activeActionSubtitle = "Powering off safely..."
            root.activeActionColor = "#FF453A"
        }

        if (!root.animEnabled) {
            root.finalizeAndQuit()
            return
        }

        morphStartTimer.start()
    }

    function executeByIndex(idx) {
        switch (idx) {
            case 0:
                root.triggerAction(0, root.scriptPath + " lockscreen open")
                break
            case 1:
                root.triggerAction(1, "loginctl terminate-user $USER")
                break
            case 2:
                root.triggerAction(2, "systemctl reboot")
                break
            case 3:
                root.triggerAction(3, "systemctl poweroff")
                break
        }
    }

    function dismissMenu() {
        if (root.isClosing) return
        morphStartTimer.stop()
        executeFinishTimer.stop()
        root.isActionTriggered = true
        root.isClosing = true
        root.pendingCommand = ""
        quitTimer.start()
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
        property bool isTriggered: root.triggeredIndex === btnIndex
        property bool isDimmed: root.isActionTriggered && !isTriggered
        property bool isHighlighted: (btnMouse.containsMouse || btnRoot.isSelected || btnRoot.isTriggered) && !btnRoot.isDimmed

        width: 118
        height: 146
        z: isTriggered ? 20 : (isHighlighted ? 10 : 1)

        opacity: isDimmed ? 0.32 : 1.0
        Behavior on opacity {
            NumberAnimation {
                duration: (root.animEnabled && !root.isClosing) ? 140 : 0
                easing.type: Easing.OutCubic
            }
        }

        scale: isTriggered
               ? 1.07
               : (isDimmed ? 0.94 : (btnMouse.pressed ? 0.95 : (isHighlighted ? 1.035 : 1.0)))

        Behavior on scale {
            NumberAnimation {
                duration: (root.animEnabled && !root.isClosing) ? 160 : 0
                easing.type: Easing.OutQuint
            }
        }

        Rectangle {
            anchors.fill: parent
            radius: Math.max(10, root.themeRounding - 6)
            color: btnRoot.isTriggered
                   ? Qt.alpha(btnRoot.hoverColor, 0.34)
                   : (btnRoot.isHighlighted
                      ? Qt.alpha(btnRoot.hoverColor, 0.22)
                      : root.themeSurface)
            border.width: btnRoot.isTriggered ? 2 : (btnRoot.isHighlighted ? 1.5 : 1)
            border.color: btnRoot.isHighlighted
                          ? btnRoot.hoverColor
                          : Qt.rgba(255, 255, 255, 0.12)
            antialiasing: true

            Behavior on color {
                ColorAnimation { duration: (root.animEnabled && !root.isClosing) ? 150 : 0; easing.type: Easing.OutQuint }
            }
            Behavior on border.color {
                ColorAnimation { duration: (root.animEnabled && !root.isClosing) ? 150 : 0; easing.type: Easing.OutQuint }
            }

            Rectangle {
                anchors.fill: parent
                radius: parent.radius
                antialiasing: true
                gradient: Gradient {
                    GradientStop { position: 0.0; color: Qt.rgba(1.0, 1.0, 1.0, btnRoot.isHighlighted ? 0.14 : 0.06) }
                    GradientStop { position: 0.45; color: "transparent" }
                    GradientStop { position: 1.0; color: Qt.rgba(1.0, 1.0, 1.0, 0.03) }
                }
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
                    color: btnRoot.isTriggered
                           ? Qt.alpha(btnRoot.hoverColor, 0.42)
                           : (btnRoot.isHighlighted
                              ? Qt.alpha(btnRoot.hoverColor, 0.26)
                              : Qt.alpha(btnRoot.hoverColor, 0.14))
                    border.width: 1
                    border.color: btnRoot.isHighlighted
                                  ? btnRoot.hoverColor
                                  : Qt.alpha(btnRoot.hoverColor, 0.35)
                    antialiasing: true

                    scale: btnRoot.isTriggered ? 1.12 : (btnRoot.isHighlighted ? 1.06 : 1.0)
                    Behavior on scale {
                        NumberAnimation {
                            duration: (root.animEnabled && !root.isClosing) ? 160 : 0
                            easing.type: Easing.OutQuint
                        }
                    }
                    Behavior on radius {
                        NumberAnimation {
                            duration: (root.animEnabled && !root.isClosing) ? 140 : 0
                            easing.type: Easing.OutQuint
                        }
                    }
                    Behavior on color {
                        ColorAnimation { duration: (root.animEnabled && !root.isClosing) ? 150 : 0; easing.type: Easing.OutQuint }
                    }
                    Behavior on border.color {
                        ColorAnimation { duration: (root.animEnabled && !root.isClosing) ? 150 : 0; easing.type: Easing.OutQuint }
                    }

                    Text {
                        anchors.centerIn: parent
                        text: btnRoot.iconText
                        font.family: root.iconFontFamily
                        color: btnRoot.isTriggered ? root.themeText : (btnRoot.isHighlighted ? btnRoot.hoverColor : root.themeText)
                        font.pixelSize: 24
                        style: Text.Raised
                        styleColor: Qt.rgba(0, 0, 0, 0.85)
                        Behavior on color {
                            ColorAnimation { duration: (root.animEnabled && !root.isClosing) ? 150 : 0; easing.type: Easing.OutQuint }
                        }
                    }
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: btnRoot.labelText
                    font.family: root.fontFamily
                    color: btnRoot.isTriggered ? root.themeText : (btnRoot.isHighlighted ? btnRoot.hoverColor : root.themeText)
                    font.pixelSize: 13
                    font.weight: Font.Bold
                    style: Text.Raised
                    styleColor: Qt.rgba(0, 0, 0, 0.85)
                    Behavior on color {
                        ColorAnimation { duration: (root.animEnabled && !root.isClosing) ? 150 : 0; easing.type: Easing.OutQuint }
                    }
                }

                Rectangle {
                    Layout.alignment: Qt.AlignHCenter
                    width: 28
                    height: 20
                    radius: 6
                    color: btnRoot.isTriggered
                           ? btnRoot.hoverColor
                           : (btnRoot.isHighlighted
                              ? Qt.alpha(btnRoot.hoverColor, 0.28)
                              : Qt.rgba(0, 0, 0, 0.45))
                    border.width: 1
                    border.color: btnRoot.isHighlighted
                                  ? btnRoot.hoverColor
                                  : Qt.rgba(255, 255, 255, 0.14)
                    antialiasing: true

                    Behavior on color {
                        ColorAnimation { duration: (root.animEnabled && !root.isClosing) ? 150 : 0; easing.type: Easing.OutQuint }
                    }
                    Behavior on border.color {
                        ColorAnimation { duration: (root.animEnabled && !root.isClosing) ? 150 : 0; easing.type: Easing.OutQuint }
                    }

                    Text {
                        anchors.centerIn: parent
                        text: btnRoot.shortcutKey
                        font.family: root.fontFamily
                        color: btnRoot.isTriggered ? "#0d0e11" : (btnRoot.isHighlighted ? root.themeText : root.themeTextMuted)
                        font.pixelSize: 10
                        font.weight: Font.Bold
                        style: btnRoot.isTriggered ? Text.Normal : Text.Raised
                        styleColor: Qt.rgba(0, 0, 0, 0.85)
                        Behavior on color {
                            ColorAnimation { duration: (root.animEnabled && !root.isClosing) ? 150 : 0; easing.type: Easing.OutQuint }
                        }
                    }
                }
            }
        }

        MouseArea {
            id: btnMouse
            anchors.fill: parent
            hoverEnabled: !root.isActionTriggered
            enabled: !root.isActionTriggered
            cursorShape: Qt.PointingHandCursor
            onEntered: {
                if (!root.isActionTriggered) {
                    root.selectedIndex = btnRoot.btnIndex
                }
            }
            onClicked: root.triggerAction(btnRoot.btnIndex, btnRoot.cmd)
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
                enabled: !root.isActionTriggered && !root.isClosing

                property bool settled: false
                property bool activeVisibility: root.panelVisible
                property bool stageActive: root.showActionStage && isTargetMonitor
                property real actionProgress: 0.0
                property real badgeScale: 0.72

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

                onActionProgressChanged: {
                    if (isTargetMonitor) {
                        progressCanvas.requestPaint()
                    }
                }

                onStageActiveChanged: {
                    if (stageActive) {
                        actionProgress = 0.0
                        badgeScale = 0.72
                        progressCanvas.requestPaint()
                        stageAnimGroup.restart()
                    }
                }

                ParallelAnimation {
                    id: stageAnimGroup

                    NumberAnimation {
                        target: keyHandlerItem
                        property: "actionProgress"
                        from: 0.0
                        to: 1.0
                        duration: 540
                        easing.type: Easing.InOutCubic
                    }

                    NumberAnimation {
                        target: keyHandlerItem
                        property: "badgeScale"
                        from: 0.72
                        to: 1.0
                        duration: 360
                        easing.type: Easing.OutBack
                        easing.overshoot: 1.65
                    }

                    ParallelAnimation {
                        NumberAnimation {
                            target: rippleOuter1
                            property: "scale"
                            from: 0.85
                            to: 1.95
                            duration: 560
                            easing.type: Easing.OutCubic
                        }
                        SequentialAnimation {
                            NumberAnimation {
                                target: rippleOuter1
                                property: "opacity"
                                from: 0.0
                                to: 0.65
                                duration: 90
                                easing.type: Easing.OutQuad
                            }
                            NumberAnimation {
                                target: rippleOuter1
                                property: "opacity"
                                from: 0.65
                                to: 0.0
                                duration: 470
                                easing.type: Easing.OutCubic
                            }
                        }
                    }

                    SequentialAnimation {
                        PauseAnimation { duration: 150 }
                        ParallelAnimation {
                            NumberAnimation {
                                target: rippleOuter2
                                property: "scale"
                                from: 0.85
                                to: 1.78
                                duration: 460
                                easing.type: Easing.OutCubic
                            }
                            SequentialAnimation {
                                NumberAnimation {
                                    target: rippleOuter2
                                    property: "opacity"
                                    from: 0.0
                                    to: 0.50
                                    duration: 80
                                    easing.type: Easing.OutQuad
                                }
                                NumberAnimation {
                                    target: rippleOuter2
                                    property: "opacity"
                                    from: 0.50
                                    to: 0.0
                                    duration: 380
                                    easing.type: Easing.OutCubic
                                }
                            }
                        }
                    }
                }

                Timer {
                    id: settleTimer
                    interval: animStyle.enterDuration + 40
                    repeat: false
                    onTriggered: keyHandlerItem.settled = true
                }

                Keys.onPressed: (event) => {
                    if (root.isActionTriggered || root.isClosing) return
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
                        root.triggerAction(3, "systemctl poweroff")
                        event.accepted = true
                    } else if (event.key === Qt.Key_R || event.text.toLowerCase() === "r") {
                        root.triggerAction(2, "systemctl reboot")
                        event.accepted = true
                    } else if (event.key === Qt.Key_L || event.text.toLowerCase() === "l") {
                        root.triggerAction(0, root.scriptPath + " lockscreen open")
                        event.accepted = true
                    } else if (event.key === Qt.Key_E || event.text.toLowerCase() === "e") {
                        root.triggerAction(1, "loginctl terminate-user $USER")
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
                    border.color: root.triggeredIndex >= 0
                                  ? Qt.alpha(root.activeActionColor, 0.78)
                                  : Qt.alpha(root.themePrimary, 0.35)
                    antialiasing: true

                    Behavior on border.color {
                        ColorAnimation {
                            duration: (root.animEnabled && !root.isClosing) ? 240 : 0
                            easing.type: Easing.OutQuint
                        }
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: parent.radius
                        antialiasing: true
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: Qt.rgba(1.0, 1.0, 1.0, 0.16) }
                            GradientStop { position: 0.18; color: Qt.rgba(1.0, 1.0, 1.0, 0.04) }
                            GradientStop { position: 0.55; color: Qt.rgba(1.0, 1.0, 1.0, 0.0) }
                            GradientStop { position: 0.88; color: Qt.rgba(0.0, 0.0, 0.0, 0.08) }
                            GradientStop { position: 1.0; color: Qt.rgba(1.0, 1.0, 1.0, 0.08) }
                        }
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: parent.radius
                        opacity: root.showActionStage ? 1.0 : 0.0
                        antialiasing: true

                        Behavior on opacity {
                            NumberAnimation {
                                duration: (root.animEnabled && !root.isClosing) ? 280 : 0
                                easing.type: Easing.OutQuint
                            }
                        }

                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: Qt.alpha(root.activeActionColor, 0.03) }
                            GradientStop { position: 0.5; color: Qt.alpha(root.activeActionColor, 0.18) }
                            GradientStop { position: 1.0; color: Qt.alpha(root.activeActionColor, 0.03) }
                        }
                    }

                    Rectangle {
                        anchors.top: parent.top
                        anchors.topMargin: root.themeBorderSize
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: parent.radius
                        anchors.rightMargin: parent.radius
                        height: 1
                        antialiasing: true
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: "transparent" }
                            GradientStop { position: 0.3; color: Qt.rgba(1.0, 1.0, 1.0, 0.28) }
                            GradientStop { position: 0.5; color: Qt.rgba(1.0, 1.0, 1.0, 0.44) }
                            GradientStop { position: 0.7; color: Qt.rgba(1.0, 1.0, 1.0, 0.28) }
                            GradientStop { position: 1.0; color: "transparent" }
                        }
                    }

                    Rectangle {
                        anchors.top: parent.top
                        anchors.topMargin: root.themeBorderSize
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: Math.max(0, (parent.width - parent.radius * 2) * keyHandlerItem.actionProgress)
                        height: 2
                        opacity: root.showActionStage ? 0.95 : 0.0
                        antialiasing: true
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: "transparent" }
                            GradientStop { position: 0.25; color: root.activeActionColor }
                            GradientStop { position: 0.5; color: "#FFFFFF" }
                            GradientStop { position: 0.75; color: root.activeActionColor }
                            GradientStop { position: 1.0; color: "transparent" }
                        }
                    }

                    Rectangle {
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: root.themeBorderSize
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: parent.radius
                        anchors.rightMargin: parent.radius
                        height: 1
                        antialiasing: true
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: "transparent" }
                            GradientStop { position: 0.5; color: Qt.rgba(1.0, 1.0, 1.0, 0.18) }
                            GradientStop { position: 1.0; color: "transparent" }
                        }
                    }

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: root.themeBorderSize
                        radius: Math.max(0, parent.radius - root.themeBorderSize)
                        color: "transparent"
                        border.width: 1
                        border.color: Qt.rgba(1.0, 1.0, 1.0, 0.14)
                        antialiasing: true
                    }
                }

                ColumnLayout {
                    id: mainColumn
                    anchors.centerIn: parent
                    spacing: 18

                    opacity: root.showActionStage ? 0.0 : 1.0
                    scale: root.showActionStage ? 0.90 : 1.0

                    transform: Translate {
                        y: root.showActionStage ? -12 : 0
                        Behavior on y {
                            NumberAnimation {
                                duration: (root.animEnabled && !root.isClosing) ? 220 : 0
                                easing.type: Easing.OutQuint
                            }
                        }
                    }

                    Behavior on opacity {
                        NumberAnimation {
                            duration: (root.animEnabled && !root.isClosing) ? 180 : 0
                            easing.type: Easing.OutCubic
                        }
                    }
                    Behavior on scale {
                        NumberAnimation {
                            duration: (root.animEnabled && !root.isClosing) ? 220 : 0
                            easing.type: Easing.OutQuint
                        }
                    }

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
                                    duration: (root.animEnabled && !root.isClosing) ? 180 : 0
                                    easing.type: Easing.OutQuint
                                }
                            }
                            Behavior on radius {
                                NumberAnimation {
                                    duration: (root.animEnabled && !root.isClosing) ? 140 : 0
                                    easing.type: Easing.OutQuint
                                }
                            }
                            Behavior on color {
                                ColorAnimation { duration: (root.animEnabled && !root.isClosing) ? 160 : 0; easing.type: Easing.OutQuint }
                            }
                            Behavior on border.color {
                                ColorAnimation { duration: (root.animEnabled && !root.isClosing) ? 160 : 0; easing.type: Easing.OutQuint }
                            }

                            Text {
                                anchors.centerIn: parent
                                text: "󰐥"
                                font.family: root.iconFontFamily
                                color: root.themePrimary
                                font.pixelSize: 17
                                style: Text.Raised
                                styleColor: Qt.rgba(0, 0, 0, 0.85)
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
                                    duration: (root.animEnabled && !root.isClosing) ? 140 : 0
                                    easing.type: Easing.OutQuint
                                }
                            }
                            Behavior on radius {
                                NumberAnimation {
                                    duration: (root.animEnabled && !root.isClosing) ? 140 : 0
                                    easing.type: Easing.OutQuint
                                }
                            }
                            Behavior on color {
                                ColorAnimation { duration: (root.animEnabled && !root.isClosing) ? 140 : 0; easing.type: Easing.OutQuint }
                            }
                            Behavior on border.color {
                                ColorAnimation { duration: (root.animEnabled && !root.isClosing) ? 140 : 0; easing.type: Easing.OutQuint }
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
                                hoverEnabled: !root.isActionTriggered
                                enabled: !root.isActionTriggered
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

                Item {
                    id: actionOverlay
                    anchors.fill: parent
                    visible: root.showActionStage || opacity > 0.001
                    opacity: root.showActionStage ? 1.0 : 0.0
                    scale: root.showActionStage ? 1.0 : 0.88

                    transform: Translate {
                        y: root.showActionStage ? 0 : 14
                        Behavior on y {
                            NumberAnimation {
                                duration: (root.animEnabled && !root.isClosing) ? 280 : 0
                                easing.type: Easing.OutExpo
                            }
                        }
                    }

                    Behavior on opacity {
                        NumberAnimation {
                            duration: (root.animEnabled && !root.isClosing) ? 240 : 0
                            easing.type: Easing.OutQuint
                        }
                    }
                    Behavior on scale {
                        NumberAnimation {
                            duration: (root.animEnabled && !root.isClosing) ? 280 : 0
                            easing.type: Easing.OutExpo
                        }
                    }

                    ColumnLayout {
                        anchors.centerIn: parent
                        spacing: 14

                        Item {
                            Layout.alignment: Qt.AlignHCenter
                            width: 96
                            height: 96

                            Rectangle {
                                id: rippleOuter1
                                anchors.centerIn: parent
                                width: 68
                                height: 68
                                radius: 34
                                color: "transparent"
                                border.width: 2
                                border.color: root.activeActionColor
                                opacity: 0.0
                                scale: 0.85
                                antialiasing: true
                            }

                            Rectangle {
                                id: rippleOuter2
                                anchors.centerIn: parent
                                width: 68
                                height: 68
                                radius: 34
                                color: "transparent"
                                border.width: 1.5
                                border.color: Qt.alpha(root.activeActionColor, 0.8)
                                opacity: 0.0
                                scale: 0.85
                                antialiasing: true
                            }

                            Rectangle {
                                anchors.centerIn: parent
                                width: 92
                                height: 92
                                radius: 46
                                color: Qt.alpha(root.activeActionColor, 0.14)
                                antialiasing: true
                                scale: 0.92 + (keyHandlerItem.actionProgress * 0.12)
                            }

                            Canvas {
                                id: progressCanvas
                                anchors.fill: parent
                                antialiasing: true
                                renderStrategy: Canvas.Cooperative

                                onPaint: {
                                    let ctx = getContext("2d")
                                    ctx.clearRect(0, 0, width, height)

                                    let cx = width / 2
                                    let cy = height / 2
                                    let r = (Math.min(width, height) / 2) - 6

                                    ctx.beginPath()
                                    ctx.arc(cx, cy, r, 0, Math.PI * 2)
                                    ctx.strokeStyle = "rgba(255,255,255,0.14)"
                                    ctx.lineWidth = 3.5
                                    ctx.stroke()

                                    let p = keyHandlerItem.actionProgress
                                    if (p > 0.001) {
                                        let startAngle = -Math.PI / 2
                                        let endAngle = startAngle + (Math.PI * 2 * p)

                                        ctx.beginPath()
                                        ctx.arc(cx, cy, r, startAngle, endAngle)
                                        ctx.strokeStyle = root.rgbaStr(root.activeActionColor, 0.30)
                                        ctx.lineWidth = 8
                                        ctx.lineCap = "round"
                                        ctx.stroke()

                                        ctx.beginPath()
                                        ctx.arc(cx, cy, r, startAngle, endAngle)
                                        ctx.strokeStyle = root.rgbaStr(root.activeActionColor, 1.0)
                                        ctx.lineWidth = 3.5
                                        ctx.lineCap = "round"
                                        ctx.stroke()
                                    }
                                }
                            }

                            Rectangle {
                                anchors.centerIn: parent
                                width: 64
                                height: 64
                                radius: 32
                                scale: keyHandlerItem.badgeScale
                                color: Qt.alpha(root.activeActionColor, 0.24)
                                border.width: 1.5
                                border.color: root.activeActionColor
                                antialiasing: true

                                Rectangle {
                                    anchors.fill: parent
                                    radius: parent.radius
                                    antialiasing: true
                                    gradient: Gradient {
                                        GradientStop { position: 0.0; color: Qt.rgba(1.0, 1.0, 1.0, 0.24) }
                                        GradientStop { position: 0.55; color: "transparent" }
                                        GradientStop { position: 1.0; color: Qt.rgba(0.0, 0.0, 0.0, 0.14) }
                                    }
                                }

                                Text {
                                    anchors.centerIn: parent
                                    text: root.activeActionIcon
                                    font.family: root.iconFontFamily
                                    font.pixelSize: 28
                                    color: root.themeText
                                    style: Text.Raised
                                    styleColor: Qt.rgba(0, 0, 0, 0.85)
                                }
                            }
                        }

                        ColumnLayout {
                            Layout.alignment: Qt.AlignHCenter
                            spacing: 4

                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: root.activeActionTitle
                                font.family: root.fontFamily
                                font.pixelSize: 17
                                font.weight: Font.Bold
                                color: root.themeText
                                style: Text.Raised
                                styleColor: Qt.rgba(0, 0, 0, 0.85)
                            }

                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: root.activeActionSubtitle
                                font.family: root.fontFamily
                                font.pixelSize: 12
                                font.weight: Font.Medium
                                color: root.themeTextMuted
                                style: Text.Raised
                                styleColor: Qt.rgba(0, 0, 0, 0.75)
                            }
                        }

                        Rectangle {
                            Layout.alignment: Qt.AlignHCenter
                            Layout.topMargin: 4
                            width: 240
                            height: 4
                            radius: 2
                            color: Qt.rgba(1.0, 1.0, 1.0, 0.14)
                            antialiasing: true

                            Rectangle {
                                anchors.left: parent.left
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                width: Math.max(4, parent.width * keyHandlerItem.actionProgress)
                                radius: 2
                                antialiasing: true
                                gradient: Gradient {
                                    orientation: Gradient.Horizontal
                                    GradientStop { position: 0.0; color: Qt.alpha(root.activeActionColor, 0.65) }
                                    GradientStop { position: 0.85; color: root.activeActionColor }
                                    GradientStop { position: 1.0; color: "#FFFFFF" }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}