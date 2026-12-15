import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Services.Notifications as Notifs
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

    Component.onCompleted: {
        colorFile.reload()
        generalFile.reload()
        animConfigFile.reload()
    }

    function getFocusedMonitorName() {
        if (Hyprland.focusedMonitor && Hyprland.focusedMonitor.name) {
            return Hyprland.focusedMonitor.name
        }
        if (Quickshell.screens.length > 0) {
            return Quickshell.screens[0].name
        }
        return ""
    }

    function getNotificationIcon(appName, summary) {
        let app = (appName || "").toLowerCase()
        let sum = (summary || "").toLowerCase()
        if (app.includes("grim") || app.includes("slurp") || app.includes("swappy") || sum.includes("screenshot")) return "󰄄"
        if (app.includes("wf-recorder") || app.includes("obs") || sum.includes("recording")) return "󰕧"
        if (app.includes("discord") || app.includes("vesktop") || app.includes("telegram")) return "󰙯"
        if (app.includes("spotify") || app.includes("music") || app.includes("player") || app.includes("mpv") || app.includes("vlc")) return "󰓇"
        if (app.includes("audio") || app.includes("volume") || app.includes("pulse") || app.includes("pipewire") || sum.includes("output") || sum.includes("volume")) return "󰕾"
        if (app.includes("mic") || sum.includes("microphone")) return "󰍬"
        if (app.includes("network") || app.includes("nm") || app.includes("wifi") || sum.includes("wi-fi") || sum.includes("connected")) return "󰤨"
        if (app.includes("bluetooth") || app.includes("blueman")) return "󰂯"
        if (app.includes("terminal") || app.includes("foot") || app.includes("kitty") || app.includes("alacritty")) return "󰞷"
        if (app.includes("firefox") || app.includes("zen") || app.includes("brave") || app.includes("chromium")) return "󰈹"
        if (app.includes("nautilus") || app.includes("files") || app.includes("thunar")) return "󰉋"
        if (app.includes("battery") || app.includes("power") || sum.includes("battery")) return "󰁹"
        if (sum.includes("do not disturb") || app.includes("dnd")) return "󰍶"
        return "󰂚"
    }

    property var screenHandlers: ({})

    function registerScreenHandler(name, handler) {
        let handlers = root.screenHandlers
        handlers[name] = handler
        root.screenHandlers = handlers
    }

    function unregisterScreenHandler(name) {
        let handlers = root.screenHandlers
        delete handlers[name]
        root.screenHandlers = handlers
    }

    function dispatchNotification(notifObj) {
        let target = root.getFocusedMonitorName()
        let targetHandler = root.screenHandlers[target]

        if (!targetHandler) {
            let keys = Object.keys(root.screenHandlers)
            if (keys.length > 0) targetHandler = root.screenHandlers[keys[0]]
        }

        if (targetHandler) {
            targetHandler.pushNotification(notifObj)
        }
        root.saveToHistory(notifObj)
    }

    Process { id: execProcess }
    function exec(cmd) {
        execProcess.running = false
        execProcess.command = ["bash", "-c", "(" + cmd + ") >/dev/null 2>&1 & disown"]
        execProcess.running = true
    }

    Process { id: historyProcess }
    function saveToHistory(notif) {
        let path = Quickshell.env("HOME") + "/.config/quickshell/notification_history.json"
        let item = JSON.stringify({
            id: notif.id,
            appName: notif.appName || "System",
            summary: notif.summary || "New Notification",
            body: notif.body || "",
            time: Math.floor(Date.now() / 1000)
        })
        let py = `import sys, json, os
path = sys.argv[1]
item = json.loads(sys.argv[2])
data = []
if os.path.exists(path):
    try:
        with open(path, 'r', encoding='utf-8') as f: data = json.load(f)
    except Exception: data = []
data.insert(0, item)
data = data[:100]
os.makedirs(os.path.dirname(path), exist_ok=True)
with open(path, 'w', encoding='utf-8') as f: json.dump(data, f, indent=2)
`
        historyProcess.running = false
        historyProcess.command = ["python3", "-c", py, path, item]
        historyProcess.running = true
    }

    Notifs.NotificationServer {
        id: notifServer
        onNotification: (notification) => {
            let img = ""
            if (notification.image && String(notification.image).trim() !== "") {
                img = String(notification.image).trim()
            } else if (notification.appIcon && String(notification.appIcon).startsWith("/")) {
                img = String(notification.appIcon).trim()
            }

            let rawBody = (notification.body || "").replace(/<[^>]*>/g, "").trim()

            let notifObj = {
                id: notification.id,
                appName: notification.appName || "System",
                summary: notification.summary || "Notification",
                body: rawBody,
                imagePath: img
            }
            root.dispatchNotification(notifObj)
        }
    }

    Variants {
        model: Quickshell.screens
        delegate: Scope {
            id: screenScope
            required property var modelData

            property string screenName: modelData ? modelData.name : ""
            property var activeOrder: []
            property var slotData: [null, null, null, null]
            property var slotHeights: [0, 0, 0, 0]
            property var slotEpochs: [0, 0, 0, 0]

            function setSlotHeight(slotIdx, h) {
                let rounded = Math.ceil(h)
                if (screenScope.slotHeights[slotIdx] === rounded) return
                let copy = screenScope.slotHeights.slice()
                copy[slotIdx] = rounded
                screenScope.slotHeights = copy
            }

            function pushNotification(notifObj) {
                let order = screenScope.activeOrder.slice()
                let data = screenScope.slotData.slice()
                let epochs = screenScope.slotEpochs.slice()
                let heights = screenScope.slotHeights.slice()

                let targetSlot = -1
                for (let i = 0; i < 4; i++) {
                    if (data[i] !== null && data[i].id === notifObj.id) {
                        targetSlot = i
                        break
                    }
                }

                if (targetSlot !== -1) {
                    let idx = order.indexOf(targetSlot)
                    if (idx !== -1) order.splice(idx, 1)
                } else {
                    if (order.length >= 4) {
                        let evicted = order.pop()
                        data[evicted] = null
                        heights[evicted] = 0
                    }
                    for (let i = 0; i < 4; i++) {
                        if (data[i] === null) {
                            targetSlot = i
                            break
                        }
                    }
                }

                if (targetSlot === -1) return

                data[targetSlot] = notifObj
                epochs[targetSlot] = epochs[targetSlot] + 1
                order.unshift(targetSlot)

                screenScope.slotHeights = heights
                screenScope.slotData = data
                screenScope.slotEpochs = epochs
                screenScope.activeOrder = order
            }

            function closeNotification(notifId) {
                let order = screenScope.activeOrder.slice()
                let data = screenScope.slotData.slice()
                let heights = screenScope.slotHeights.slice()
                let changed = false

                for (let i = 0; i < 4; i++) {
                    if (data[i] !== null && data[i].id === notifId) {
                        data[i] = null
                        heights[i] = 0
                        let idx = order.indexOf(i)
                        if (idx !== -1) order.splice(idx, 1)
                        changed = true
                        break
                    }
                }

                if (changed) {
                    screenScope.slotData = data
                    screenScope.slotHeights = heights
                    screenScope.activeOrder = order
                }
            }

            Component.onCompleted: {
                if (screenScope.screenName !== "") {
                    root.registerScreenHandler(screenScope.screenName, screenScope)
                }
            }

            Component.onDestruction: {
                if (screenScope.screenName !== "") {
                    root.unregisterScreenHandler(screenScope.screenName)
                }
            }

            Variants {
                model: [0, 1, 2, 3]
                delegate: PanelWindow {
                    id: slotWin
                    required property var modelData
                    screen: screenScope.modelData

                    readonly property int slotIdx: modelData
                    readonly property var notifData: screenScope.slotData[slotIdx]
                    readonly property bool hasNotif: notifData !== null && notifData !== undefined
                    readonly property int slotEpoch: screenScope.slotEpochs[slotIdx]
                    readonly property int currentNotifId: hasNotif ? notifData.id : -1

                    property real lifeProgress: 1.0
                    property bool isHovered: cardMouse.containsMouse || closeMouse.containsMouse

                    property int topOffset: {
                        let order = screenScope.activeOrder
                        let heights = screenScope.slotHeights
                        let y = 54
                        for (let i = 0; i < order.length; i++) {
                            let s = order[i]
                            if (s === slotIdx) break
                            let h = heights[s]
                            y += (h > 0 ? h : 84) + 10
                        }
                        return y
                    }

                    visible: screenScope.modelData !== null && slotWin.hasNotif

                    WlrLayershell.layer: WlrLayer.Overlay
                    WlrLayershell.namespace: "qs-notifications"
                    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
                    exclusiveZone: -1

                    anchors { top: true }
                    margins { top: slotWin.topOffset }

                    implicitWidth: 424
                    implicitHeight: Math.max(1, Math.ceil(card.height))
                    color: "transparent"

                    NumberAnimation {
                        id: lifeAnim
                        target: slotWin
                        property: "lifeProgress"
                        from: 1.0
                        to: 0.0
                        duration: 4200
                        paused: slotWin.isHovered
                        onFinished: {
                            if (slotWin.hasNotif && slotWin.currentNotifId !== -1) {
                                screenScope.closeNotification(slotWin.currentNotifId)
                            }
                        }
                    }

                    ParallelAnimation {
                        id: enterAnim
                        NumberAnimation {
                            target: card
                            property: "opacity"
                            from: 0.0
                            to: 1.0
                            duration: root.animEnabled ? animStyle.fadeDuration : 0
                            easing.type: animStyle.smoothEasing
                        }
                        NumberAnimation {
                            target: card
                            property: "scale"
                            from: 0.95
                            to: 1.0
                            duration: root.animEnabled ? animStyle.morphDuration : 0
                            easing.type: animStyle.expoEasing
                        }
                    }

                    onSlotEpochChanged: {
                        if (slotWin.hasNotif) {
                            if (card.height > 0) {
                                screenScope.setSlotHeight(slotWin.slotIdx, card.height)
                            }
                            slotWin.lifeProgress = 1.0
                            lifeAnim.restart()
                            if (root.animEnabled) {
                                card.opacity = 0.0
                                card.scale = 0.95
                                enterAnim.restart()
                            } else {
                                card.opacity = 1.0
                                card.scale = 1.0
                            }
                        }
                    }

                    onHasNotifChanged: {
                        if (!slotWin.hasNotif) {
                            lifeAnim.stop()
                            enterAnim.stop()
                            slotWin.lifeProgress = 1.0
                            card.opacity = 1.0
                            card.scale = 1.0
                        } else if (card.height > 0) {
                            screenScope.setSlotHeight(slotWin.slotIdx, card.height)
                        }
                    }

                    Rectangle {
                        id: card
                        width: 424
                        height: cardContent.implicitHeight + 44
                        radius: root.themeRounding
                        color: Qt.alpha(root.themeBackground, root.themeBgAlpha)
                        border.width: root.themeBorderSize
                        border.color: slotWin.isHovered
                                      ? Qt.alpha(root.themePrimary, 0.65)
                                      : Qt.alpha(root.themePrimary, 0.35)
                        antialiasing: true
                        clip: true

                        layer.enabled: root.animEnabled && card.opacity < 0.999
                        layer.smooth: true

                        onHeightChanged: {
                            if (slotWin.hasNotif && height > 0) {
                                screenScope.setSlotHeight(slotWin.slotIdx, height)
                            }
                        }

                        Behavior on border.color {
                            ColorAnimation {
                                duration: animStyle.fadeDuration
                                easing.type: animStyle.smoothEasing
                            }
                        }

                        Rectangle {
                            id: innerSurface
                            anchors.fill: parent
                            anchors.margins: 10
                            radius: Math.max(10, root.themeRounding - 8)
                            color: slotWin.isHovered
                                   ? Qt.rgba(0, 0, 0, 0.52)
                                   : root.themeSurface
                            border.width: 1
                            border.color: slotWin.isHovered
                                          ? Qt.alpha(root.themePrimary, 0.38)
                                          : Qt.rgba(255, 255, 255, 0.12)
                            antialiasing: true
                            clip: true

                            Behavior on color {
                                ColorAnimation {
                                    duration: animStyle.fadeDuration
                                    easing.type: animStyle.smoothEasing
                                }
                            }
                            Behavior on border.color {
                                ColorAnimation {
                                    duration: animStyle.fadeDuration
                                    easing.type: animStyle.smoothEasing
                                }
                            }

                            MouseArea {
                                id: cardMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                cursorShape: cardMouse.containsMouse ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: (mouse) => {
                                    if (mouse.button === Qt.RightButton && slotWin.currentNotifId !== -1) {
                                        screenScope.closeNotification(slotWin.currentNotifId)
                                    }
                                }
                            }

                            RowLayout {
                                id: cardContent
                                anchors {
                                    left: parent.left
                                    right: parent.right
                                    top: parent.top
                                    leftMargin: 12
                                    rightMargin: 12
                                    topMargin: 11
                                }
                                spacing: 12

                                Rectangle {
                                    Layout.preferredWidth: 40
                                    Layout.preferredHeight: 40
                                    Layout.alignment: Qt.AlignTop
                                    radius: slotWin.isHovered ? 13 : 11
                                    color: Qt.alpha(root.themePrimary, slotWin.isHovered ? 0.24 : 0.16)
                                    border.width: 1
                                    border.color: Qt.alpha(root.themePrimary, slotWin.isHovered ? 0.60 : 0.35)
                                    antialiasing: true
                                    clip: true
                                    scale: slotWin.isHovered ? 1.04 : 1.0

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
                                            duration: animStyle.fadeDuration
                                            easing.type: animStyle.smoothEasing
                                        }
                                    }
                                    Behavior on border.color {
                                        ColorAnimation {
                                            duration: animStyle.fadeDuration
                                            easing.type: animStyle.smoothEasing
                                        }
                                    }

                                    Image {
                                        id: notifThumb
                                        anchors.fill: parent
                                        anchors.margins: 1
                                        source: (slotWin.notifData && slotWin.notifData.imagePath && slotWin.notifData.imagePath !== "")
                                                ? (slotWin.notifData.imagePath.startsWith("file://") ? slotWin.notifData.imagePath : "file://" + slotWin.notifData.imagePath)
                                                : ""
                                        fillMode: Image.PreserveAspectCrop
                                        smooth: true
                                        visible: status === Image.Ready
                                        opacity: visible ? 1.0 : 0.0

                                        Behavior on opacity {
                                            NumberAnimation {
                                                duration: root.animEnabled ? animStyle.fadeDuration : 0
                                                easing.type: animStyle.smoothEasing
                                            }
                                        }
                                    }

                                    Text {
                                        anchors.centerIn: parent
                                        visible: notifThumb.status !== Image.Ready
                                        text: root.getNotificationIcon(
                                                  slotWin.notifData ? slotWin.notifData.appName : "",
                                                  slotWin.notifData ? slotWin.notifData.summary : ""
                                              )
                                        font.family: root.iconFontFamily
                                        color: root.themePrimary
                                        font.pixelSize: 18
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Layout.alignment: Qt.AlignVCenter
                                    spacing: 3

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 6

                                        Rectangle {
                                            Layout.preferredHeight: 16
                                            Layout.preferredWidth: Math.min(appNameLabel.implicitWidth + 10, 160)
                                            radius: 5
                                            color: Qt.alpha(root.themePrimary, 0.18)
                                            border.width: 1
                                            border.color: Qt.alpha(root.themePrimary, 0.35)
                                            antialiasing: true

                                            Text {
                                                id: appNameLabel
                                                anchors.centerIn: parent
                                                width: parent.width - 10
                                                horizontalAlignment: Text.AlignHCenter
                                                text: (slotWin.notifData ? slotWin.notifData.appName : "").toUpperCase()
                                                color: root.themePrimary
                                                font.family: root.fontFamily
                                                font.pixelSize: 9
                                                font.weight: Font.Bold
                                                font.letterSpacing: 0.7
                                                elide: Text.ElideRight
                                            }
                                        }

                                        Text {
                                            text: "•"
                                            color: Qt.alpha(root.themeTextMuted, 0.7)
                                            font.family: root.fontFamily
                                            font.pixelSize: 10
                                        }

                                        Text {
                                            text: "Just now"
                                            color: root.themeTextMuted
                                            font.family: root.fontFamily
                                            font.pixelSize: 10
                                            font.weight: Font.DemiBold
                                            style: Text.Raised
                                            styleColor: Qt.rgba(0, 0, 0, 0.75)
                                        }

                                        Item { Layout.fillWidth: true }
                                    }

                                    Text {
                                        text: slotWin.notifData ? slotWin.notifData.summary : ""
                                        color: root.themeText
                                        font.family: root.fontFamily
                                        font.pixelSize: 14
                                        font.weight: Font.Bold
                                        Layout.fillWidth: true
                                        wrapMode: Text.Wrap
                                        elide: Text.ElideRight
                                        maximumLineCount: 1
                                        style: Text.Raised
                                        styleColor: Qt.rgba(0, 0, 0, 0.85)
                                    }

                                    Text {
                                        visible: slotWin.notifData !== null && slotWin.notifData !== undefined && slotWin.notifData.body !== ""
                                        text: slotWin.notifData ? slotWin.notifData.body : ""
                                        color: root.themeTextMuted
                                        font.family: root.fontFamily
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                        lineHeight: 1.2
                                        Layout.fillWidth: true
                                        wrapMode: Text.WrapAnywhere
                                        elide: Text.ElideRight
                                        maximumLineCount: 2
                                        style: Text.Raised
                                        styleColor: Qt.rgba(0, 0, 0, 0.75)
                                    }
                                }

                                Rectangle {
                                    id: closeBtn
                                    Layout.preferredWidth: 30
                                    Layout.preferredHeight: 30
                                    Layout.alignment: Qt.AlignTop
                                    radius: closeMouse.containsMouse ? 11 : 9
                                    color: closeMouse.containsMouse
                                           ? Qt.alpha(root.themePrimary, 0.25)
                                           : Qt.rgba(0, 0, 0, 0.45)
                                    border.width: 1
                                    border.color: closeMouse.containsMouse
                                                  ? root.themePrimary
                                                  : Qt.rgba(255, 255, 255, 0.14)
                                    antialiasing: true
                                    scale: closeMouse.pressed ? 0.90 : (closeMouse.containsMouse ? 1.06 : 1.0)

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
                                            duration: animStyle.fadeDuration
                                            easing.type: animStyle.smoothEasing
                                        }
                                    }
                                    Behavior on border.color {
                                        ColorAnimation {
                                            duration: animStyle.fadeDuration
                                            easing.type: animStyle.smoothEasing
                                        }
                                    }

                                    Text {
                                        anchors.centerIn: parent
                                        text: "󰅖"
                                        font.family: root.iconFontFamily
                                        color: closeMouse.containsMouse ? root.themePrimary : root.themeText
                                        font.pixelSize: 13

                                        Behavior on color {
                                            ColorAnimation {
                                                duration: animStyle.fadeDuration
                                                easing.type: animStyle.smoothEasing
                                            }
                                        }
                                    }

                                    MouseArea {
                                        id: closeMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (slotWin.currentNotifId !== -1) {
                                                screenScope.closeNotification(slotWin.currentNotifId)
                                            }
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                anchors.leftMargin: 12
                                anchors.rightMargin: 12
                                anchors.bottomMargin: 6
                                height: 3
                                radius: 1.5
                                color: Qt.rgba(255, 255, 255, 0.12)
                                antialiasing: true

                                Rectangle {
                                    width: Math.max(0, parent.width * slotWin.lifeProgress)
                                    height: parent.height
                                    radius: parent.radius
                                    color: root.themePrimary
                                    antialiasing: true
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}