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
    property string lastSavedJson: ""

    QtObject {
        id: style
        property int base: root.animDuration > 0 ? Math.min(root.animDuration, 260) : 220
        property int animDuration: base
        property int fadeDuration: Math.round(base * 0.85)
        property int microDuration: Math.round(base * 0.65)
        property int scaleDuration: Math.round(base * 1.1)
        property var smoothEasing: Easing.OutQuint
        property var fadeEasing: Easing.OutQuint
        property var expoEasing: Easing.OutExpo
    }

    function mixColor(c1, c2, ratio, alphaVal) {
        let col1 = Qt.color(c1)
        let col2 = Qt.color(c2)
        let r = col1.r * (1 - ratio) + col2.r * ratio
        let g = col1.g * (1 - ratio) + col2.g * ratio
        let b = col1.b * (1 - ratio) + col2.b * ratio
        return Qt.rgba(r, g, b, alphaVal)
    }

    function escapeShell(arg) {
        return "'" + String(arg).replace(/'/g, "'\\''") + "'"
    }

    Process { id: rootExecProcess }
    function exec(cmd) {
        rootExecProcess.running = false
        rootExecProcess.command = ["bash", "-c", "(" + cmd + ") >/dev/null 2>&1 & disown"]
        rootExecProcess.running = true
    }

    property string savedAppsFilePath: Quickshell.env("HOME") + "/.config/quickshell/json/dock_pinned.json"

    ListModel {
        id: pinnedAppsModel
    }

    FileView {
        id: savedAppsFile
        path: root.savedAppsFilePath
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                let content = text().trim()
                if (content !== "") {
                    if (root.lastSavedJson !== "" && content === root.lastSavedJson) {
                        return
                    }
                    let apps = JSON.parse(content)
                    if (apps && Array.isArray(apps) && apps.length > 0) {
                        pinnedAppsModel.clear()
                        for (let i = 0; i < apps.length; i++) {
                            pinnedAppsModel.append(apps[i])
                        }
                        root.lastSavedJson = content
                        return
                    }
                }
            } catch (e) {}

            if (pinnedAppsModel.count === 0) root.loadDefaultApps()
        }
        onLoadFailed: {
            if (pinnedAppsModel.count === 0) root.loadDefaultApps()
        }
    }

    Process { id: saveProcess }

    function loadDefaultApps() {
        pinnedAppsModel.clear()
        pinnedAppsModel.append({ name: "Terminal", iconName: "kitty", cmd: "kitty", wmClass: "kitty", process: "kitty", filePath: "" })
        pinnedAppsModel.append({ name: "Files", iconName: "org.gnome.Nautilus", cmd: "nautilus", wmClass: "org.gnome.nautilus", process: "nautilus", filePath: "" })
        pinnedAppsModel.append({ name: "Calculator", iconName: "org.gnome.Calculator", cmd: "gnome-calculator", wmClass: "org.gnome.calculator", process: "gnome-calculator", filePath: "" })
        pinnedAppsModel.append({ name: "Disks", iconName: "org.gnome.DiskUtility", cmd: "gnome-disks", wmClass: "org.gnome.diskutility", process: "gnome-disks", filePath: "" })
        root.savePinnedApps()
    }

    function savePinnedApps() {
        let apps = []
        for (let i = 0; i < pinnedAppsModel.count; i++) {
            let item = pinnedAppsModel.get(i)
            apps.push({
                name: item.name,
                iconName: item.iconName,
                cmd: item.cmd,
                wmClass: item.wmClass,
                process: item.process,
                filePath: item.filePath || ""
            })
        }
        let jsonStr = JSON.stringify(apps)
        root.lastSavedJson = jsonStr

        saveProcess.running = false
        saveProcess.command = [
            "python3", "-c",
            "import sys, os; os.makedirs(os.path.dirname(sys.argv[1]), exist_ok=True); open(sys.argv[1], 'w', encoding='utf-8').write(sys.argv[2])",
            root.savedAppsFilePath,
            jsonStr
        ]
        saveProcess.running = true
    }

    function isAppPinned(app) {
        if (!app) return false
        let targetPath = app.filePath || ""
        let targetClass = (app.wmClass || "").toLowerCase()
        let targetCmd = (app.cmd || "").toLowerCase()
        for (let i = 0; i < pinnedAppsModel.count; i++) {
            let item = pinnedAppsModel.get(i)
            let pPath = item.filePath || ""
            let pClass = (item.wmClass || "").toLowerCase()
            let pCmd = (item.cmd || "").toLowerCase()

            if (targetPath && pPath && targetPath === pPath) return true
            if (targetClass && pClass && (targetClass === pClass || targetClass.includes(pClass) || pClass.includes(targetClass))) return true
            if (targetCmd && pCmd && (targetCmd === pCmd || targetCmd.includes(pCmd) || pCmd.includes(targetCmd))) return true
        }
        return false
    }

    function togglePinApp(app) {
        if (!app) return
        let targetPath = app.filePath || ""
        let targetClass = (app.wmClass || "").toLowerCase()
        let targetCmd = (app.cmd || "").toLowerCase()
        let newList = []
        let found = false

        for (let i = 0; i < pinnedAppsModel.count; i++) {
            let item = pinnedAppsModel.get(i)
            let pPath = item.filePath || ""
            let pClass = (item.wmClass || "").toLowerCase()
            let pCmd = (item.cmd || "").toLowerCase()

            let isMatch = false
            if (targetPath && pPath && targetPath === pPath) {
                isMatch = true
            } else if (targetClass && pClass && (targetClass === pClass || targetClass.includes(pClass) || pClass.includes(targetClass))) {
                isMatch = true
            } else if (targetCmd && pCmd && (targetCmd === pCmd || targetCmd.includes(pCmd) || pCmd.includes(targetCmd))) {
                isMatch = true
            }

            if (isMatch) {
                found = true
            } else {
                newList.push({
                    name: item.name,
                    iconName: item.iconName,
                    cmd: item.cmd,
                    wmClass: item.wmClass,
                    process: item.process,
                    filePath: item.filePath || ""
                })
            }
        }

        if (!found) {
            newList.push({
                name: app.name,
                iconName: app.iconName,
                cmd: app.cmd,
                wmClass: app.wmClass,
                process: app.process,
                filePath: app.filePath || ""
            })
        }

        pinnedAppsModel.clear()
        for (let i = 0; i < newList.length; i++) {
            pinnedAppsModel.append(newList[i])
        }
        root.savePinnedApps()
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
                if (rMatch && rMatch[1]) root.themeRounding = Math.min(Math.max(parseInt(rMatch[1]) + 4, 18), 28)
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
        id: bootTimer
        interval: 80
        running: true
        repeat: false
        onTriggered: {
            savedAppsFile.reload()
            colorFile.reload()
            generalFile.reload()
            animConfigFile.reload()
        }
    }

    Variants {
        model: Quickshell.screens

        delegate: PanelWindow {
            id: dockWindow
            required property var modelData
            screen: modelData

            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.namespace: "qs-dock"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            exclusiveZone: -1

            anchors {
                bottom: true
            }

            implicitWidth: Math.max(dockContainer.width + 96, 320)

            property int currentHitboxHeight: 165
            implicitHeight: currentHitboxHeight
            color: "transparent"

            mask: Region {
                item: dockWindow.dockShouldBeVisible ? activeHoverMask : bottomRevealArea
            }

            property string outputName: dockWindow.screen ? dockWindow.screen.name : ""

            property string activeTooltipText: ""
            property real activeTooltipX: 0

            property bool isOverlapped: false
            property bool dockPinnedOpen: false

            property bool dockHovered: dockHoverHandler.hovered
            property bool bottomHovered: bottomHoverHandler.hovered
            property bool anyHovered: dockHovered || bottomHovered

            property bool dockLatchedOpen: false

            onAnyHoveredChanged: {
                if (anyHovered) {
                    dockHideTimer.stop()
                    dockLatchedOpen = true
                } else {
                    dockHideTimer.restart()
                }
            }

            Timer {
                id: dockHideTimer
                interval: 650
                repeat: false
                onTriggered: {
                    if (!dockWindow.anyHovered && !dockWindow.isDraggingAny) {
                        dockWindow.dockLatchedOpen = false
                    }
                }
            }

            property bool isDraggingAny: false
            property int dragSourceIndex: -1
            property int dragTargetIndex: -1
            property real dragPointerX: 0
            property real dragGrabOffsetX: 28
            property var draggedAppData: null

            property bool dockShouldBeVisible: dockPinnedOpen || dockLatchedOpen || isDraggingAny || !isOverlapped
            property var runningClients: []
            property string focusedClass: ""
            property var unpinnedApps: []

            property real lastHoveredX: -1

            readonly property int totalSlotCount: 1 + pinnedAppsModel.count + dockWindow.unpinnedApps.length
            readonly property real baseSlotWidth: 56
            readonly property real maxSlotZoomWidth: 74
            readonly property real baseDockHeight: 74
            readonly property real maxDockZoomHeight: 84

            property real targetZoomIntensity: (dockWindow.dockHovered && !dockWindow.isDraggingAny) ? 1.0 : 0.0
            property real activeZoomIntensity: targetZoomIntensity

            Behavior on activeZoomIntensity {
                NumberAnimation {
                    duration: root.animEnabled ? 150 : 0
                    easing.type: style.smoothEasing
                }
            }

            function finishDrag(commit) {
                if (!dockWindow.isDraggingAny) return
                let from = dockWindow.dragSourceIndex
                let to = dockWindow.dragTargetIndex
                dockWindow.isDraggingAny = false
                dockWindow.dragSourceIndex = -1
                dockWindow.dragTargetIndex = -1
                dockWindow.draggedAppData = null
                if (commit && from !== to && from >= 0 && to >= 0 && from < pinnedAppsModel.count && to < pinnedAppsModel.count) {
                    pinnedAppsModel.move(from, to, 1)
                    root.savePinnedApps()
                }
            }

            function getStableItemCenterX(type, index) {
                let baseW = dockWindow.baseSlotWidth
                let pCount = pinnedAppsModel.count
                let uCount = dockWindow.unpinnedApps.length

                let layoutW = baseW
                if (pCount > 0 || uCount > 0) layoutW += 13.5
                if (pCount > 0) layoutW += 8 + pCount * baseW + Math.max(0, pCount - 1) * 6
                if (pCount > 0 && uCount > 0) layoutW += 13.5
                if (uCount > 0) layoutW += 8 + uCount * baseW + Math.max(0, uCount - 1) * 6

                let dockW = layoutW + 26
                let startX = (rootContainer.width - dockW) / 2 + 13

                let cx = startX
                if (type === "launcher") return cx + baseW / 2

                cx += baseW + 8
                if (pCount > 0 || uCount > 0) {
                    cx += 5.5
                    if (type === "pinned") return cx + 8 + index * (baseW + 6) + baseW / 2
                    if (pCount > 0) cx += 8 + pCount * baseW + Math.max(0, pCount - 1) * 6
                }

                if (pCount > 0 && uCount > 0) cx += 13.5

                if (type === "unpinned") return cx + 8 + index * (baseW + 6) + baseW / 2

                return 0
            }

            function getZoomFactorForCenter(itemCenterX) {
                if (!root.animEnabled || dockWindow.isDraggingAny || dockWindow.activeZoomIntensity === 0) return 0.0
                let dist = Math.abs(itemCenterX - dockWindow.lastHoveredX)
                let radius = 148.0
                if (dist >= radius) return 0.0
                let norm = dist / radius
                return 0.5 * (1.0 + Math.cos(Math.PI * norm)) * dockWindow.activeZoomIntensity
            }

            Process { id: launchProcess }

            function launchApp(app) {
                if (!app) return

                let filePath = (app.filePath || "").trim()
                let cmd = (app.cmd || "").trim()
                let wmClass = (app.wmClass || "").trim()

                let bashScript = `
                    fp=${root.escapeShell(filePath)}
                    c=${root.escapeShell(cmd)}
                    w=${root.escapeShell(wmClass)}

                    if [ -n "$fp" ] && [ -f "$fp" ]; then
                        gio launch "$fp" >/dev/null 2>&1 & disown
                        exit 0
                    fi

                    for target in "$w" "$c" "$(basename "$fp" 2>/dev/null)"; do
                        if [ -n "$target" ]; then
                            clean="\${target%.desktop}"
                            if gtk-launch "$clean" >/dev/null 2>&1; then
                                exit 0
                            fi
                        fi
                    done

                    for target in "$w" "$c"; do
                        if [[ "$target" == *.* ]]; then
                            base="\${target##*.}"
                            base_lower="\${base,,}"
                            if command -v "gnome-$base_lower" >/dev/null 2>&1; then
                                "gnome-$base_lower" >/dev/null 2>&1 & disown
                                exit 0
                            elif command -v "$base_lower" >/dev/null 2>&1; then
                                "$base_lower" >/dev/null 2>&1 & disown
                                exit 0
                            fi
                        fi
                    done

                    if [ -n "$c" ] && command -v "$c" >/dev/null 2>&1; then
                        "$c" >/dev/null 2>&1 & disown
                        exit 0
                    fi

                    if [ -n "$c" ]; then
                        eval "$c" >/dev/null 2>&1 & disown
                        exit 0
                    fi
                `
                launchProcess.running = false
                launchProcess.command = ["bash", "-c", bashScript]
                launchProcess.running = true
            }

            Process {
                id: clientProcess
                stdout: StdioCollector {
                    onStreamFinished: {
                        try {
                            let output = text.trim()
                            if (!output) return
                            let data = JSON.parse(output)

                            dockWindow.runningClients = data.clients || []
                            dockWindow.focusedClass = (data.focused || "").toLowerCase()
                            dockWindow.isOverlapped = data.overlap === true

                            let info = data.running_info || []
                            let unpinned = []

                            for (let i = 0; i < info.length; i++) {
                                let app = info[i]
                                let isPinned = false
                                let rClass = (app.wmClass || "").toLowerCase()
                                let rCmd = (app.cmd || "").toLowerCase()

                                for (let j = 0; j < pinnedAppsModel.count; j++) {
                                    let pItem = pinnedAppsModel.get(j)
                                    let pClass = (pItem.wmClass || "").toLowerCase()
                                    let pCmd = (pItem.cmd || "").toLowerCase()

                                    if (
                                        (rClass && pClass && (rClass === pClass || rClass.includes(pClass) || pClass.includes(rClass))) ||
                                        (rCmd && pCmd && (rCmd === pCmd || rCmd.includes(pCmd) || pCmd.includes(rCmd)))
                                    ) {
                                        isPinned = true
                                        break
                                    }
                                }
                                if (!isPinned) {
                                    let alreadyExists = unpinned.some(item => (item.wmClass || "").toLowerCase() === rClass)
                                    if (!alreadyExists) {
                                        unpinned.push(app)
                                    }
                                }
                            }
                            dockWindow.unpinnedApps = unpinned

                            if (!dockWindow.isDraggingAny && data.pinned_resolved && Array.isArray(data.pinned_resolved)) {
                                for (let i = 0; i < data.pinned_resolved.length; i++) {
                                    let pRes = data.pinned_resolved[i]
                                    if (!pRes.iconName || !pRes.iconName.startsWith("/")) continue
                                    let rClass = (pRes.wmClass || "").toLowerCase()
                                    let rCmd = (pRes.cmd || "").toLowerCase()
                                    for (let j = 0; j < pinnedAppsModel.count; j++) {
                                        let item = pinnedAppsModel.get(j)
                                        let pClass = (item.wmClass || "").toLowerCase()
                                        let pCmd = (item.cmd || "").toLowerCase()
                                        if ((rClass && pClass && rClass === pClass) || (rCmd && pCmd && rCmd === pCmd)) {
                                            if (item.iconName !== pRes.iconName) {
                                                pinnedAppsModel.setProperty(j, "iconName", pRes.iconName)
                                            }
                                            break
                                        }
                                    }
                                }
                            }
                        } catch (e) {}
                    }
                }
            }

            Timer {
                id: clientTimer
                interval: 400
                running: true
                repeat: true
                triggeredOnStart: true
                onTriggered: {
                    if (clientProcess.running) return
                    let pyScript = `
import json, subprocess, sys, os, re

CACHE_PATH = "/tmp/qs_dock_meta_cache.json"

def load_cache():
    if os.path.exists(CACHE_PATH):
        try:
            with open(CACHE_PATH, "r", encoding="utf-8") as f:
                return json.load(f)
        except Exception:
            pass
    return {"icons": {}, "desktop": {}, "entries": None}

def save_cache(c):
    try:
        data = {"icons": c.get("icons", {}), "desktop": c.get("desktop", {})}
        with open(CACHE_PATH, "w", encoding="utf-8") as f:
            json.dump(data, f)
    except Exception:
        pass

CACHE = load_cache()

def get_desktop_entries():
    if CACHE.get("entries") is not None:
        return CACHE["entries"]
    dirs = [
        os.path.expanduser("~/.local/share/applications"),
        "/usr/share/applications",
        "/usr/local/share/applications",
        "/var/lib/flatpak/exports/share/applications",
        os.path.expanduser("~/.local/share/flatpak/exports/share/applications")
    ]
    entries = []
    for d in dirs:
        if not os.path.isdir(d): continue
        try:
            for f in os.listdir(d):
                if f.endswith(".desktop"):
                    p = os.path.join(d, f)
                    try:
                        with open(p, "r", encoding="utf-8", errors="ignore") as file_obj:
                            lines = file_obj.read().splitlines()
                            exec_l = next((l.split("=", 1)[1].strip() for l in lines if l.startswith("Exec=")), "")
                            name_l = next((l.split("=", 1)[1].strip() for l in lines if l.startswith("Name=")), "")
                            icon_l = next((l.split("=", 1)[1].strip() for l in lines if l.startswith("Icon=")), "")
                            wm_l = next((l.split("=", 1)[1].strip() for l in lines if l.startswith("StartupWMClass=")), "")
                            clean_cmd = re.sub(r'%[fFuUikKc]', '', exec_l).strip()
                            entries.append({
                                "stem": f[:-8].lower(),
                                "path": p,
                                "cmd": clean_cmd,
                                "name": name_l,
                                "icon": icon_l,
                                "wm": wm_l
                            })
                    except Exception:
                        pass
        except Exception:
            pass
    CACHE["entries"] = entries
    return entries

def resolve_desktop_meta(cls):
    if not cls: return "", cls, cls.capitalize(), cls
    cls_clean = cls.strip().lower()
    if cls_clean in CACHE["desktop"]:
        d = CACHE["desktop"][cls_clean]
        return d[0], d[1], d[2], d[3]

    entries = get_desktop_entries()
    stem = cls_clean.split(".")[-1]
    res = ("", cls, stem.capitalize(), cls)

    for e in entries:
        if e["wm"] and e["wm"].lower() == cls_clean:
            res = (e["path"], e["cmd"] or cls, e["name"] or cls, e["icon"] or cls)
            break
    else:
        for e in entries:
            if e["stem"] == cls_clean or e["stem"] == stem:
                res = (e["path"], e["cmd"] or cls, e["name"] or cls, e["icon"] or cls)
                break
        else:
            for e in entries:
                cmd_base = os.path.basename(e["cmd"].split()[0]).lower() if e["cmd"] else ""
                if cmd_base and (cmd_base == cls_clean or cmd_base == stem):
                    res = (e["path"], e["cmd"] or cls, e["name"] or cls, e["icon"] or cls)
                    break
            else:
                for e in entries:
                    if cls_clean in e["stem"] or stem in e["stem"] or e["stem"] in cls_clean:
                        res = (e["path"], e["cmd"] or cls, e["name"] or cls, e["icon"] or cls)
                        break

    CACHE["desktop"][cls_clean] = list(res)
    return res

def find_icon(icon_name, wm_class="", file_path=""):
    if not icon_name and not wm_class: return ""
    if icon_name and os.path.isabs(icon_name) and os.path.exists(icon_name): return icon_name

    cache_key = f"{icon_name}|{wm_class}"
    if cache_key in CACHE["icons"]:
        cached_val = CACHE["icons"][cache_key]
        if not cached_val.startswith("/") or os.path.exists(cached_val):
            return cached_val

    search_keys = []
    for item in [icon_name, wm_class]:
        if not item: continue
        search_keys.append(item)
        search_keys.append(item.lower())
        if "." in item:
            stem = item.split(".")[-1]
            search_keys.extend([stem, stem.lower(), "gnome-" + stem.lower(), "org.gnome." + stem])

    unique_keys = []
    seen_keys = set()
    for k in search_keys:
        if k and k not in seen_keys:
            seen_keys.add(k)
            unique_keys.append(k)

    home = os.path.expanduser("~")
    icon_roots = [
        os.path.join(home, ".local/share/icons"),
        os.path.join(home, ".icons"),
        "/usr/share/icons",
        "/var/lib/flatpak/exports/share/icons",
        os.path.expanduser("~/.local/share/flatpak/exports/share/icons")
    ]

    theme_dirs = []
    for r in icon_roots:
        if os.path.exists(r):
            try:
                for d in os.listdir(r):
                    full = os.path.join(r, d)
                    if os.path.isdir(full):
                        if "whitesur" in d.lower():
                            theme_dirs.insert(0, full)
                        else:
                            theme_dirs.append(full)
            except Exception:
                pass

    subdirs = [
        "apps/scalable", "apps/48", "apps/128", "apps/64", "apps/256", "apps/512",
        "scalable/apps", "48x48/apps", "64x64/apps", "128x128/apps", "256x256/apps",
        "apps/symbolic", "symbolic/apps", "categories/scalable", "places/scalable"
    ]
    extensions = [".svg", ".png", ".xpm"]

    for td in theme_dirs:
        for sub in subdirs:
            target_dir = os.path.join(td, sub)
            if os.path.exists(target_dir):
                for key in unique_keys:
                    for ext in extensions:
                        p = os.path.join(target_dir, key + ext)
                        if os.path.exists(p):
                            CACHE["icons"][cache_key] = p
                            return p

    pixmap_dirs = ["/usr/share/pixmaps", os.path.join(home, ".local/share/pixmaps")]
    for pd in pixmap_dirs:
        if os.path.exists(pd):
            for key in unique_keys:
                for ext in extensions:
                    p = os.path.join(pd, key + ext)
                    if os.path.exists(p):
                        CACHE["icons"][cache_key] = p
                        return p

    for r in icon_roots:
        if os.path.exists(r):
            for key in unique_keys:
                for ext in extensions:
                    for fallback_sub in ["hicolor/scalable/apps", "hicolor/48x48/apps", "hicolor/128x128/apps", "hicolor/256x256/apps", "pixmaps", "hicolor/apps/scalable"]:
                        p = os.path.join(r, fallback_sub, key + ext)
                        if os.path.exists(p):
                            CACHE["icons"][cache_key] = p
                            return p

    fallback = icon_name or wm_class
    CACHE["icons"][cache_key] = fallback
    return fallback

try:
    target_mon_name = sys.argv[1] if len(sys.argv) > 1 else ""
    mon_data = json.loads(subprocess.check_output(["hyprctl", "monitors", "-j"], text=True))
    my_mon = next((m for m in mon_data if m.get("name") == target_mon_name), None)
    if not my_mon:
        my_mon = next((m for m in mon_data if m.get("focused")), mon_data[0] if mon_data else None)

    logical_height = my_mon.get("height", 1080) / my_mon.get("scale", 1.0)
    my_ws_id = my_mon.get("activeWorkspace", {}).get("id", 1)

    clients = json.loads(subprocess.check_output(["hyprctl", "clients", "-j"], text=True))
    classes = []
    running_info = []
    overlap = False
    focused_cls = ""
    seen = set()

    for c in clients:
        if not c.get("mapped") or c.get("hidden"): continue
        cls = str(c.get("class", ""))
        initial_cls = str(c.get("initialClass", ""))
        lookup_target = initial_cls if initial_cls else cls

        if c.get("focusHistoryID") == 0 and cls:
            focused_cls = cls.lower()

        if cls:
            classes.append(cls.lower())
            if cls.lower() not in seen:
                seen.add(cls.lower())
                fpath, cmd_clean, disp_name, raw_icon = resolve_desktop_meta(lookup_target)
                resolved_icon = find_icon(raw_icon, cls, fpath)
                running_info.append({
                    "name": disp_name,
                    "wmClass": cls,
                    "process": cls,
                    "cmd": cmd_clean,
                    "iconName": resolved_icon,
                    "filePath": fpath
                })

        if c.get("workspace", {}).get("id") == my_ws_id:
            if c.get("fullscreen"):
                overlap = True
            else:
                y = c.get("at", [0,0])[1]
                h = c.get("size", [0,0])[1]
                if y + h > logical_height - 110:
                    overlap = True

    pinned_file = os.path.expanduser("~/.config/quickshell/json/dock_pinned.json")
    resolved_pinned = []
    if os.path.exists(pinned_file):
        try:
            with open(pinned_file, "r", encoding="utf-8") as pf:
                p_data = json.load(pf)
                for item in p_data:
                    icon_orig = item.get("iconName", "")
                    wm_cls = item.get("wmClass", "")
                    fp = item.get("filePath", "")
                    resolved_icon = find_icon(icon_orig, wm_cls, fp)
                    item_copy = dict(item)
                    item_copy["iconName"] = resolved_icon
                    resolved_pinned.append(item_copy)
        except Exception:
            pass

    save_cache(CACHE)
    print(json.dumps({"clients": classes, "focused": focused_cls, "overlap": overlap, "running_info": running_info, "pinned_resolved": resolved_pinned}))
except Exception:
    print(json.dumps({"clients": [], "focused": "", "overlap": False, "running_info": [], "pinned_resolved": []}))
`
                    clientProcess.command = ["python3", "-c", pyScript, dockWindow.outputName]
                    clientProcess.running = true
                }
            }

            Item {
                id: rootContainer
                anchors.fill: parent

                Item {
                    id: bottomRevealArea
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: 8
                    z: 1

                    HoverHandler { id: bottomHoverHandler }
                }

                Item {
                    id: activeHoverMask
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    width: dockContainer.width + 24
                    height: dockContainer.height + 34
                }

                Rectangle {
                    id: sharedTooltip
                    height: 28
                    width: tooltipLabel.implicitWidth + 22
                    radius: 10
                    color: Qt.alpha(root.themeBackground, root.themeBgAlpha)
                    border.width: 1
                    border.color: Qt.alpha(root.themePrimary, 0.42)
                    antialiasing: true
                    clip: true
                    z: 30

                    anchors.bottom: dockContainer.top
                    anchors.bottomMargin: 16

                    property real targetX: dockWindow.activeTooltipX - (width / 2)
                    x: Math.max(8, Math.min(targetX, rootContainer.width - width - 8))
                    Behavior on x { NumberAnimation { duration: 130; easing.type: style.fadeEasing } }

                    visible: dockWindow.activeTooltipText !== "" && dockWindow.dockShouldBeVisible && !dockWindow.isDraggingAny
                    opacity: visible ? 1.0 : 0.0
                    Behavior on opacity { NumberAnimation { duration: 130; easing.type: style.fadeEasing } }

                    Rectangle {
                        anchors.fill: parent
                        radius: parent.radius
                        antialiasing: true
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: Qt.rgba(1.0, 1.0, 1.0, 0.16) }
                            GradientStop { position: 0.45; color: Qt.rgba(1.0, 1.0, 1.0, 0.02) }
                            GradientStop { position: 1.0; color: Qt.rgba(1.0, 1.0, 1.0, 0.07) }
                        }
                    }

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 1
                        radius: Math.max(0, parent.radius - 1)
                        color: "transparent"
                        border.width: 1
                        border.color: Qt.rgba(1.0, 1.0, 1.0, 0.14)
                        antialiasing: true
                    }

                    Text {
                        id: tooltipLabel
                        anchors.centerIn: parent
                        text: dockWindow.activeTooltipText
                        color: root.themeText
                        font.family: root.fontFamily
                        font.pixelSize: 11
                        font.weight: Font.Bold
                        style: Text.Raised
                        styleColor: Qt.rgba(0, 0, 0, 0.85)
                    }
                }

                Item {
                    id: dockContainer
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    transformOrigin: Item.Bottom

                    anchors.bottomMargin: dockWindow.dockShouldBeVisible ? 10 : -(dockContainer.height + 28)
                    Behavior on anchors.bottomMargin {
                        NumberAnimation {
                            duration: root.animEnabled ? style.animDuration : 0
                            easing.type: style.smoothEasing
                        }
                    }

                    width: masterDockLayout.implicitWidth + 26 + (dockWindow.activeZoomIntensity * 8)
                    height: dockWindow.baseDockHeight + (dockWindow.maxDockZoomHeight - dockWindow.baseDockHeight) * dockWindow.activeZoomIntensity

                    property real currentRadius: root.themeRounding + (dockWindow.activeZoomIntensity * 3)
                    property real localLightX: dockWindow.lastHoveredX >= 0 ? (dockWindow.lastHoveredX - dockContainer.x) : (dockContainer.width / 2)
                    property real causticStrength: dockWindow.isDraggingAny ? 0.95 : (dockWindow.activeZoomIntensity * 0.85)

                    opacity: dockWindow.dockShouldBeVisible ? 1.0 : 0.0
                    Behavior on opacity {
                        NumberAnimation {
                            duration: root.animEnabled ? style.fadeDuration : 0
                            easing.type: style.fadeEasing
                        }
                    }

                    Rectangle {
                        id: dockGlassSurface
                        anchors.fill: parent
                        radius: dockContainer.currentRadius
                        color: Qt.alpha(root.themeBackground, root.themeBgAlpha)
                        border.width: root.themeBorderSize
                        border.color: dockWindow.dockPinnedOpen
                                      ? root.themePrimary
                                      : ((dockWindow.activeZoomIntensity > 0.01 || dockWindow.isDraggingAny)
                                         ? Qt.alpha(root.themePrimary, 0.55)
                                         : Qt.alpha(root.themePrimary, 0.35))
                        antialiasing: true

                        Behavior on color {
                            ColorAnimation {
                                duration: root.animEnabled ? style.fadeDuration : 0
                                easing.type: style.fadeEasing
                            }
                        }
                        Behavior on border.color {
                            ColorAnimation {
                                duration: root.animEnabled ? style.fadeDuration : 0
                                easing.type: style.fadeEasing
                            }
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: parent.radius
                            antialiasing: true
                            gradient: Gradient {
                                GradientStop { position: 0.0; color: Qt.rgba(1.0, 1.0, 1.0, 0.17) }
                                GradientStop { position: 0.18; color: Qt.rgba(1.0, 1.0, 1.0, 0.05) }
                                GradientStop { position: 0.52; color: Qt.rgba(1.0, 1.0, 1.0, 0.0) }
                                GradientStop { position: 0.86; color: Qt.rgba(0.0, 0.0, 0.0, 0.08) }
                                GradientStop { position: 1.0; color: Qt.rgba(1.0, 1.0, 1.0, 0.09) }
                            }
                        }

                        Rectangle {
                            id: causticLensBand
                            anchors.fill: parent
                            radius: parent.radius
                            opacity: dockContainer.causticStrength
                            antialiasing: true

                            property real cx: Math.max(0.0, Math.min(1.0, dockContainer.localLightX / Math.max(1, width)))
                            property real p0: Math.max(0.0, cx - 0.22)
                            property real p1: Math.max(p0, cx - 0.09)
                            property real p2: Math.max(p1, Math.min(1.0, cx))
                            property real p3: Math.max(p2, Math.min(1.0, cx + 0.09))
                            property real p4: Math.max(p3, Math.min(1.0, cx + 0.22))

                            Behavior on opacity {
                                NumberAnimation {
                                    duration: root.animEnabled ? style.fadeDuration : 0
                                    easing.type: style.fadeEasing
                                }
                            }

                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: causticLensBand.p0; color: "transparent" }
                                GradientStop { position: causticLensBand.p1; color: Qt.alpha(root.themePrimary, 0.08) }
                                GradientStop { position: causticLensBand.p2; color: Qt.rgba(1.0, 1.0, 1.0, 0.11) }
                                GradientStop { position: causticLensBand.p3; color: Qt.alpha(root.themePrimary, 0.08) }
                                GradientStop { position: causticLensBand.p4; color: "transparent" }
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
                                GradientStop { position: 0.25; color: Qt.rgba(1.0, 1.0, 1.0, 0.28) }
                                GradientStop { position: 0.5; color: Qt.rgba(1.0, 1.0, 1.0, 0.42) }
                                GradientStop { position: 0.75; color: Qt.rgba(1.0, 1.0, 1.0, 0.28) }
                                GradientStop { position: 1.0; color: "transparent" }
                            }
                        }

                        Rectangle {
                            id: causticTopLine
                            anchors.top: parent.top
                            anchors.topMargin: root.themeBorderSize
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.leftMargin: parent.radius
                            anchors.rightMargin: parent.radius
                            height: 2
                            opacity: dockContainer.causticStrength
                            antialiasing: true

                            property real rawCx: (dockContainer.localLightX - dockGlassSurface.radius) / Math.max(1, width)
                            property real cx: Math.max(0.18, Math.min(0.82, rawCx))

                            Behavior on opacity {
                                NumberAnimation {
                                    duration: root.animEnabled ? style.microDuration : 0
                                    easing.type: style.fadeEasing
                                }
                            }

                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: causticTopLine.cx - 0.18; color: "transparent" }
                                GradientStop { position: causticTopLine.cx - 0.08; color: Qt.alpha(root.themePrimary, 0.42) }
                                GradientStop { position: causticTopLine.cx; color: Qt.rgba(1.0, 1.0, 1.0, 0.68) }
                                GradientStop { position: causticTopLine.cx + 0.08; color: Qt.alpha(root.themePrimary, 0.42) }
                                GradientStop { position: causticTopLine.cx + 0.18; color: "transparent" }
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

                    HoverHandler {
                        id: dockHoverHandler
                        onPointChanged: {
                            if (hovered && !dockWindow.isDraggingAny) {
                                let pos = dockContainer.mapToItem(rootContainer, point.position.x, point.position.y)
                                dockWindow.lastHoveredX = pos.x
                            }
                        }
                    }

                    MouseArea {
                        id: dockBackgroundClickArea
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton
                        z: 1
                        onDoubleClicked: (mouse) => {
                            if (mouse.button === Qt.LeftButton) {
                                dockWindow.dockPinnedOpen = !dockWindow.dockPinnedOpen
                            }
                        }
                    }

                    RowLayout {
                        id: masterDockLayout
                        anchors.centerIn: parent
                        spacing: 8
                        z: 10

                        Item {
                            id: launcherSlot

                            property real stableCenterX: dockWindow.getStableItemCenterX("launcher", 0)

                            Layout.preferredWidth: dockWindow.baseSlotWidth
                            Layout.preferredHeight: 66
                            z: launcherMouse.containsMouse ? 10 : 1

                            Item {
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: 8
                                width: 48
                                height: 48
                                scale: launcherMouse.pressed ? 0.92 : (launcherMouse.containsMouse ? 1.05 : 1.0)
                                transformOrigin: Item.Bottom

                                Behavior on scale {
                                    NumberAnimation {
                                        duration: root.animEnabled ? style.scaleDuration : 0
                                        easing.type: style.smoothEasing
                                    }
                                }

                                Rectangle {
                                    anchors.fill: parent
                                    radius: launcherMouse.containsMouse ? 15 : 13
                                    color: launcherMouse.containsMouse
                                           ? Qt.alpha(root.themePrimary, 0.22)
                                           : root.themeSurface
                                    border.width: launcherMouse.containsMouse ? 1.5 : 1
                                    border.color: launcherMouse.containsMouse
                                                  ? root.themePrimary
                                                  : Qt.rgba(1.0, 1.0, 1.0, 0.14)
                                    antialiasing: true

                                    Behavior on radius {
                                        NumberAnimation {
                                            duration: root.animEnabled ? style.microDuration : 0
                                            easing.type: style.smoothEasing
                                        }
                                    }
                                    Behavior on color {
                                        ColorAnimation {
                                            duration: root.animEnabled ? style.fadeDuration : 0
                                            easing.type: style.fadeEasing
                                        }
                                    }
                                    Behavior on border.color {
                                        ColorAnimation {
                                            duration: root.animEnabled ? style.fadeDuration : 0
                                            easing.type: style.fadeEasing
                                        }
                                    }

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: parent.radius
                                        antialiasing: true
                                        gradient: Gradient {
                                            GradientStop { position: 0.0; color: Qt.rgba(1.0, 1.0, 1.0, 0.14) }
                                            GradientStop { position: 0.45; color: "transparent" }
                                            GradientStop { position: 1.0; color: Qt.rgba(1.0, 1.0, 1.0, 0.05) }
                                        }
                                    }

                                    Grid {
                                        anchors.centerIn: parent
                                        columns: 3
                                        rows: 3
                                        spacing: 4
                                        Repeater {
                                            model: 9
                                            delegate: Rectangle {
                                                width: 5
                                                height: 5
                                                radius: 2.5
                                                color: root.themePrimary
                                                antialiasing: true
                                            }
                                        }
                                    }
                                }
                            }

                            MouseArea {
                                id: launcherMouse
                                anchors.fill: parent
                                acceptedButtons: Qt.LeftButton
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.exec("quickshell -c ~/.config/hypr/quickshell/drawer/")
                                }
                                onContainsMouseChanged: {
                                    if (containsMouse && !dockWindow.isDraggingAny) {
                                        dockWindow.activeTooltipX = launcherSlot.stableCenterX
                                        dockWindow.activeTooltipText = "App Drawer"
                                    } else if (dockWindow.activeTooltipText === "App Drawer") {
                                        dockWindow.activeTooltipText = ""
                                    }
                                }
                            }
                        }

                        Rectangle {
                            Layout.preferredWidth: 1
                            Layout.preferredHeight: 36 + (dockWindow.activeZoomIntensity * 6)
                            radius: 1
                            color: Qt.rgba(1.0, 1.0, 1.0, 0.16)
                            visible: pinnedAppsModel.count > 0 || dockWindow.unpinnedApps.length > 0
                            Layout.leftMargin: 2
                            Layout.rightMargin: 2
                            antialiasing: true
                        }

                        Item {
                            id: pinnedRowWrapper
                            Layout.preferredWidth: pinnedRowContainer.implicitWidth
                            Layout.preferredHeight: 66
                            visible: pinnedAppsModel.count > 0

                            Row {
                                id: pinnedRowContainer
                                spacing: 6
                                height: 66
                                z: 5

                                Repeater {
                                    id: visualModel
                                    model: pinnedAppsModel

                                    delegate: Item {
                                        id: delegateRoot
                                        property int visualIndex: index
                                        property bool isBeingDragged: dockWindow.isDraggingAny && dockWindow.dragSourceIndex === visualIndex

                                        property real stableCenterX: dockWindow.getStableItemCenterX("pinned", visualIndex)
                                        property real zoomFactor: dockWindow.getZoomFactorForCenter(stableCenterX)
                                        property real targetWidth: dockWindow.baseSlotWidth + (dockWindow.maxSlotZoomWidth - dockWindow.baseSlotWidth) * zoomFactor

                                        property real reorderOffsetX: {
                                            if (!dockWindow.isDraggingAny) return 0
                                            let s = dockWindow.dragSourceIndex
                                            let t = dockWindow.dragTargetIndex
                                            if (s < 0 || t < 0 || visualIndex === s) return 0
                                            let stride = dockWindow.baseSlotWidth + pinnedRowContainer.spacing
                                            if (s < t && visualIndex > s && visualIndex <= t) return -stride
                                            if (s > t && visualIndex >= t && visualIndex < s) return stride
                                            return 0
                                        }

                                        width: targetWidth
                                        height: 66
                                        z: isBeingDragged ? 60 : (zoomFactor > 0.1 ? Math.round(10 + zoomFactor * 20) : 1)

                                        transform: Translate {
                                            x: delegateRoot.reorderOffsetX
                                            Behavior on x {
                                                enabled: dockWindow.isDraggingAny
                                                NumberAnimation {
                                                    duration: root.animEnabled ? 170 : 0
                                                    easing.type: style.smoothEasing
                                                }
                                            }
                                        }

                                        Item {
                                            id: iconContainer
                                            anchors.fill: parent
                                            opacity: delegateRoot.isBeingDragged ? 0.0 : 1.0

                                            property int instanceCount: {
                                                let count = 0
                                                let target = (model.wmClass || "").toLowerCase()
                                                if (!target) return 0
                                                for (let i = 0; i < dockWindow.runningClients.length; i++) {
                                                    let c = dockWindow.runningClients[i]
                                                    if (c === target || c.includes(target) || target.includes(c)) count++
                                                }
                                                return count
                                            }

                                            property bool isAppFocused: {
                                                let target = (model.wmClass || "").toLowerCase()
                                                let foc = dockWindow.focusedClass
                                                if (!target || !foc) return false
                                                return foc === target || foc.includes(target) || target.includes(foc)
                                            }

                                            Item {
                                                id: glyphBox
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                anchors.bottom: parent.bottom
                                                anchors.bottomMargin: 9 + (delegateRoot.zoomFactor * 12)
                                                width: 48
                                                height: 48
                                                scale: itemMouse.pressed && !delegateRoot.isBeingDragged
                                                       ? 0.92
                                                       : (1.0 + delegateRoot.zoomFactor * 0.34)
                                                transformOrigin: Item.Bottom

                                                ToolButton {
                                                    anchors.centerIn: parent
                                                    visible: !model.iconName.startsWith("/")
                                                    icon.name: !model.iconName.startsWith("/") ? model.iconName : ""
                                                    icon.width: 48
                                                    icon.height: 48
                                                    icon.color: "transparent"
                                                    background: Item {}
                                                    hoverEnabled: false
                                                    down: false
                                                    padding: 0
                                                }

                                                Image {
                                                    anchors.centerIn: parent
                                                    visible: model.iconName.startsWith("/")
                                                    source: model.iconName.startsWith("/") ? "file://" + model.iconName : ""
                                                    sourceSize: Qt.size(68, 68)
                                                    width: 48
                                                    height: 48
                                                    fillMode: Image.PreserveAspectFit
                                                    smooth: true
                                                    antialiasing: true
                                                    asynchronous: true
                                                }
                                            }

                                            Row {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                anchors.bottom: parent.bottom
                                                anchors.bottomMargin: 2
                                                spacing: 3
                                                visible: iconContainer.instanceCount > 0

                                                Repeater {
                                                    model: iconContainer.isAppFocused ? 1 : Math.min(iconContainer.instanceCount, 3)
                                                    Rectangle {
                                                        property real focusAnimState: iconContainer.isAppFocused ? 1.0 : 0.0
                                                        Behavior on focusAnimState { NumberAnimation { duration: 150 } }
                                                        width: 5 + (focusAnimState * (9 + delegateRoot.zoomFactor * 4))
                                                        height: 4
                                                        radius: 2
                                                        color: root.themePrimary
                                                        antialiasing: true
                                                    }
                                                }
                                            }
                                        }

                                        MouseArea {
                                            id: itemMouse
                                            anchors.fill: parent
                                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                                            hoverEnabled: true
                                            pressAndHoldInterval: 260
                                            cursorShape: delegateRoot.isBeingDragged ? Qt.ClosedHandCursor : Qt.PointingHandCursor

                                            property bool suppressNextClick: false

                                            onPressed: (mouse) => {
                                                if (mouse.button === Qt.LeftButton) {
                                                    suppressNextClick = false
                                                }
                                            }

                                            onPressAndHold: (mouse) => {
                                                if (mouse.button === Qt.LeftButton && pinnedAppsModel.count > 1) {
                                                    suppressNextClick = true
                                                    preventStealing = true
                                                    let pt = itemMouse.mapToItem(pinnedRowWrapper, mouse.x, mouse.y)
                                                    let normOffset = Math.max(0.0, Math.min(1.0, mouse.x / Math.max(1, delegateRoot.width)))
                                                    dockWindow.dragGrabOffsetX = normOffset * dockWindow.baseSlotWidth
                                                    dockWindow.dragPointerX = pt.x
                                                    dockWindow.dragSourceIndex = delegateRoot.visualIndex
                                                    dockWindow.dragTargetIndex = delegateRoot.visualIndex
                                                    dockWindow.draggedAppData = {
                                                        name: model.name,
                                                        iconName: model.iconName,
                                                        cmd: model.cmd,
                                                        wmClass: model.wmClass,
                                                        process: model.process,
                                                        filePath: model.filePath || ""
                                                    }
                                                    dockWindow.isDraggingAny = true
                                                    dockWindow.activeTooltipText = ""
                                                }
                                            }

                                            onPositionChanged: (mouse) => {
                                                if (dockWindow.isDraggingAny && dockWindow.dragSourceIndex === delegateRoot.visualIndex) {
                                                    let pt = itemMouse.mapToItem(pinnedRowWrapper, mouse.x, mouse.y)
                                                    dockWindow.dragPointerX = pt.x
                                                    let count = pinnedAppsModel.count
                                                    if (count > 1) {
                                                        let visualCenterX = pt.x - dockWindow.dragGrabOffsetX + (dockWindow.baseSlotWidth / 2)
                                                        let step = (pinnedRowContainer.width + pinnedRowContainer.spacing) / count
                                                        let idx = Math.floor(visualCenterX / step)
                                                        dockWindow.dragTargetIndex = Math.max(0, Math.min(count - 1, idx))
                                                    }
                                                    let dockPt = itemMouse.mapToItem(rootContainer, mouse.x, mouse.y)
                                                    dockWindow.lastHoveredX = dockPt.x
                                                }
                                            }

                                            onReleased: (mouse) => {
                                                if (dockWindow.isDraggingAny && dockWindow.dragSourceIndex === delegateRoot.visualIndex) {
                                                    dockWindow.finishDrag(true)
                                                    preventStealing = false
                                                }
                                            }

                                            onCanceled: {
                                                if (dockWindow.isDraggingAny && dockWindow.dragSourceIndex === delegateRoot.visualIndex) {
                                                    dockWindow.finishDrag(false)
                                                }
                                                preventStealing = false
                                                suppressNextClick = false
                                            }

                                            onClicked: (mouse) => {
                                                if (suppressNextClick) {
                                                    suppressNextClick = false
                                                    return
                                                }
                                                if (mouse.button === Qt.LeftButton && !dockWindow.isDraggingAny) {
                                                    dockWindow.launchApp({
                                                        name: model.name,
                                                        iconName: model.iconName,
                                                        cmd: model.cmd,
                                                        wmClass: model.wmClass,
                                                        process: model.process,
                                                        filePath: model.filePath || ""
                                                    })
                                                }
                                            }

                                            onDoubleClicked: (mouse) => {
                                                if (mouse.button === Qt.RightButton && !dockWindow.isDraggingAny) {
                                                    root.togglePinApp({
                                                        name: model.name,
                                                        iconName: model.iconName,
                                                        cmd: model.cmd,
                                                        wmClass: model.wmClass,
                                                        process: model.process,
                                                        filePath: model.filePath || ""
                                                    })
                                                }
                                            }

                                            onContainsMouseChanged: {
                                                if (containsMouse && !dockWindow.isDraggingAny) {
                                                    dockWindow.activeTooltipX = delegateRoot.stableCenterX
                                                    dockWindow.activeTooltipText = model.name
                                                } else if (dockWindow.activeTooltipText === model.name) {
                                                    dockWindow.activeTooltipText = ""
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            Item {
                                id: dragProxyItem
                                visible: dockWindow.isDraggingAny && dockWindow.draggedAppData !== null
                                width: dockWindow.baseSlotWidth
                                height: 66
                                z: 100
                                x: Math.max(-14, Math.min(pinnedRowWrapper.width - width + 14, dockWindow.dragPointerX - dockWindow.dragGrabOffsetX))
                                y: 0

                                property string proxyIcon: (dockWindow.draggedAppData && dockWindow.draggedAppData.iconName) ? dockWindow.draggedAppData.iconName : ""

                                Item {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    anchors.bottom: parent.bottom
                                    anchors.bottomMargin: 13
                                    width: 48
                                    height: 48
                                    scale: 1.12
                                    transformOrigin: Item.Bottom

                                    ToolButton {
                                        anchors.centerIn: parent
                                        visible: dragProxyItem.proxyIcon !== "" && !dragProxyItem.proxyIcon.startsWith("/")
                                        icon.name: (dragProxyItem.proxyIcon !== "" && !dragProxyItem.proxyIcon.startsWith("/")) ? dragProxyItem.proxyIcon : ""
                                        icon.width: 48
                                        icon.height: 48
                                        icon.color: "transparent"
                                        background: Item {}
                                        hoverEnabled: false
                                        down: false
                                        padding: 0
                                    }

                                    Image {
                                        anchors.centerIn: parent
                                        visible: dragProxyItem.proxyIcon.startsWith("/")
                                        source: dragProxyItem.proxyIcon.startsWith("/") ? "file://" + dragProxyItem.proxyIcon : ""
                                        sourceSize: Qt.size(68, 68)
                                        width: 48
                                        height: 48
                                        fillMode: Image.PreserveAspectFit
                                        smooth: true
                                        antialiasing: true
                                        asynchronous: true
                                    }
                                }
                            }
                        }

                        Rectangle {
                            Layout.preferredWidth: 1
                            Layout.preferredHeight: 36 + (dockWindow.activeZoomIntensity * 6)
                            radius: 1
                            color: Qt.rgba(1.0, 1.0, 1.0, 0.16)
                            visible: dockWindow.unpinnedApps.length > 0 && pinnedAppsModel.count > 0
                            Layout.leftMargin: 2
                            Layout.rightMargin: 2
                            antialiasing: true
                        }

                        Row {
                            id: unpinnedRowContainer
                            spacing: 6
                            visible: dockWindow.unpinnedApps.length > 0

                            Repeater {
                                model: dockWindow.unpinnedApps

                                delegate: Item {
                                    id: unpinnedDelegate
                                    property real stableCenterX: dockWindow.getStableItemCenterX("unpinned", index)
                                    property real zoomFactor: dockWindow.getZoomFactorForCenter(stableCenterX)
                                    property real targetWidth: dockWindow.baseSlotWidth + (dockWindow.maxSlotZoomWidth - dockWindow.baseSlotWidth) * zoomFactor

                                    width: targetWidth
                                    height: 66
                                    z: zoomFactor > 0.1 ? Math.round(10 + zoomFactor * 20) : 1

                                    property bool isAppFocused: {
                                        let target = (modelData.wmClass || "").toLowerCase()
                                        let foc = dockWindow.focusedClass
                                        if (!target || !foc) return false
                                        return foc === target || foc.includes(target) || target.includes(foc)
                                    }

                                    Item {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        anchors.bottom: parent.bottom
                                        anchors.bottomMargin: 9 + (unpinnedDelegate.zoomFactor * 12)
                                        width: 48
                                        height: 48
                                        scale: unpinnedMouse.pressed ? 0.92 : (1.0 + unpinnedDelegate.zoomFactor * 0.34)
                                        transformOrigin: Item.Bottom

                                        ToolButton {
                                            anchors.centerIn: parent
                                            visible: !modelData.iconName.startsWith("/")
                                            icon.name: !modelData.iconName.startsWith("/") ? modelData.iconName : ""
                                            icon.width: 48
                                            icon.height: 48
                                            icon.color: "transparent"
                                            background: Item {}
                                            hoverEnabled: false
                                            down: false
                                            padding: 0
                                        }

                                        Image {
                                            anchors.centerIn: parent
                                            visible: modelData.iconName.startsWith("/")
                                            source: modelData.iconName.startsWith("/") ? "file://" + modelData.iconName : ""
                                            sourceSize: Qt.size(68, 68)
                                            width: 48
                                            height: 48
                                            fillMode: Image.PreserveAspectFit
                                            smooth: true
                                            antialiasing: true
                                            asynchronous: true
                                        }
                                    }

                                    Rectangle {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        anchors.bottom: parent.bottom
                                        anchors.bottomMargin: 2
                                        property real focusAnimState: unpinnedDelegate.isAppFocused ? 1.0 : 0.0
                                        Behavior on focusAnimState { NumberAnimation { duration: 150 } }
                                        width: 5 + (focusAnimState * (9 + unpinnedDelegate.zoomFactor * 4))
                                        height: 4
                                        radius: 2
                                        color: root.themePrimary
                                        antialiasing: true
                                    }

                                    MouseArea {
                                        id: unpinnedMouse
                                        anchors.fill: parent
                                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor

                                        onClicked: (mouse) => {
                                            if (mouse.button === Qt.LeftButton && !dockWindow.isDraggingAny) {
                                                dockWindow.launchApp({
                                                    name: modelData.name,
                                                    iconName: modelData.iconName,
                                                    cmd: modelData.cmd,
                                                    wmClass: modelData.wmClass,
                                                    process: modelData.process,
                                                    filePath: modelData.filePath || ""
                                                })
                                            }
                                        }

                                        onDoubleClicked: (mouse) => {
                                            if (mouse.button === Qt.RightButton && !dockWindow.isDraggingAny) {
                                                root.togglePinApp({
                                                    name: modelData.name,
                                                    iconName: modelData.iconName,
                                                    cmd: modelData.cmd,
                                                    wmClass: modelData.wmClass,
                                                    process: modelData.process,
                                                    filePath: modelData.filePath || ""
                                                })
                                            }
                                        }

                                        onContainsMouseChanged: {
                                            if (containsMouse && !dockWindow.isDraggingAny) {
                                                dockWindow.activeTooltipX = unpinnedDelegate.stableCenterX
                                                dockWindow.activeTooltipText = modelData.name
                                            } else if (dockWindow.activeTooltipText === modelData.name) {
                                                dockWindow.activeTooltipText = ""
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
}