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
    property color themeSurface: Qt.rgba(0, 0, 0, 0.48)

    property string scriptPath: Quickshell.env("HOME") + "/.config/hypr/scripts/qs_dialog.sh"

    property bool menuOpen: false
    property bool menuVisibleState: false
    property string targetMonitorName: ""
    property real clickX: 0
    property real clickY: 0
    property int selectedIndex: -1

    function mixColor(c1, c2, ratio, alphaVal) {
        let col1 = Qt.color(c1)
        let col2 = Qt.color(c2)
        let r = col1.r * (1 - ratio) + col2.r * ratio
        let g = col1.g * (1 - ratio) + col2.g * ratio
        let b = col1.b * (1 - ratio) + col2.b * ratio
        return Qt.rgba(r, g, b, alphaVal)
    }

    readonly property var menuItems: [
        {
            icon: "󰆍",
            label: "Open Terminal",
            dividerBefore: false,
            cmd: "kitty"
        },
        {
            icon: "󰉋",
            label: "Open Files",
            dividerBefore: false,
            cmd: "nautilus"
        },
        {
            icon: "󰀻",
            label: "App Drawer",
            dividerBefore: false,
            cmd: "quickshell -c ~/.config/hypr/quickshell/drawer/"
        },
        {
            icon: "󰝰",
            label: "New Folder",
            dividerBefore: true,
            cmd: "mkdir -p \"$HOME/Desktop\"; base=\"$HOME/Desktop/New Folder\"; target=\"$base\"; i=2; while [ -e \"$target\" ]; do target=\"$base $i\"; i=$((i+1)); done; mkdir -p \"$target\" && nautilus \"$HOME/Desktop\""
        },
        {
            icon: "󰄀",
            label: "Screenshot",
            dividerBefore: false,
            cmd: "sleep 0.15; dir=\"$HOME/Pictures/Screenshots\"; mkdir -p \"$dir\"; fname=\"Screenshot_$(date +'%Y-%m-%d_%H-%M-%S').png\"; f=\"$dir/$fname\"; if command -v grim >/dev/null 2>&1 && command -v slurp >/dev/null 2>&1; then geom=\"$(slurp)\"; if [ -n \"$geom\" ] && grim -g \"$geom\" \"$f\"; then if command -v wl-copy >/dev/null 2>&1; then wl-copy < \"$f\"; fi; if command -v notify-send >/dev/null 2>&1; then notify-send -i \"$f\" \"Screenshot Saved\" \"Saved to ~/Pictures/Screenshots/$fname\"; fi; fi; elif command -v hyprshot >/dev/null 2>&1; then if hyprshot -m region -o \"$dir\" -f \"$fname\" -s && [ -f \"$f\" ]; then if command -v wl-copy >/dev/null 2>&1; then wl-copy < \"$f\"; fi; if command -v notify-send >/dev/null 2>&1; then notify-send -i \"$f\" \"Screenshot Saved\" \"Saved to ~/Pictures/Screenshots/$fname\"; fi; fi; elif command -v gnome-screenshot >/dev/null 2>&1; then if gnome-screenshot -a -f \"$f\" && [ -f \"$f\" ]; then if command -v notify-send >/dev/null 2>&1; then notify-send -i \"$f\" \"Screenshot Saved\" \"Saved to ~/Pictures/Screenshots/$fname\"; fi; fi; fi"
        },
        {
            icon: "󰈊",
            label: "Color Picker",
            dividerBefore: false,
            cmd: "sleep 0.15; if command -v hyprpicker >/dev/null 2>&1; then hex=\"$(hyprpicker -a -f hex)\"; if [ -n \"$hex\" ] && command -v notify-send >/dev/null 2>&1; then notify-send \"Color Copied\" \"$hex copied to clipboard\"; fi; elif command -v grim >/dev/null 2>&1 && command -v slurp >/dev/null 2>&1 && command -v magick >/dev/null 2>&1; then pt=\"$(slurp -p)\"; [ -z \"$pt\" ] && exit 0; hex=\"$(grim -g \"$pt\" -t ppm - | magick - -format '%[hex:p{0,0}]' info:- | tr '[:lower:]' '[:upper:]')\"; [ -n \"$hex\" ] && hex=\"#$hex\"; if [ -n \"$hex\" ]; then if command -v wl-copy >/dev/null 2>&1; then printf '%s' \"$hex\" | wl-copy; fi; if command -v notify-send >/dev/null 2>&1; then notify-send \"Color Copied\" \"$hex copied to clipboard\"; fi; fi; else if command -v notify-send >/dev/null 2>&1; then notify-send \"Color Picker\" \"Install hyprpicker\"; fi; fi"
        },
        {
            icon: "󰸉",
            label: "Change Wallpaper",
            dividerBefore: true,
            cmd: root.scriptPath + " wallpaper open"
        }
    ]

    QtObject {
        id: animStyle
        property int base: root.animDuration > 0 ? Math.min(root.animDuration, 260) : 220
        property int enterDuration: Math.round(base * 1.15)
        property int fadeDuration: Math.round(base * 0.8)
        property int microDuration: Math.round(base * 0.6)
        property int scaleDuration: Math.round(base * 1.0)
        property var smoothEasing: Easing.OutQuint
        property var expoEasing: Easing.OutExpo
    }

    function openMenuAt(monitorName, px, py) {
        openAnimTimer.stop()
        root.menuVisibleState = false
        root.menuOpen = false
        root.targetMonitorName = monitorName
        root.clickX = px
        root.clickY = py
        root.selectedIndex = -1
        root.menuOpen = true
        openAnimTimer.restart()
    }

    function closeMenu() {
        openAnimTimer.stop()
        root.menuVisibleState = false
        root.menuOpen = false
        root.selectedIndex = -1
    }

    function runCommand(cmd) {
        root.closeMenu()
        if (cmd && cmd !== "") {
            let envPrefix = "export HYPRLAND_INSTANCE_SIGNATURE='" + (Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") || "") + "'; " +
                            "export WAYLAND_DISPLAY='" + (Quickshell.env("WAYLAND_DISPLAY") || "") + "'; " +
                            "export XDG_RUNTIME_DIR='" + (Quickshell.env("XDG_RUNTIME_DIR") || "") + "'; "
            Quickshell.execDetached(["bash", "-c", envPrefix + "nohup bash -c " + "'" + String(cmd).replace(/'/g, "'\\''") + "' >/dev/null 2>&1 &"])
        }
    }

    function runItemByIndex(idx) {
        if (idx >= 0 && idx < root.menuItems.length) {
            root.runCommand(root.menuItems[idx].cmd)
        }
    }

    Timer {
        id: openAnimTimer
        interval: 16
        repeat: false
        onTriggered: {
            if (root.menuOpen) {
                root.menuVisibleState = true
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
                if (rMatch && rMatch[1]) root.themeRounding = Math.min(Math.max(parseInt(rMatch[1]), 14), 24)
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

    Variants {
        model: Quickshell.screens

        delegate: PanelWindow {
            id: desktopCatcher
            required property var modelData
            screen: modelData

            WlrLayershell.layer: WlrLayer.Bottom
            WlrLayershell.namespace: "qs-desktop-catcher"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            exclusiveZone: -1

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            color: "transparent"

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onPressed: (mouse) => {
                    if (mouse.button === Qt.RightButton) {
                        if (desktopCatcher.screen) {
                            root.openMenuAt(desktopCatcher.screen.name, mouse.x, mouse.y)
                        }
                    } else if (mouse.button === Qt.LeftButton) {
                        root.closeMenu()
                    }
                }
            }
        }
    }

    Variants {
        model: Quickshell.screens

        delegate: PanelWindow {
            id: backdropWindow
            required property var modelData
            screen: modelData

            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.namespace: "qs-context-backdrop"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            exclusiveZone: -1

            visible: root.menuOpen

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            color: "transparent"

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                onPressed: root.closeMenu()
            }
        }
    }

    Variants {
        model: Quickshell.screens

        delegate: PanelWindow {
            id: menuWindow
            required property var modelData
            screen: modelData

            property bool isTargetMonitor: modelData && modelData.name === root.targetMonitorName

            property int cardWidth: 236
            property int cardHeight: Math.max(1, Math.round(mainColumn.implicitHeight + 24))

            property int clampedX: {
                if (!screen) return 0
                let x = Math.round(root.clickX)
                if (x + cardWidth + 12 > screen.width) {
                    x = Math.round(root.clickX - cardWidth)
                }
                return Math.max(12, Math.min(x, screen.width - cardWidth - 12))
            }

            property int clampedY: {
                if (!screen) return 0
                let y = Math.round(root.clickY)
                if (y + cardHeight + 16 > screen.height) {
                    y = Math.round(root.clickY - cardHeight)
                }
                return Math.max(12, Math.min(y, screen.height - cardHeight - 12))
            }

            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "qs-context-menu"
            WlrLayershell.keyboardFocus: (isTargetMonitor && root.menuOpen) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            exclusiveZone: -1

            visible: modelData !== null && root.menuOpen && isTargetMonitor

            anchors {
                top: true
                left: true
            }

            margins {
                top: clampedY
                left: clampedX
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
                onActivated: root.closeMenu()
            }

            Item {
                id: keyHandlerItem
                anchors.fill: parent
                focus: isTargetMonitor && root.menuOpen
                enabled: root.menuOpen

                property bool settled: false
                property bool activeVisibility: root.menuVisibleState
                property bool pointerInside: cardHover.hovered

                layer.enabled: root.animEnabled && !settled && root.menuOpen
                layer.smooth: true

                onActiveVisibilityChanged: {
                    if (activeVisibility) {
                        settled = false
                        settleTimer.restart()
                    } else {
                        settleTimer.stop()
                        settled = true
                    }
                }

                Timer {
                    id: settleTimer
                    interval: animStyle.enterDuration + 40
                    repeat: false
                    onTriggered: keyHandlerItem.settled = true
                }

                Keys.onPressed: (event) => {
                    if (!root.menuOpen) return
                    let count = root.menuItems.length
                    if (event.key === Qt.Key_Escape) {
                        root.closeMenu()
                        event.accepted = true
                    } else if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab) {
                        root.selectedIndex = (root.selectedIndex + 1) % count
                        event.accepted = true
                    } else if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab) {
                        root.selectedIndex = (root.selectedIndex - 1 + count) % count
                        event.accepted = true
                    } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                        if (root.selectedIndex >= 0) {
                            root.runItemByIndex(root.selectedIndex)
                        }
                        event.accepted = true
                    }
                }

                opacity: root.menuVisibleState ? 1.0 : 0.0
                scale: root.menuVisibleState ? 1.0 : 0.94
                transformOrigin: Item.TopLeft

                transform: Translate {
                    y: root.menuVisibleState ? 0 : 8

                    Behavior on y {
                        NumberAnimation {
                            duration: (root.animEnabled && root.menuVisibleState) ? animStyle.enterDuration : 0
                            easing.type: animStyle.expoEasing
                        }
                    }
                }

                Behavior on scale {
                    NumberAnimation {
                        duration: (root.animEnabled && root.menuVisibleState) ? animStyle.enterDuration : 0
                        easing.type: animStyle.expoEasing
                    }
                }

                Behavior on opacity {
                    NumberAnimation {
                        duration: (root.animEnabled && root.menuVisibleState) ? animStyle.fadeDuration : 0
                        easing.type: animStyle.smoothEasing
                    }
                }

                HoverHandler {
                    id: cardHover
                }

                Rectangle {
                    id: cardRect
                    anchors.fill: parent
                    radius: root.themeRounding
                    color: Qt.alpha(root.themeBackground, root.themeBgAlpha)
                    border.width: root.themeBorderSize
                    border.color: keyHandlerItem.pointerInside
                                  ? Qt.alpha(root.themePrimary, 0.50)
                                  : Qt.alpha(root.themePrimary, 0.35)
                    antialiasing: true
                    clip: true

                    Behavior on border.color {
                        ColorAnimation {
                            duration: (root.animEnabled && root.menuOpen) ? animStyle.fadeDuration : 0
                            easing.type: animStyle.smoothEasing
                        }
                    }
                }

                ColumnLayout {
                    id: mainColumn
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 6

                    Repeater {
                        model: root.menuItems

                        delegate: ColumnLayout {
                            id: rowWrapper
                            required property var modelData
                            required property int index

                            Layout.fillWidth: true
                            spacing: 6

                            Rectangle {
                                visible: rowWrapper.modelData.dividerBefore
                                Layout.fillWidth: true
                                Layout.preferredHeight: 1
                                Layout.leftMargin: 4
                                Layout.rightMargin: 4
                                Layout.topMargin: 2
                                Layout.bottomMargin: 2
                                color: Qt.rgba(1.0, 1.0, 1.0, 0.16)
                            }

                            Item {
                                id: menuRow
                                Layout.fillWidth: true
                                Layout.preferredHeight: 40

                                property bool isHighlighted: rowMouse.containsMouse || root.selectedIndex === rowWrapper.index

                                scale: rowMouse.pressed ? 0.97 : 1.0
                                Behavior on scale {
                                    NumberAnimation {
                                        duration: (root.animEnabled && root.menuOpen) ? animStyle.microDuration : 0
                                        easing.type: animStyle.smoothEasing
                                    }
                                }

                                Rectangle {
                                    anchors.fill: parent
                                    radius: Math.max(10, root.themeRounding - 10)
                                    color: menuRow.isHighlighted
                                           ? root.mixColor(root.themeBackground, root.themePrimary, 0.28, 0.72)
                                           : root.themeSurface
                                    border.width: menuRow.isHighlighted ? 1.5 : 1
                                    border.color: menuRow.isHighlighted
                                                  ? root.themePrimary
                                                  : Qt.rgba(1.0, 1.0, 1.0, 0.14)
                                    antialiasing: true

                                    Behavior on color {
                                        ColorAnimation {
                                            duration: (root.animEnabled && root.menuOpen) ? animStyle.microDuration : 0
                                            easing.type: animStyle.smoothEasing
                                        }
                                    }
                                    Behavior on border.color {
                                        ColorAnimation {
                                            duration: (root.animEnabled && root.menuOpen) ? animStyle.microDuration : 0
                                            easing.type: animStyle.smoothEasing
                                        }
                                    }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 8
                                        anchors.rightMargin: 12
                                        spacing: 10

                                        Rectangle {
                                            width: 28
                                            height: 28
                                            radius: 8
                                            color: menuRow.isHighlighted
                                                   ? Qt.alpha(root.themePrimary, 0.28)
                                                   : Qt.alpha(root.themePrimary, 0.14)
                                            border.width: 1
                                            border.color: menuRow.isHighlighted
                                                          ? root.themePrimary
                                                          : Qt.alpha(root.themePrimary, 0.35)
                                            antialiasing: true

                                            Behavior on color {
                                                ColorAnimation {
                                                    duration: (root.animEnabled && root.menuOpen) ? animStyle.microDuration : 0
                                                    easing.type: animStyle.smoothEasing
                                                }
                                            }
                                            Behavior on border.color {
                                                ColorAnimation {
                                                    duration: (root.animEnabled && root.menuOpen) ? animStyle.microDuration : 0
                                                    easing.type: animStyle.smoothEasing
                                                }
                                            }

                                            Text {
                                                anchors.centerIn: parent
                                                text: rowWrapper.modelData.icon
                                                font.family: root.iconFontFamily
                                                font.pixelSize: 14
                                                color: menuRow.isHighlighted ? root.themePrimary : root.themeText
                                                style: Text.Raised
                                                styleColor: Qt.rgba(0, 0, 0, 0.90)
                                                Behavior on color {
                                                    ColorAnimation {
                                                        duration: (root.animEnabled && root.menuOpen) ? animStyle.microDuration : 0
                                                        easing.type: animStyle.smoothEasing
                                                    }
                                                }
                                            }
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: rowWrapper.modelData.label
                                            font.family: root.fontFamily
                                            font.pixelSize: 13
                                            font.weight: menuRow.isHighlighted ? Font.Bold : Font.DemiBold
                                            color: root.themeText
                                            elide: Text.ElideRight
                                            style: Text.Raised
                                            styleColor: Qt.rgba(0, 0, 0, 0.90)
                                        }
                                    }
                                }

                                MouseArea {
                                    id: rowMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onEntered: root.selectedIndex = rowWrapper.index
                                    onClicked: root.runCommand(rowWrapper.modelData.cmd)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}