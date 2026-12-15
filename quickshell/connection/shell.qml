import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Hyprland
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Scope {
    id: root

    property string fontFamily: "Adwaita Sans"
    property string iconFontFamily: "Symbols Nerd Font, FiraCode Nerd Font, JetBrainsMono Nerd Font, sans-serif"

    property bool animEnabled: true
    property int animDuration: 220
    property bool isClosing: false

    QtObject {
        id: animStyle
        property int base: root.animDuration >= 0 ? Math.min(root.animDuration, 260) : 220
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

    property string expandedSsid: ""
    property string connectingSsid: ""
    property string errorSsid: ""
    property string connectErrorMsg: ""

    property bool wifiEnabled: true
    property bool ethConnected: false
    property bool ethConnecting: false
    property string ethState: "unavailable"
    property string ethDev: ""
    readonly property bool ethAvailable: root.ethDev !== "" && root.ethState !== "unavailable"
    property bool isScanning: false
    property bool listTransitionsEnabled: false

    property int stateGeneration: 0
    property int fetchRequestId: 0
    property int connectRequestId: 0

    property string targetMonitorName: ""
    property bool monitorResolvedFromHyprland: false

    function mixColor(c1, c2, ratio, alphaVal) {
        let col1 = Qt.color(c1)
        let col2 = Qt.color(c2)
        let r = col1.r * (1 - ratio) + col2.r * ratio
        let g = col1.g * (1 - ratio) + col2.g * ratio
        let b = col1.b * (1 - ratio) + col2.b * ratio
        return Qt.rgba(r, g, b, alphaVal)
    }

    function quitApp() {
        if (root.isClosing) return
        root.isClosing = true
        Qt.quit()
    }

    Shortcut {
        sequence: "Escape"
        context: Qt.ApplicationShortcut
        onActivated: root.quitApp()
    }

    function readTextSync(path) {
        var xhr = new XMLHttpRequest()
        xhr.open("GET", "file://" + path, false)
        try {
            xhr.send()
            if (xhr.status === 200 || xhr.status === 0) {
                return xhr.responseText
            }
        } catch (e) {}
        return ""
    }

    function applyColorConfig(content) {
        try {
            let match = content.match(/active_border\s*=\s*"rgb\(([a-fA-F0-9]{6})\)"/) || content.match(/active_border\s*=\s*"#([a-fA-F0-9]{6})"/)
            if (match && match[1]) {
                let hex = "#" + match[1]
                root.themeBorder = hex
                root.themePrimary = hex
            }
        } catch (e) {}
    }

    function applyGeneralConfig(content) {
        try {
            let rMatch = content.match(/rounding\s*=\s*(\d+)/)
            if (rMatch && rMatch[1]) root.themeRounding = parseInt(rMatch[1])

            let bMatch = content.match(/border_size\s*=\s*(\d+)/)
            if (bMatch && bMatch[1]) root.themeBorderSize = Math.max(2, parseInt(bMatch[1]))
        } catch (e) {}
    }

    function applyAnimConfig(content) {
        try {
            let enabledMatch = content.match(/animations\s*=\s*\{[\s\S]*?enabled\s*=\s*(true|false)/) || content.match(/enabled\s*=\s*(true|false)/)
            if (enabledMatch && enabledMatch[1]) root.animEnabled = (enabledMatch[1] === "true")

            let speedMatch = content.match(/speed\s*=\s*([\d.]+)/)
            if (speedMatch && speedMatch[1]) root.animDuration = Math.round(parseFloat(speedMatch[1]) * 100)
        } catch (e) {}
    }

    function loadCacheSync(path) {
        try {
            let raw = root.readTextSync(path)
            if (raw.trim() === "") return
            let data = JSON.parse(raw)
            root.wifiEnabled = data.wifi_enabled === true
            root.ethConnected = data.eth_connected === true
            root.ethConnecting = data.eth_connecting === true
            if (data.eth_state) root.ethState = String(data.eth_state)
            if (data.eth_dev) root.ethDev = String(data.eth_dev)
            if (root.wifiEnabled && Array.isArray(data.networks)) {
                root.syncWifiModel(data.networks)
            }
        } catch (e) {}
    }

    function updateTargetMonitor() {
        if (root.monitorResolvedFromHyprland) return
        if (Hyprland.focusedMonitor && Hyprland.focusedMonitor.name) {
            root.targetMonitorName = Hyprland.focusedMonitor.name
            root.monitorResolvedFromHyprland = true
            fallbackMonitorTimer.stop()
        }
    }

    Timer {
        id: fallbackMonitorTimer
        interval: 120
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
        onLoaded: root.applyColorConfig(text())
    }

    FileView {
        id: generalConfigFile
        path: Quickshell.env("HOME") + "/.config/hypr/configs/general.lua"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.applyGeneralConfig(text())
    }

    FileView {
        id: animConfigFile
        path: Quickshell.env("HOME") + "/.config/hypr/configs/animations.lua"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.applyAnimConfig(text())
    }

    Component.onCompleted: {
        let home = Quickshell.env("HOME")

        root.applyColorConfig(root.readTextSync(home + "/.config/hypr/configs/colors.lua"))
        root.applyGeneralConfig(root.readTextSync(home + "/.config/hypr/configs/general.lua"))
        root.applyAnimConfig(root.readTextSync(home + "/.config/hypr/configs/animations.lua"))
        root.loadCacheSync(home + "/.cache/qs_network_cache.json")

        root.updateTargetMonitor()
        if (!root.monitorResolvedFromHyprland) {
            fallbackMonitorTimer.start()
        }

        fetchNetworkStatus(false)
    }

    property int procIndex: 0
    Process { id: execProc0 }
    Process { id: execProc1 }
    Process { id: execProc2 }
    Process { id: execProc3 }

    function execArgs(args) {
        let pool = [execProc0, execProc1, execProc2, execProc3]
        let p = pool[root.procIndex]
        root.procIndex = (root.procIndex + 1) % pool.length
        p.running = false
        p.command = ["bash", "-c", "(\"$@\") >/dev/null 2>&1 & disown", "_"].concat(args)
        p.running = true
    }

    ListModel { id: wifiModel }

    function syncWifiModel(networks) {
        let validSsids = {}
        for (let i = 0; i < networks.length; i++) {
            validSsids[String(networks[i].ssid || "")] = true
        }

        for (let i = wifiModel.count - 1; i >= 0; i--) {
            if (!validSsids[wifiModel.get(i).ssid]) {
                wifiModel.remove(i)
            }
        }

        for (let i = 0; i < networks.length; i++) {
            let item = networks[i]
            let ssid = String(item.ssid || "")
            let signal = Number(item.signal || 0)
            let security = String(item.security || "Open")
            let inUse = Boolean(item.in_use)
            let saved = Boolean(item.saved)
            let savedUuid = String(item.saved_uuid || "")
            let bssid = String(item.bssid || "")

            let existingIdx = -1
            for (let j = i; j < wifiModel.count; j++) {
                if (wifiModel.get(j).ssid === ssid) {
                    existingIdx = j
                    break
                }
            }

            if (existingIdx === -1) {
                wifiModel.insert(i, {
                    "ssid": ssid,
                    "signal": signal,
                    "security": security,
                    "in_use": inUse,
                    "saved": saved,
                    "saved_uuid": savedUuid,
                    "bssid": bssid
                })
            } else {
                if (existingIdx !== i) {
                    wifiModel.move(existingIdx, i, 1)
                }
                let row = wifiModel.get(i)
                if (row.signal !== signal) wifiModel.setProperty(i, "signal", signal)
                if (row.security !== security) wifiModel.setProperty(i, "security", security)
                if (row.in_use !== inUse) wifiModel.setProperty(i, "in_use", inUse)
                if (row.saved !== saved) wifiModel.setProperty(i, "saved", saved)
                if (row.saved_uuid !== savedUuid) wifiModel.setProperty(i, "saved_uuid", savedUuid)
                if (row.bssid !== bssid) wifiModel.setProperty(i, "bssid", bssid)
            }
        }
    }

    Process {
        id: netFetcher
        stdout: StdioCollector {
            onStreamFinished: {
                let raw = text.trim()
                if (raw === "") return
                try {
                    let data = JSON.parse(raw)
                    if (Number(data.fetch_id) !== root.fetchRequestId) return
                    root.isScanning = false
                    if (Number(data.gen) !== root.stateGeneration) return

                    root.wifiEnabled = Boolean(data.wifi_enabled)
                    root.ethConnected = Boolean(data.eth_connected)
                    root.ethConnecting = Boolean(data.eth_connecting)
                    root.ethState = String(data.eth_state || "unavailable")
                    root.ethDev = String(data.eth_dev || "")

                    if (root.wifiEnabled && Array.isArray(data.networks)) {
                        root.syncWifiModel(data.networks)
                    } else {
                        wifiModel.clear()
                    }
                    root.listTransitionsEnabled = true
                } catch (e) {
                    root.isScanning = false
                }
            }
        }
    }

    function fetchNetworkStatus(forceRescan) {
        root.fetchRequestId += 1
        let reqId = root.fetchRequestId
        let gen = root.stateGeneration
        root.isScanning = true
        netFetcher.running = false
        let rescanFlag = forceRescan ? "yes" : "auto"
        let cmdTimeout = forceRescan ? 10 : 5
        let pyScript = `import subprocess, json, os

def split_nmcli(line):
    fields = []
    buf = []
    i = 0
    n = len(line)
    bs = chr(92)
    while i < n:
        ch = line[i]
        if ch == bs and i + 1 < n:
            buf.append(line[i + 1])
            i += 2
        elif ch == ":":
            fields.append("".join(buf))
            buf = []
            i += 1
        else:
            buf.append(ch)
            i += 1
    fields.append("".join(buf))
    return fields

def get_net():
    fetch_id = int(os.environ.get("QS_FETCH_ID", "0"))
    gen = int(os.environ.get("QS_GEN", "0"))
    rescan_flag = os.environ.get("QS_RESCAN", "auto")
    cmd_timeout = int(os.environ.get("QS_TIMEOUT", "5"))

    wifi_on = False
    eth_conn = False
    eth_connecting = False
    eth_state = "unavailable"
    eth_dev = ""
    networks = []
    saved_map = {}

    try:
        r = subprocess.check_output(["nmcli", "radio", "wifi"], text=True, timeout=3).strip()
        wifi_on = (r == "enabled")
    except Exception:
        pass

    try:
        c_out = subprocess.check_output(["nmcli", "-t", "-f", "UUID,TYPE", "connection", "show"], text=True, errors="ignore", timeout=3)
        wifi_uuids = []
        for line in c_out.splitlines():
            if not line:
                continue
            parts = split_nmcli(line)
            if len(parts) >= 2 and ("wireless" in parts[1] or "802-11-wireless" in parts[1]):
                wifi_uuids.append(parts[0])
        if wifi_uuids:
            det = subprocess.check_output(["nmcli", "-t", "-f", "connection.uuid,802-11-wireless.ssid", "connection", "show"] + wifi_uuids, text=True, errors="ignore", timeout=4)
            cur_uuid = ""
            for line in det.splitlines():
                if line.startswith("connection.uuid:"):
                    cur_uuid = line.split(":", 1)[1].strip()
                elif line.startswith("802-11-wireless.ssid:"):
                    s_val = line.split(":", 1)[1]
                    if cur_uuid and s_val and s_val not in saved_map:
                        saved_map[s_val] = cur_uuid
    except Exception:
        pass

    try:
        devs = subprocess.check_output(["nmcli", "-t", "-f", "DEVICE,TYPE,STATE", "dev"], text=True, timeout=3)
        priority = {"connected": 4, "connecting": 3, "disconnected": 2, "unavailable": 1}
        best_score = 0
        for d in devs.splitlines():
            if not d:
                continue
            parts = split_nmcli(d)
            if len(parts) >= 3 and parts[1] == "ethernet":
                dev_name = parts[0]
                st = parts[2].lower()
                if "(" in st:
                    st = st.split("(", 1)[0].strip()
                score = priority.get(st, 1)
                if score > best_score:
                    best_score = score
                    eth_dev = dev_name
                    eth_state = st
                    eth_conn = (st == "connected")
                    eth_connecting = (st == "connecting")
    except Exception:
        pass

    if wifi_on:
        try:
            ap_out = subprocess.check_output(["nmcli", "-t", "-f", "IN-USE,SSID,SIGNAL,SECURITY,BSSID", "dev", "wifi", "list", "--rescan", rescan_flag], text=True, errors="ignore", timeout=cmd_timeout)
            seen = {}
            for line in ap_out.splitlines():
                if not line:
                    continue
                parts = split_nmcli(line)
                if len(parts) >= 5:
                    in_use = (parts[0].strip() == "*")
                    ssid = parts[1].strip()
                    if not ssid:
                        continue
                    signal = int(parts[2]) if parts[2].strip().isdigit() else 0
                    sec = parts[3].strip()
                    bssid = parts[4].strip()
                    entry = {
                        "ssid": ssid,
                        "signal": signal,
                        "security": sec if (sec and sec != "--") else "Open",
                        "in_use": in_use,
                        "saved": ssid in saved_map,
                        "saved_uuid": saved_map.get(ssid, ""),
                        "bssid": bssid
                    }
                    if ssid not in seen or in_use or (not seen[ssid]["in_use"] and signal > seen[ssid]["signal"]):
                        seen[ssid] = entry
            networks = list(seen.values())
            networks.sort(key=lambda x: (not x["in_use"], not x["saved"], -x["signal"], x["ssid"].lower()))
        except Exception:
            pass

    res = {
        "fetch_id": fetch_id,
        "gen": gen,
        "wifi_enabled": wifi_on,
        "eth_connected": eth_conn,
        "eth_connecting": eth_connecting,
        "eth_state": eth_state,
        "eth_dev": eth_dev,
        "networks": networks
    }

    try:
        cache_dir = os.path.expanduser("~/.cache")
        os.makedirs(cache_dir, exist_ok=True)
        with open(os.path.join(cache_dir, "qs_network_cache.json"), "w") as f:
            json.dump(res, f)
    except Exception:
        pass

    return res

print(json.dumps(get_net()))
`
        netFetcher.environment = {
            QS_FETCH_ID: String(reqId),
            QS_GEN: String(gen),
            QS_RESCAN: rescanFlag,
            QS_TIMEOUT: String(cmdTimeout)
        }
        netFetcher.command = ["python3", "-c", pyScript]
        netFetcher.running = true
    }

    Process {
        id: wifiConnectProcess
        stdout: StdioCollector {
            onStreamFinished: {
                let raw = text.trim()
                if (raw === "") return
                try {
                    let res = JSON.parse(raw)
                    if (Number(res.req_id) !== root.connectRequestId) return

                    if (res.ok) {
                        root.connectErrorMsg = ""
                        root.errorSsid = ""
                        root.connectingSsid = ""
                        root.expandedSsid = ""
                        root.stateGeneration += 1
                        root.fetchNetworkStatus(false)
                    } else {
                        root.connectingSsid = ""
                        root.errorSsid = String(res.ssid || "")
                        root.expandedSsid = String(res.ssid || "")
                        root.connectErrorMsg = String(res.error || "Connection failed")
                    }
                } catch (e) {}
            }
        }
    }

    function connectWifi(ssid, password, savedUuid, bssid, isProtected) {
        if (!ssid) return
        let pw = password ? String(password) : ""
        let uuidStr = savedUuid ? String(savedUuid) : ""

        if (isProtected && pw.length === 0 && uuidStr.length === 0) {
            root.errorSsid = ssid
            root.expandedSsid = ssid
            root.connectErrorMsg = "Password is required"
            return
        }

        root.connectRequestId += 1
        let reqId = root.connectRequestId
        root.connectingSsid = ssid
        root.connectErrorMsg = ""
        root.errorSsid = ""

        wifiConnectProcess.running = false

        let pyConnect = `import json, os, subprocess, uuid

req_id = int(os.environ.get("QS_REQ_ID", "0"))
ssid = os.environ.get("QS_SSID", "")
bssid = os.environ.get("QS_BSSID", "")
password = os.environ.get("QS_PASS", "")
saved_uuid = os.environ.get("QS_UUID", "")
is_protected = os.environ.get("QS_PROTECTED", "0") == "1"

reserved = {"password", "wep-key-type", "ifname", "bssid", "name", "private", "hidden"}

def split_nmcli(line):
    fields = []
    buf = []
    i = 0
    n = len(line)
    bs = chr(92)
    while i < n:
        ch = line[i]
        if ch == bs and i + 1 < n:
            buf.append(line[i + 1])
            i += 2
        elif ch == ":":
            fields.append("".join(buf))
            buf = []
            i += 1
        else:
            buf.append(ch)
            i += 1
    fields.append("".join(buf))
    return fields

def find_uuid_by_name(name):
    try:
        out = subprocess.check_output(["nmcli", "-t", "-f", "UUID,NAME", "connection", "show"], text=True, errors="ignore", timeout=5)
        for line in out.splitlines():
            parts = split_nmcli(line)
            if len(parts) >= 2 and parts[1] == name:
                return parts[0]
    except Exception:
        pass
    return ""

def clean_err(stderr_text, stdout_text):
    lines = []
    for raw in (stderr_text + chr(10) + stdout_text).splitlines():
        s = raw.strip()
        if not s:
            continue
        low = s.lower()
        if low.startswith("password (") or low.startswith("warning:"):
            continue
        if low.startswith("error:"):
            s = s[6:].strip()
        prefix = "failed to add/activate connection:"
        if s.lower().startswith(prefix):
            s = s[len(prefix):].strip()
        if s:
            lines.append(s)
    return lines[0] if lines else "Connection failed"

result = {"req_id": req_id, "ssid": ssid, "ok": False, "error": ""}

try:
    use_bssid = bool(bssid) and (ssid.startswith("-") or ssid.lower() in reserved)
    target = bssid if use_bssid else ssid

    if password:
        tmp_name = "qs-wifi-" + uuid.uuid4().hex[:8]
        cmd = ["nmcli", "--colors", "no", "--wait", "20", "--ask", "device", "wifi", "connect", target, "name", tmp_name]
        try:
            proc = subprocess.run(cmd, input=password + chr(10), capture_output=True, text=True, timeout=25)
        except subprocess.TimeoutExpired:
            subprocess.run(["nmcli", "connection", "delete", "id", tmp_name], capture_output=True, timeout=5)
            result["error"] = "Connection timed out"
            print(json.dumps(result))
            raise SystemExit(0)

        if proc.returncode == 0:
            new_uuid = find_uuid_by_name(tmp_name)
            if new_uuid:
                if use_bssid:
                    subprocess.run(["nmcli", "connection", "modify", "uuid", new_uuid, "802-11-wireless.bssid", ""], capture_output=True, timeout=5)
                if saved_uuid and saved_uuid != new_uuid:
                    subprocess.run(["nmcli", "connection", "delete", "uuid", saved_uuid], capture_output=True, timeout=5)
                subprocess.run(["nmcli", "connection", "modify", "uuid", new_uuid, "connection.id", ssid], capture_output=True, timeout=5)
            result["ok"] = True
        else:
            subprocess.run(["nmcli", "connection", "delete", "id", tmp_name], capture_output=True, timeout=5)
            result["error"] = clean_err(proc.stderr or "", proc.stdout or "")
    elif saved_uuid:
        try:
            proc = subprocess.run(["nmcli", "--colors", "no", "--wait", "20", "connection", "up", "uuid", saved_uuid], capture_output=True, text=True, timeout=25)
        except subprocess.TimeoutExpired:
            result["error"] = "Connection timed out"
            print(json.dumps(result))
            raise SystemExit(0)

        if proc.returncode == 0:
            result["ok"] = True
        else:
            result["error"] = clean_err(proc.stderr or "", proc.stdout or "")
    elif not is_protected:
        tmp_name = "qs-wifi-" + uuid.uuid4().hex[:8]
        cmd = ["nmcli", "--colors", "no", "--wait", "20", "device", "wifi", "connect", target, "name", tmp_name]
        try:
            proc = subprocess.run(cmd, capture_output=True, text=True, timeout=25)
        except subprocess.TimeoutExpired:
            subprocess.run(["nmcli", "connection", "delete", "id", tmp_name], capture_output=True, timeout=5)
            result["error"] = "Connection timed out"
            print(json.dumps(result))
            raise SystemExit(0)

        if proc.returncode == 0:
            new_uuid = find_uuid_by_name(tmp_name)
            if new_uuid:
                if use_bssid:
                    subprocess.run(["nmcli", "connection", "modify", "uuid", new_uuid, "802-11-wireless.bssid", ""], capture_output=True, timeout=5)
                subprocess.run(["nmcli", "connection", "modify", "uuid", new_uuid, "connection.id", ssid], capture_output=True, timeout=5)
            result["ok"] = True
        else:
            subprocess.run(["nmcli", "connection", "delete", "id", tmp_name], capture_output=True, timeout=5)
            result["error"] = clean_err(proc.stderr or "", proc.stdout or "")
    else:
        result["error"] = "Password is required"
except SystemExit:
    raise
except Exception as exc:
    result["error"] = str(exc) or "Connection failed"

print(json.dumps(result))
`
        wifiConnectProcess.environment = {
            QS_REQ_ID: String(reqId),
            QS_SSID: ssid,
            QS_BSSID: bssid ? String(bssid) : "",
            QS_PASS: pw,
            QS_UUID: uuidStr,
            QS_PROTECTED: isProtected ? "1" : "0"
        }
        wifiConnectProcess.command = ["python3", "-c", pyConnect]
        wifiConnectProcess.running = true
    }

    function disconnectWifi() {
        root.stateGeneration += 1
        root.expandedSsid = ""
        for (let i = 0; i < wifiModel.count; i++) {
            if (wifiModel.get(i).in_use) {
                wifiModel.setProperty(i, "in_use", false)
            }
        }
        let pyDisc = `import subprocess
def split_nmcli(line):
    fields, buf, i, n, bs = [], [], 0, len(line), chr(92)
    while i < n:
        ch = line[i]
        if ch == bs and i + 1 < n:
            buf.append(line[i + 1]); i += 2
        elif ch == ":":
            fields.append("".join(buf)); buf = []; i += 1
        else:
            buf.append(ch); i += 1
    fields.append("".join(buf))
    return fields
try:
    out = subprocess.check_output(["nmcli", "-t", "-f", "DEVICE,TYPE,STATE", "dev"], text=True, timeout=3)
    for line in out.splitlines():
        parts = split_nmcli(line)
        if len(parts) >= 3 and parts[1] == "wifi":
            st = parts[2].lower().split("(", 1)[0].strip()
            if st in ("connected", "connecting"):
                subprocess.run(["nmcli", "device", "disconnect", parts[0]], timeout=5)
except Exception:
    pass
`
        root.execArgs(["python3", "-c", pyDisc])
        refreshTimer.restart()
    }

    function forgetWifi(ssid, savedUuid) {
        if (!ssid && !savedUuid) return
        root.stateGeneration += 1
        root.expandedSsid = ""
        root.errorSsid = ""
        root.connectErrorMsg = ""

        for (let i = 0; i < wifiModel.count; i++) {
            if (wifiModel.get(i).ssid === ssid) {
                wifiModel.setProperty(i, "saved", false)
                wifiModel.setProperty(i, "saved_uuid", "")
                wifiModel.setProperty(i, "in_use", false)
                break
            }
        }

        let pyForget = `import subprocess, sys
target_ssid = sys.argv[1]
target_uuid = sys.argv[2]
def split_nmcli(line):
    fields, buf, i, n, bs = [], [], 0, len(line), chr(92)
    while i < n:
        ch = line[i]
        if ch == bs and i + 1 < n:
            buf.append(line[i + 1]); i += 2
        elif ch == ":":
            fields.append("".join(buf)); buf = []; i += 1
        else:
            buf.append(ch); i += 1
    fields.append("".join(buf))
    return fields
to_delete = set()
if target_uuid:
    to_delete.add(target_uuid)
try:
    c_out = subprocess.check_output(["nmcli", "-t", "-f", "UUID,TYPE", "connection", "show"], text=True, errors="ignore", timeout=3)
    wifi_uuids = [split_nmcli(l)[0] for l in c_out.splitlines() if l and len(split_nmcli(l)) >= 2 and ("wireless" in split_nmcli(l)[1] or "802-11-wireless" in split_nmcli(l)[1])]
    if wifi_uuids and target_ssid:
        det = subprocess.check_output(["nmcli", "-t", "-f", "connection.uuid,802-11-wireless.ssid", "connection", "show"] + wifi_uuids, text=True, errors="ignore", timeout=4)
        cur_uuid = ""
        for line in det.splitlines():
            if line.startswith("connection.uuid:"):
                cur_uuid = line.split(":", 1)[1].strip()
            elif line.startswith("802-11-wireless.ssid:"):
                if cur_uuid and line.split(":", 1)[1] == target_ssid:
                    to_delete.add(cur_uuid)
except Exception:
    pass
for u in to_delete:
    subprocess.run(["nmcli", "connection", "delete", "uuid", u], timeout=5)
`
        root.execArgs(["python3", "-c", pyForget, ssid ? String(ssid) : "", savedUuid ? String(savedUuid) : ""])
        refreshTimer.restart()
    }

    function toggleWifi() {
        root.stateGeneration += 1
        wifiEnableRescanTimer.stop()
        refreshTimer.stop()

        if (root.wifiEnabled) {
            root.wifiEnabled = false
            root.expandedSsid = ""
            root.errorSsid = ""
            root.connectErrorMsg = ""
            wifiModel.clear()
            root.execArgs(["nmcli", "radio", "wifi", "off"])
            refreshTimer.restart()
        } else {
            root.wifiEnabled = true
            root.isScanning = true
            root.execArgs(["nmcli", "radio", "wifi", "on"])
            wifiEnableRescanTimer.restart()
        }
    }

    function toggleEthernet() {
        if (!root.ethAvailable || root.ethConnecting) return

        root.stateGeneration += 1
        let dev = root.ethDev

        if (root.ethConnected) {
            root.ethConnected = false
            root.ethConnecting = false
            root.ethState = "disconnected"
            root.execArgs(["nmcli", "device", "disconnect", dev])
        } else {
            root.ethConnecting = true
            root.ethState = "connecting"
            let pyEthUp = `import subprocess, sys
dev = sys.argv[1]
subprocess.run(["nmcli", "device", "set", dev, "managed", "yes"], timeout=4)
subprocess.run(["nmcli", "device", "connect", dev], timeout=10)
`
            root.execArgs(["python3", "-c", pyEthUp, dev])
        }
        refreshTimer.restart()
    }

    function getSignalIcon(signal) {
        if (signal >= 75) return "󰤨"
        if (signal >= 50) return "󰤥"
        if (signal >= 25) return "󰤢"
        return "󰤟"
    }

    function getEthSubtitle() {
        if (root.ethConnected) return root.ethDev ? root.ethDev : "Connected"
        if (root.ethConnecting) return "Connecting..."
        if (root.ethState === "disconnected") return "Disconnected"
        return "Unplugged"
    }

    Timer {
        id: refreshTimer
        interval: 1200
        running: false
        repeat: false
        onTriggered: root.fetchNetworkStatus(false)
    }

    Timer {
        id: wifiEnableRescanTimer
        interval: 2600
        running: false
        repeat: false
        onTriggered: {
            if (root.wifiEnabled) {
                root.fetchNetworkStatus(true)
            }
        }
    }

    Timer {
        interval: 7000
        running: !root.isClosing && root.expandedSsid === "" && root.connectingSsid === "" && !root.isScanning
        repeat: true
        onTriggered: root.fetchNetworkStatus(false)
    }

    Variants {
        model: Quickshell.screens

        delegate: PanelWindow {
            id: win
            required property var modelData
            screen: modelData

            property bool isTargetMonitor: modelData && modelData.name === root.targetMonitorName
            visible: modelData !== null && root.targetMonitorName !== "" && isTargetMonitor && !root.isClosing

            property int animPad: 12
            property int cardWidth: 450
            property int cardHeight: screen ? Math.max(300, Math.min(650, screen.height - 40)) : 650

            function startEntrance() {
                container.forceActiveFocus()
                if (root.animEnabled) {
                    container.shown = false
                    container.settled = false
                    enterTriggerTimer.restart()
                    settleTimer.restart()
                } else {
                    enterTriggerTimer.stop()
                    settleTimer.stop()
                    container.shown = true
                    container.settled = true
                }
            }

            onVisibleChanged: {
                if (visible && isTargetMonitor) {
                    startEntrance()
                } else {
                    enterTriggerTimer.stop()
                    settleTimer.stop()
                    container.shown = false
                    container.settled = false
                }
            }

            WlrLayershell.namespace: "qs-network-center"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: (visible && isTargetMonitor && !root.isClosing) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            exclusiveZone: -1

            anchors {
                top: true
                left: true
            }

            margins {
                top: screen ? Math.max(0, Math.round((screen.height - cardHeight) / 2)) : 0
                left: screen ? Math.max(0, Math.round((screen.width - cardWidth) / 2)) : 0
            }

            implicitWidth: cardWidth
            implicitHeight: cardHeight + animPad
            color: "transparent"

            Item {
                id: container
                x: 0
                y: 0
                width: win.cardWidth
                height: win.cardHeight
                focus: isTargetMonitor
                enabled: !root.isClosing

                property bool shown: false
                property bool settled: false
                property bool panelVisible: shown && !root.isClosing

                layer.enabled: root.animEnabled && !settled && !root.isClosing
                layer.smooth: true

                Component.onCompleted: {
                    if (win.visible && isTargetMonitor) {
                        win.startEntrance()
                    }
                }

                Keys.onEscapePressed: (event) => {
                    if (!root.isClosing) {
                        event.accepted = true
                        root.quitApp()
                    }
                }

                Timer {
                    id: enterTriggerTimer
                    interval: 16
                    repeat: false
                    onTriggered: {
                        if (win.visible && !root.isClosing) {
                            container.shown = true
                        }
                    }
                }

                Timer {
                    id: settleTimer
                    interval: animStyle.enterDuration + 60
                    repeat: false
                    onTriggered: container.settled = true
                }

                opacity: panelVisible ? 1.0 : 0.0
                scale: panelVisible ? 1.0 : 0.94

                transform: Translate {
                    y: container.panelVisible ? 0 : win.animPad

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

                Rectangle {
                    anchors.fill: parent
                    radius: root.themeRounding
                    color: Qt.alpha(root.themeBackground, root.themeBgAlpha)
                    border.width: root.themeBorderSize
                    border.color: Qt.alpha(root.themePrimary, 0.35)
                    antialiasing: true
                    clip: true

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
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 20
                    spacing: 14

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 12

                        Rectangle {
                            Layout.preferredWidth: 40
                            Layout.preferredHeight: 40
                            radius: 11
                            color: Qt.alpha(root.themePrimary, 0.16)
                            border.width: 1
                            border.color: Qt.alpha(root.themePrimary, 0.35)
                            antialiasing: true

                            Text {
                                anchors.centerIn: parent
                                text: "󰖩"
                                font.family: root.iconFontFamily
                                color: root.themePrimary
                                font.pixelSize: 18
                            }
                        }

                        ColumnLayout {
                            spacing: 2
                            Layout.alignment: Qt.AlignVCenter

                            RowLayout {
                                spacing: 8

                                Text {
                                    text: "Networks"
                                    color: root.themeText
                                    font.family: root.fontFamily
                                    font.pixelSize: 17
                                    font.weight: Font.Bold
                                    style: Text.Raised
                                    styleColor: Qt.rgba(0, 0, 0, 0.85)
                                }

                                Rectangle {
                                    opacity: (root.wifiEnabled && wifiModel.count > 0) ? 1.0 : 0.0
                                    visible: opacity > 0
                                    Layout.preferredWidth: badgeText.implicitWidth + 14
                                    Layout.preferredHeight: 20
                                    radius: 6
                                    color: Qt.alpha(root.themePrimary, 0.18)
                                    border.width: 1
                                    border.color: Qt.alpha(root.themePrimary, 0.4)
                                    antialiasing: true

                                    Behavior on opacity {
                                        NumberAnimation {
                                            duration: (root.animEnabled && !root.isClosing) ? animStyle.fadeDuration : 0
                                            easing.type: animStyle.smoothEasing
                                        }
                                    }

                                    Behavior on Layout.preferredWidth {
                                        NumberAnimation {
                                            duration: (root.animEnabled && !root.isClosing) ? animStyle.morphDuration : 0
                                            easing.type: animStyle.expoEasing
                                        }
                                    }

                                    Text {
                                        id: badgeText
                                        anchors.centerIn: parent
                                        text: wifiModel.count.toString()
                                        color: root.themePrimary
                                        font.family: root.fontFamily
                                        font.pixelSize: 11
                                        font.weight: Font.Bold
                                    }
                                }
                            }

                            Text {
                                text: root.wifiEnabled ? "Select a network to connect" : "Wireless radio disabled"
                                color: root.themeTextMuted
                                font.family: root.fontFamily
                                font.pixelSize: 11
                                font.weight: Font.Medium
                                style: Text.Raised
                                styleColor: Qt.rgba(0, 0, 0, 0.75)
                            }
                        }

                        Item { Layout.fillWidth: true }

                        Rectangle {
                            opacity: root.wifiEnabled ? 1.0 : 0.0
                            visible: opacity > 0
                            Layout.preferredWidth: scanRow.implicitWidth + 20
                            Layout.preferredHeight: 34
                            radius: scanBtnArea.containsMouse ? 11 : 9
                            color: scanBtnArea.containsMouse
                                   ? root.mixColor(root.themeBackground, root.themePrimary, 0.22, 0.65)
                                   : root.themeSurface
                            border.width: 1
                            border.color: scanBtnArea.containsMouse ? root.themePrimary : Qt.rgba(255, 255, 255, 0.12)
                            antialiasing: true
                            scale: scanBtnArea.pressed ? 0.95 : (scanBtnArea.containsMouse ? 1.04 : 1.0)

                            Behavior on opacity {
                                NumberAnimation {
                                    duration: (root.animEnabled && !root.isClosing) ? animStyle.fadeDuration : 0
                                    easing.type: animStyle.smoothEasing
                                }
                            }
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
                                id: scanRow
                                anchors.centerIn: parent
                                spacing: 6

                                Text {
                                    text: "󰑐"
                                    font.family: root.iconFontFamily
                                    color: root.themePrimary
                                    font.pixelSize: 13
                                    RotationAnimation on rotation {
                                        running: root.isScanning && !root.isClosing
                                        from: 0
                                        to: 360
                                        loops: Animation.Infinite
                                        duration: 900
                                    }
                                }

                                Text {
                                    text: root.isScanning ? "Scanning" : "Rescan"
                                    color: root.themeText
                                    font.family: root.fontFamily
                                    font.pixelSize: 11
                                    font.weight: Font.Bold
                                    style: Text.Raised
                                    styleColor: Qt.rgba(0, 0, 0, 0.65)
                                }
                            }

                            MouseArea {
                                id: scanBtnArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (!root.isScanning) {
                                        root.fetchNetworkStatus(true)
                                    }
                                }
                            }
                        }

                        Rectangle {
                            Layout.preferredWidth: 34
                            Layout.preferredHeight: 34
                            radius: closeBtnArea.containsMouse ? 11 : 9
                            color: closeBtnArea.containsMouse
                                   ? Qt.alpha(root.themePrimary, 0.25)
                                   : root.themeSurface
                            border.width: 1
                            border.color: closeBtnArea.containsMouse ? root.themePrimary : Qt.rgba(255, 255, 255, 0.12)
                            antialiasing: true
                            scale: closeBtnArea.pressed ? 0.92 : (closeBtnArea.containsMouse ? 1.05 : 1.0)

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
                                font.family: root.iconFontFamily
                                color: closeBtnArea.containsMouse ? root.themePrimary : root.themeTextMuted
                                font.pixelSize: 14
                            }

                            MouseArea {
                                id: closeBtnArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.quitApp()
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 56
                            radius: Math.max(10, root.themeRounding - 6)
                            color: root.wifiEnabled
                                   ? root.mixColor(root.themeBackground, root.themePrimary, 0.20, 0.62)
                                   : (wifiBtnMouse.containsMouse ? root.themeSurfaceHover : root.themeSurface)
                            border.width: 1
                            border.color: root.wifiEnabled ? Qt.alpha(root.themePrimary, 0.65) : (wifiBtnMouse.containsMouse ? Qt.alpha(root.themePrimary, 0.40) : Qt.rgba(255, 255, 255, 0.12))
                            antialiasing: true
                            scale: wifiBtnMouse.pressed ? 0.97 : (wifiBtnMouse.containsMouse ? 1.015 : 1.0)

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
                                id: wifiBtnMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.toggleWifi()
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 12
                                spacing: 10

                                Rectangle {
                                    width: 32
                                    height: 32
                                    radius: 9
                                    color: root.wifiEnabled ? Qt.alpha(root.themePrimary, 0.22) : Qt.rgba(255, 255, 255, 0.06)
                                    border.width: 1
                                    border.color: root.wifiEnabled ? Qt.alpha(root.themePrimary, 0.45) : Qt.rgba(255, 255, 255, 0.10)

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
                                        text: root.wifiEnabled ? "󰤨" : "󰤭"
                                        font.family: root.iconFontFamily
                                        color: root.wifiEnabled ? root.themePrimary : root.themeTextMuted
                                        font.pixelSize: 16
                                        Behavior on color {
                                            ColorAnimation {
                                                duration: (root.animEnabled && !root.isClosing) ? animStyle.microDuration : 0
                                                easing.type: animStyle.smoothEasing
                                            }
                                        }
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2

                                    Text {
                                        text: "Wi-Fi"
                                        color: root.themeText
                                        font.family: root.fontFamily
                                        font.pixelSize: 12
                                        font.weight: Font.Bold
                                        style: Text.Raised
                                        styleColor: Qt.rgba(0, 0, 0, 0.80)
                                    }

                                    Text {
                                        text: root.wifiEnabled ? "Enabled" : "Disabled"
                                        color: root.wifiEnabled ? root.themePrimary : root.themeTextMuted
                                        font.family: root.fontFamily
                                        font.pixelSize: 10
                                        font.weight: Font.Medium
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

                                Rectangle {
                                    width: 36
                                    height: 20
                                    radius: 10
                                    color: root.wifiEnabled ? root.themePrimary : Qt.rgba(0, 0, 0, 0.55)
                                    border.width: 1
                                    border.color: root.wifiEnabled ? Qt.rgba(255, 255, 255, 0.35) : Qt.rgba(255, 255, 255, 0.14)
                                    antialiasing: true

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

                                    Rectangle {
                                        width: 14
                                        height: 14
                                        radius: 7
                                        anchors.verticalCenter: parent.verticalCenter
                                        x: root.wifiEnabled ? 19 : 3
                                        color: root.wifiEnabled ? "#0d0e11" : root.themeTextMuted
                                        antialiasing: true

                                        Behavior on x {
                                            NumberAnimation {
                                                duration: (root.animEnabled && !root.isClosing) ? animStyle.morphDuration : 0
                                                easing.type: animStyle.expoEasing
                                            }
                                        }
                                        Behavior on color {
                                            ColorAnimation {
                                                duration: (root.animEnabled && !root.isClosing) ? animStyle.microDuration : 0
                                                easing.type: animStyle.smoothEasing
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 56
                            radius: Math.max(10, root.themeRounding - 6)
                            opacity: root.ethAvailable ? 1.0 : 0.65
                            color: root.ethConnected
                                   ? root.mixColor(root.themeBackground, root.themePrimary, 0.20, 0.62)
                                   : ((root.ethAvailable && !root.ethConnecting && ethBtnMouse.containsMouse) ? root.themeSurfaceHover : root.themeSurface)
                            border.width: 1
                            border.color: root.ethConnected
                                          ? Qt.alpha(root.themePrimary, 0.65)
                                          : ((root.ethAvailable && !root.ethConnecting && ethBtnMouse.containsMouse) ? Qt.alpha(root.themePrimary, 0.40) : Qt.rgba(255, 255, 255, 0.12))
                            antialiasing: true
                            scale: (root.ethAvailable && !root.ethConnecting && ethBtnMouse.pressed) ? 0.97 : ((root.ethAvailable && !root.ethConnecting && ethBtnMouse.containsMouse) ? 1.015 : 1.0)

                            Behavior on opacity {
                                NumberAnimation {
                                    duration: (root.animEnabled && !root.isClosing) ? animStyle.fadeDuration : 0
                                    easing.type: animStyle.smoothEasing
                                }
                            }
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
                                id: ethBtnMouse
                                anchors.fill: parent
                                enabled: root.ethAvailable && !root.ethConnecting
                                hoverEnabled: root.ethAvailable && !root.ethConnecting
                                cursorShape: (root.ethAvailable && !root.ethConnecting) ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: root.toggleEthernet()
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 12
                                spacing: 10

                                Rectangle {
                                    width: 32
                                    height: 32
                                    radius: 9
                                    color: root.ethConnected ? Qt.alpha(root.themePrimary, 0.22) : Qt.rgba(255, 255, 255, 0.06)
                                    border.width: 1
                                    border.color: root.ethConnected ? Qt.alpha(root.themePrimary, 0.45) : Qt.rgba(255, 255, 255, 0.10)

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
                                        text: root.ethConnected ? "󰈀" : "󰈂"
                                        font.family: root.iconFontFamily
                                        color: (root.ethConnected || root.ethConnecting) ? root.themePrimary : root.themeTextMuted
                                        font.pixelSize: 16
                                        Behavior on color {
                                            ColorAnimation {
                                                duration: (root.animEnabled && !root.isClosing) ? animStyle.microDuration : 0
                                                easing.type: animStyle.smoothEasing
                                            }
                                        }
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2

                                    Text {
                                        text: "Ethernet"
                                        color: root.themeText
                                        font.family: root.fontFamily
                                        font.pixelSize: 12
                                        font.weight: Font.Bold
                                        style: Text.Raised
                                        styleColor: Qt.rgba(0, 0, 0, 0.80)
                                    }

                                    Text {
                                        text: root.getEthSubtitle()
                                        color: (root.ethConnected || root.ethConnecting) ? root.themePrimary : root.themeTextMuted
                                        font.family: root.fontFamily
                                        font.pixelSize: 10
                                        font.weight: Font.Medium
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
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

                                Rectangle {
                                    width: 36
                                    height: 20
                                    radius: 10
                                    color: root.ethConnected ? root.themePrimary : Qt.rgba(0, 0, 0, 0.55)
                                    border.width: 1
                                    border.color: root.ethConnected ? Qt.rgba(255, 255, 255, 0.35) : Qt.rgba(255, 255, 255, 0.14)
                                    antialiasing: true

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

                                    Rectangle {
                                        width: 14
                                        height: 14
                                        radius: 7
                                        anchors.verticalCenter: parent.verticalCenter
                                        x: root.ethConnected ? 19 : (root.ethConnecting ? 11 : 3)
                                        color: root.ethConnected ? "#0d0e11" : root.themeTextMuted
                                        antialiasing: true

                                        Behavior on x {
                                            NumberAnimation {
                                                duration: (root.animEnabled && !root.isClosing) ? animStyle.morphDuration : 0
                                                easing.type: animStyle.expoEasing
                                            }
                                        }
                                        Behavior on color {
                                            ColorAnimation {
                                                duration: (root.animEnabled && !root.isClosing) ? animStyle.microDuration : 0
                                                easing.type: animStyle.smoothEasing
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        ColumnLayout {
                            anchors.centerIn: parent
                            opacity: (!root.wifiEnabled || wifiModel.count === 0) ? 1.0 : 0.0
                            visible: opacity > 0
                            spacing: 12

                            Behavior on opacity {
                                NumberAnimation {
                                    duration: (root.animEnabled && !root.isClosing) ? animStyle.fadeDuration : 0
                                    easing.type: animStyle.smoothEasing
                                }
                            }

                            Rectangle {
                                Layout.alignment: Qt.AlignHCenter
                                width: 56
                                height: 56
                                radius: 16
                                color: root.themeSurface
                                border.width: 1
                                border.color: Qt.alpha(root.themePrimary, 0.35)
                                antialiasing: true

                                Text {
                                    anchors.centerIn: parent
                                    text: !root.wifiEnabled ? "󰤭" : "󰤫"
                                    font.family: root.iconFontFamily
                                    color: root.themePrimary
                                    opacity: 0.75
                                    font.pixelSize: 24
                                }
                            }

                            ColumnLayout {
                                spacing: 3
                                Layout.alignment: Qt.AlignHCenter

                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: !root.wifiEnabled ? "Wi-Fi Disabled" : (root.isScanning ? "Scanning Networks..." : "No Networks Found")
                                    color: root.themeText
                                    font.family: root.fontFamily
                                    font.pixelSize: 14
                                    font.weight: Font.Bold
                                    style: Text.Raised
                                    styleColor: Qt.rgba(0, 0, 0, 0.80)
                                }

                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: !root.wifiEnabled ? "Enable Wi-Fi above to scan nearby access points" : "Click Rescan to search again"
                                    color: root.themeTextMuted
                                    font.family: root.fontFamily
                                    font.pixelSize: 11
                                    style: Text.Raised
                                    styleColor: Qt.rgba(0, 0, 0, 0.65)
                                }
                            }
                        }

                        ListView {
                            id: wifiList
                            opacity: (root.wifiEnabled && wifiModel.count > 0) ? 1.0 : 0.0
                            visible: opacity > 0
                            anchors.fill: parent
                            model: wifiModel
                            spacing: 2
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds

                            Behavior on opacity {
                                NumberAnimation {
                                    duration: (root.animEnabled && !root.isClosing) ? animStyle.fadeDuration : 0
                                    easing.type: animStyle.smoothEasing
                                }
                            }

                            ScrollBar.vertical: ScrollBar {
                                id: vbar
                                visible: wifiList.visible && vbar.size < 1.0
                                active: wifiList.moving || wifiList.flicking || hovered
                                policy: ScrollBar.AsNeeded
                                contentItem: Rectangle {
                                    implicitWidth: 4
                                    radius: 2
                                    color: vbar.pressed ? root.themePrimary : Qt.alpha(root.themeTextMuted, 0.35)
                                }
                            }

                            add: Transition {
                                ParallelAnimation {
                                    NumberAnimation {
                                        property: "opacity"
                                        from: 0.0
                                        to: 1.0
                                        duration: (root.listTransitionsEnabled && root.animEnabled && !root.isClosing) ? animStyle.fadeDuration : 0
                                        easing.type: animStyle.smoothEasing
                                    }
                                    NumberAnimation {
                                        property: "scale"
                                        from: 0.96
                                        to: 1.0
                                        duration: (root.listTransitionsEnabled && root.animEnabled && !root.isClosing) ? animStyle.morphDuration : 0
                                        easing.type: animStyle.expoEasing
                                    }
                                }
                            }

                            remove: Transition {
                                ParallelAnimation {
                                    NumberAnimation {
                                        property: "opacity"
                                        to: 0.0
                                        duration: (root.listTransitionsEnabled && root.animEnabled && !root.isClosing) ? animStyle.fadeDuration : 0
                                        easing.type: animStyle.smoothEasing
                                    }
                                    NumberAnimation {
                                        property: "scale"
                                        to: 0.96
                                        duration: (root.listTransitionsEnabled && root.animEnabled && !root.isClosing) ? animStyle.fadeDuration : 0
                                        easing.type: animStyle.smoothEasing
                                    }
                                }
                            }

                            displaced: Transition {
                                NumberAnimation {
                                    properties: "x,y"
                                    duration: (root.listTransitionsEnabled && root.animEnabled && !root.isClosing) ? animStyle.morphDuration : 0
                                    easing.type: animStyle.expoEasing
                                }
                            }

                            delegate: Item {
                                id: delegateRoot
                                width: wifiList.width
                                implicitHeight: card.height + 6
                                height: implicitHeight

                                Rectangle {
                                    id: card
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.top: parent.top
                                    anchors.leftMargin: 4
                                    anchors.rightMargin: vbar.visible ? 12 : 4
                                    anchors.topMargin: 3

                                    property bool isConnected: model.in_use
                                    property bool isConnecting: root.connectingSsid === model.ssid
                                    property bool hasError: root.errorSsid === model.ssid && root.connectErrorMsg !== ""
                                    property bool isProtected: model.security !== "Open" && model.security !== "--"
                                    property bool isExpanded: root.expandedSsid === model.ssid
                                    property bool isSaved: model.saved
                                    property bool showPassword: false

                                    onIsExpandedChanged: {
                                        if (isExpanded && !isConnected && isProtected && !isSaved) {
                                            passFocusTimer.restart()
                                        } else if (!isExpanded) {
                                            passFocusTimer.stop()
                                            passInput.text = ""
                                            showPassword = false
                                        }
                                    }

                                    Timer {
                                        id: passFocusTimer
                                        interval: 60
                                        repeat: false
                                        onTriggered: passInput.forceActiveFocus()
                                    }

                                    implicitHeight: cardCol.implicitHeight + 24
                                    height: implicitHeight
                                    antialiasing: true
                                    clip: true

                                    scale: headerMouseArea.pressed ? 0.985 : ((headerMouseArea.containsMouse && !card.isExpanded) ? 1.012 : 1.0)

                                    Behavior on scale {
                                        NumberAnimation {
                                            duration: (root.animEnabled && !root.isClosing) ? animStyle.scaleDuration : 0
                                            easing.type: animStyle.smoothEasing
                                        }
                                    }

                                    radius: Math.max(10, root.themeRounding - 6)
                                    color: card.isConnected
                                           ? root.mixColor(root.themeBackground, root.themePrimary, 0.18, 0.62)
                                           : (headerMouseArea.containsMouse || card.isExpanded ? root.themeSurfaceHover : root.themeSurface)
                                    border.width: 1
                                    border.color: card.hasError
                                                  ? "#ff6b6b"
                                                  : (card.isConnected
                                                     ? Qt.alpha(root.themePrimary, 0.65)
                                                     : (card.isExpanded ? Qt.alpha(root.themePrimary, 0.45) : (headerMouseArea.containsMouse ? Qt.alpha(root.themePrimary, 0.35) : Qt.rgba(255, 255, 255, 0.12))))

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

                                    ColumnLayout {
                                        id: cardCol
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.top: parent.top
                                        anchors.margins: 12
                                        spacing: 0

                                        Item {
                                            Layout.fillWidth: true
                                            implicitHeight: headerRow.implicitHeight

                                            RowLayout {
                                                id: headerRow
                                                anchors.fill: parent
                                                spacing: 12

                                                Rectangle {
                                                    Layout.alignment: Qt.AlignVCenter
                                                    width: 36
                                                    height: 36
                                                    radius: 9
                                                    color: card.isConnected ? Qt.alpha(root.themePrimary, 0.22) : Qt.rgba(255, 255, 255, 0.06)
                                                    border.width: 1
                                                    border.color: card.isConnected ? Qt.alpha(root.themePrimary, 0.45) : Qt.rgba(255, 255, 255, 0.10)

                                                    Text {
                                                        anchors.centerIn: parent
                                                        text: root.getSignalIcon(model.signal)
                                                        font.family: root.iconFontFamily
                                                        color: card.isConnected ? root.themePrimary : root.themeText
                                                        font.pixelSize: 16
                                                    }
                                                }

                                                ColumnLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 3

                                                    Text {
                                                        text: model.ssid
                                                        color: root.themeText
                                                        font.family: root.fontFamily
                                                        font.pixelSize: 13
                                                        font.weight: card.isConnected ? Font.Bold : Font.DemiBold
                                                        elide: Text.ElideRight
                                                        Layout.fillWidth: true
                                                        style: Text.Raised
                                                        styleColor: Qt.rgba(0, 0, 0, 0.85)
                                                    }

                                                    RowLayout {
                                                        spacing: 6

                                                        RowLayout {
                                                            spacing: 4

                                                            Text {
                                                                text: card.isProtected ? "󰌾" : "󰌿"
                                                                color: root.themeTextMuted
                                                                font.family: root.iconFontFamily
                                                                font.pixelSize: 10
                                                                style: Text.Raised
                                                                styleColor: Qt.rgba(0, 0, 0, 0.65)
                                                            }

                                                            Text {
                                                                text: card.isProtected ? model.security : "Open"
                                                                color: root.themeTextMuted
                                                                font.family: root.fontFamily
                                                                font.pixelSize: 10
                                                                font.weight: Font.Medium
                                                                style: Text.Raised
                                                                styleColor: Qt.rgba(0, 0, 0, 0.65)
                                                            }
                                                        }

                                                        Text {
                                                            text: "•"
                                                            color: root.themeTextMuted
                                                            font.family: root.fontFamily
                                                            font.pixelSize: 10
                                                        }

                                                        Text {
                                                            text: model.signal + "%"
                                                            color: root.themeTextMuted
                                                            font.family: root.fontFamily
                                                            font.pixelSize: 10
                                                            font.weight: Font.Medium
                                                            style: Text.Raised
                                                            styleColor: Qt.rgba(0, 0, 0, 0.65)
                                                        }
                                                    }
                                                }

                                                Rectangle {
                                                    Layout.preferredWidth: statusText.implicitWidth + 16
                                                    Layout.preferredHeight: 24
                                                    radius: 7
                                                    color: card.hasError
                                                           ? Qt.rgba(0.93, 0.26, 0.26, 0.28)
                                                           : (card.isConnected
                                                              ? Qt.alpha(root.themePrimary, 0.24)
                                                              : (card.isSaved ? Qt.rgba(0.22, 0.74, 0.97, 0.20) : Qt.rgba(0, 0, 0, 0.45)))
                                                    border.width: 1
                                                    border.color: card.hasError
                                                                  ? "#ff6b6b"
                                                                  : (card.isConnected
                                                                     ? Qt.alpha(root.themePrimary, 0.65)
                                                                     : (card.isSaved ? Qt.rgba(0.22, 0.74, 0.97, 0.45) : Qt.rgba(255, 255, 255, 0.12)))
                                                    antialiasing: true

                                                    Behavior on Layout.preferredWidth {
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
                                                    Behavior on border.color {
                                                        ColorAnimation {
                                                            duration: (root.animEnabled && !root.isClosing) ? animStyle.fadeDuration : 0
                                                            easing.type: animStyle.smoothEasing
                                                        }
                                                    }

                                                    Text {
                                                        id: statusText
                                                        anchors.centerIn: parent
                                                        text: card.isConnecting ? "Connecting" : (card.hasError ? "Failed" : (card.isConnected ? "Connected" : (card.isSaved ? "Saved" : "Connect")))
                                                        color: card.hasError ? "#ff6b6b" : (card.isConnected ? root.themePrimary : (card.isSaved ? "#38bdf8" : root.themeText))
                                                        font.family: root.fontFamily
                                                        font.pixelSize: 10
                                                        font.weight: Font.Bold
                                                        style: Text.Raised
                                                        styleColor: Qt.rgba(0, 0, 0, 0.75)
                                                    }
                                                }
                                            }

                                            MouseArea {
                                                id: headerMouseArea
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    if (!card.isConnected && !card.isSaved && !card.isProtected && !card.hasError) {
                                                        root.connectWifi(model.ssid, "", "", model.bssid, false)
                                                    } else {
                                                        root.expandedSsid = (root.expandedSsid === model.ssid) ? "" : model.ssid
                                                    }
                                                }
                                            }
                                        }

                                        Item {
                                            id: expandedWrapper
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: card.isExpanded ? (expandedContent.implicitHeight + 10) : 0
                                            opacity: card.isExpanded ? 1.0 : 0.0
                                            visible: Layout.preferredHeight > 0.5 || opacity > 0.01
                                            clip: true

                                            Behavior on Layout.preferredHeight {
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

                                            ColumnLayout {
                                                id: expandedContent
                                                anchors.left: parent.left
                                                anchors.right: parent.right
                                                anchors.top: parent.top
                                                anchors.topMargin: 10
                                                spacing: 10

                                                Rectangle {
                                                    Layout.fillWidth: true
                                                    Layout.preferredHeight: 1
                                                    color: Qt.rgba(255, 255, 255, 0.12)
                                                }

                                                RowLayout {
                                                    visible: card.isConnected || card.isSaved || (!card.isProtected && card.hasError)
                                                    Layout.fillWidth: true
                                                    spacing: 8

                                                    Item { Layout.fillWidth: true }

                                                    Rectangle {
                                                        visible: card.isSaved
                                                        Layout.preferredWidth: forgetText.implicitWidth + 22
                                                        Layout.preferredHeight: 32
                                                        radius: forgetBtnMouse.containsMouse ? 10 : 8
                                                        color: forgetBtnMouse.containsMouse ? Qt.rgba(255, 255, 255, 0.14) : Qt.rgba(0, 0, 0, 0.45)
                                                        border.width: 1
                                                        border.color: forgetBtnMouse.containsMouse ? Qt.rgba(255, 255, 255, 0.30) : Qt.rgba(255, 255, 255, 0.12)
                                                        antialiasing: true
                                                        scale: forgetBtnMouse.pressed ? 0.94 : (forgetBtnMouse.containsMouse ? 1.04 : 1.0)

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
                                                            id: forgetText
                                                            anchors.centerIn: parent
                                                            text: "Forget"
                                                            color: root.themeText
                                                            font.family: root.fontFamily
                                                            font.pixelSize: 11
                                                            font.weight: Font.Bold
                                                        }

                                                        MouseArea {
                                                            id: forgetBtnMouse
                                                            anchors.fill: parent
                                                            enabled: !card.isConnecting
                                                            hoverEnabled: true
                                                            cursorShape: Qt.PointingHandCursor
                                                            onClicked: root.forgetWifi(model.ssid, model.saved_uuid)
                                                        }
                                                    }

                                                    Rectangle {
                                                        visible: !card.isConnected && (card.isSaved || !card.isProtected)
                                                        Layout.preferredWidth: quickConnText.implicitWidth + 24
                                                        Layout.preferredHeight: 32
                                                        radius: quickConnMouse.containsMouse ? 10 : 8
                                                        color: card.isConnecting
                                                               ? Qt.rgba(255, 255, 255, 0.16)
                                                               : (quickConnMouse.containsMouse ? Qt.lighter(root.themePrimary, 1.08) : root.themePrimary)
                                                        antialiasing: true
                                                        scale: (!card.isConnecting && quickConnMouse.pressed) ? 0.94 : ((!card.isConnecting && quickConnMouse.containsMouse) ? 1.04 : 1.0)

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

                                                        Text {
                                                            id: quickConnText
                                                            anchors.centerIn: parent
                                                            text: card.isConnecting ? "Connecting" : "Connect"
                                                            color: card.isConnecting ? root.themeText : "#0d0e11"
                                                            font.family: root.fontFamily
                                                            font.pixelSize: 11
                                                            font.weight: Font.Bold
                                                        }

                                                        MouseArea {
                                                            id: quickConnMouse
                                                            anchors.fill: parent
                                                            enabled: !card.isConnecting
                                                            hoverEnabled: true
                                                            cursorShape: Qt.PointingHandCursor
                                                            onClicked: root.connectWifi(model.ssid, "", model.saved_uuid, model.bssid, card.isProtected)
                                                        }
                                                    }

                                                    Rectangle {
                                                        visible: card.isConnected
                                                        Layout.preferredWidth: discText.implicitWidth + 24
                                                        Layout.preferredHeight: 32
                                                        radius: disconnectBtnMouse.containsMouse ? 10 : 8
                                                        color: disconnectBtnMouse.containsMouse
                                                               ? Qt.rgba(0.93, 0.26, 0.26, 0.35)
                                                               : Qt.rgba(0.93, 0.26, 0.26, 0.22)
                                                        border.width: 1
                                                        border.color: "#ff6b6b"
                                                        antialiasing: true
                                                        scale: disconnectBtnMouse.pressed ? 0.94 : (disconnectBtnMouse.containsMouse ? 1.04 : 1.0)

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

                                                        Text {
                                                            id: discText
                                                            anchors.centerIn: parent
                                                            text: "Disconnect"
                                                            color: "#ff6b6b"
                                                            font.family: root.fontFamily
                                                            font.pixelSize: 11
                                                            font.weight: Font.Bold
                                                        }

                                                        MouseArea {
                                                            id: disconnectBtnMouse
                                                            anchors.fill: parent
                                                            hoverEnabled: true
                                                            cursorShape: Qt.PointingHandCursor
                                                            onClicked: root.disconnectWifi()
                                                        }
                                                    }
                                                }

                                                RowLayout {
                                                    visible: !card.isConnected && card.isProtected
                                                    Layout.fillWidth: true
                                                    spacing: 8

                                                    Rectangle {
                                                        Layout.fillWidth: true
                                                        Layout.preferredHeight: 36
                                                        radius: 9
                                                        color: Qt.rgba(0, 0, 0, 0.50)
                                                        border.width: passInput.activeFocus ? 1.5 : 1
                                                        border.color: card.hasError
                                                                      ? "#ff6b6b"
                                                                      : (passInput.activeFocus ? root.themePrimary : Qt.rgba(255, 255, 255, 0.12))
                                                        antialiasing: true

                                                        Behavior on border.color {
                                                            ColorAnimation {
                                                                duration: (root.animEnabled && !root.isClosing) ? animStyle.fadeDuration : 0
                                                                easing.type: animStyle.smoothEasing
                                                            }
                                                        }

                                                        RowLayout {
                                                            anchors.fill: parent
                                                            anchors.leftMargin: 10
                                                            anchors.rightMargin: 10
                                                            spacing: 6

                                                            TextField {
                                                                id: passInput
                                                                Layout.fillWidth: true
                                                                enabled: !card.isConnecting
                                                                placeholderText: card.isSaved ? "New password..." : "Enter password..."
                                                                placeholderTextColor: Qt.rgba(255, 255, 255, 0.42)
                                                                color: root.themeText
                                                                font.family: root.fontFamily
                                                                font.pixelSize: 12
                                                                echoMode: card.showPassword ? TextInput.Normal : TextInput.Password
                                                                selectByMouse: true
                                                                background: Item {}
                                                                onAccepted: {
                                                                    if (passInput.text.length === 0 && !card.isSaved) {
                                                                        root.errorSsid = model.ssid
                                                                        root.connectErrorMsg = "Password is required"
                                                                        return
                                                                    }
                                                                    root.connectWifi(model.ssid, passInput.text, model.saved_uuid, model.bssid, card.isProtected)
                                                                }
                                                            }

                                                            Rectangle {
                                                                implicitWidth: 24
                                                                implicitHeight: 24
                                                                radius: 6
                                                                color: eyeMouse.containsMouse ? Qt.rgba(255, 255, 255, 0.12) : "transparent"
                                                                scale: eyeMouse.pressed ? 0.90 : (eyeMouse.containsMouse ? 1.08 : 1.0)

                                                                Behavior on scale {
                                                                    NumberAnimation {
                                                                        duration: (root.animEnabled && !root.isClosing) ? animStyle.scaleDuration : 0
                                                                        easing.type: animStyle.smoothEasing
                                                                    }
                                                                }
                                                                Behavior on color {
                                                                    ColorAnimation {
                                                                        duration: (root.animEnabled && !root.isClosing) ? animStyle.microDuration : 0
                                                                        easing.type: animStyle.smoothEasing
                                                                    }
                                                                }

                                                                Text {
                                                                    anchors.centerIn: parent
                                                                    text: card.showPassword ? "󰈈" : "󰈉"
                                                                    font.family: root.iconFontFamily
                                                                    color: eyeMouse.containsMouse ? root.themePrimary : root.themeTextMuted
                                                                    font.pixelSize: 14
                                                                    Behavior on color {
                                                                        ColorAnimation {
                                                                            duration: (root.animEnabled && !root.isClosing) ? animStyle.microDuration : 0
                                                                            easing.type: animStyle.smoothEasing
                                                                        }
                                                                    }
                                                                }

                                                                MouseArea {
                                                                    id: eyeMouse
                                                                    anchors.fill: parent
                                                                    hoverEnabled: true
                                                                    cursorShape: Qt.PointingHandCursor
                                                                    onClicked: card.showPassword = !card.showPassword
                                                                }
                                                            }
                                                        }
                                                    }

                                                    Rectangle {
                                                        Layout.preferredWidth: connectBtnText.implicitWidth + 24
                                                        Layout.preferredHeight: 36
                                                        radius: connectBtnMouse.containsMouse ? 10 : 9
                                                        color: card.isConnecting
                                                               ? Qt.rgba(255, 255, 255, 0.16)
                                                               : (connectBtnMouse.containsMouse ? Qt.lighter(root.themePrimary, 1.08) : root.themePrimary)
                                                        antialiasing: true
                                                        scale: (!card.isConnecting && connectBtnMouse.pressed) ? 0.94 : ((!card.isConnecting && connectBtnMouse.containsMouse) ? 1.04 : 1.0)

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

                                                        Text {
                                                            id: connectBtnText
                                                            anchors.centerIn: parent
                                                            text: card.isConnecting ? "Connecting" : (card.isSaved ? "Update" : "Connect")
                                                            color: card.isConnecting ? root.themeText : "#0d0e11"
                                                            font.family: root.fontFamily
                                                            font.pixelSize: 11
                                                            font.weight: Font.Bold
                                                        }

                                                        MouseArea {
                                                            id: connectBtnMouse
                                                            anchors.fill: parent
                                                            enabled: !card.isConnecting
                                                            hoverEnabled: true
                                                            cursorShape: Qt.PointingHandCursor
                                                            onClicked: {
                                                                if (passInput.text.length === 0) {
                                                                    root.errorSsid = model.ssid
                                                                    root.connectErrorMsg = card.isSaved ? "Enter a new password to update" : "Password is required"
                                                                    return
                                                                }
                                                                root.connectWifi(model.ssid, passInput.text, model.saved_uuid, model.bssid, card.isProtected)
                                                            }
                                                        }
                                                    }
                                                }

                                                RowLayout {
                                                    visible: card.hasError
                                                    Layout.fillWidth: true
                                                    spacing: 5

                                                    Text {
                                                        text: "󰅙"
                                                        color: "#ff6b6b"
                                                        font.family: root.iconFontFamily
                                                        font.pixelSize: 11
                                                    }

                                                    Text {
                                                        text: root.connectErrorMsg
                                                        color: "#ff6b6b"
                                                        font.family: root.fontFamily
                                                        font.pixelSize: 11
                                                        font.weight: Font.Medium
                                                        Layout.fillWidth: true
                                                        wrapMode: Text.Wrap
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
    }
}