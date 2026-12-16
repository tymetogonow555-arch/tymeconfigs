pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import Quickshell.Services.UPower

Singleton {
    id: root

    property real cpuPercent: 0
    property real ramPercent: 0
    property real ramUsedGb: 0
    property real ramTotalGb: 0

    property int batCapacity: 100
    property string batStatus: "Full"
    property bool hasBattery: true

    property string powerProfile: "balanced"
    property var topProcesses: []

    property bool wifiEnabled: true
    property string wifiSsid: ""
    property int wifiSignal: 0
    property string wifiIp: ""
    property var wifiNetworks: []
    property bool wifiScanning: false
    property string wifiConnectingSsid: ""
    property string wifiError: ""

    property string inputLang: "EN"

    readonly property bool btEnabled: Bluetooth.defaultAdapter?.enabled ?? false
    readonly property bool btDiscovering: Bluetooth.defaultAdapter?.discovering ?? false
    readonly property var btDevices: [...Bluetooth.devices.values].sort((a, b) =>
        (b.connected - a.connected) || (b.paired - a.paired) || (a.name || "").localeCompare(b.name || "")
    )
    readonly property int btConnectedCount: {
        let count = 0;
        for (const d of Bluetooth.devices.values) {
            if (d.connected) count++;
        }
        return count;
    }

    readonly property string batTimeText: {
        const dev = UPower.displayDevice;
        if (!dev || !dev.isLaptopBattery) return "";
        const secs = UPower.onBattery ? dev.timeToEmpty : dev.timeToFull;
        if (!secs || secs <= 0) return "";
        const hrs = Math.floor(secs / 3600);
        const mins = Math.floor((secs % 3600) / 60);
        return hrs > 0 ? `${hrs}h ${mins}m` : `${mins}m`;
    }

    property real _prevTotal: 0
    property real _prevIdle: 0

    // /proc/stat CPU usage
    FileView {
        id: statFile
        path: "/proc/stat"
        onLoaded: {
            const line = text().split("\n")[0];
            if (!line) return;
            const parts = line.trim().split(/\s+/).slice(1).map(Number);
            const idle = (parts[3] || 0) + (parts[4] || 0);
            const total = parts.reduce((a, b) => a + b, 0);
            if (root._prevTotal > 0 && total > root._prevTotal) {
                const dt = total - root._prevTotal;
                const di = idle - root._prevIdle;
                root.cpuPercent = Math.max(0, Math.min(100, Math.round(((dt - di) / dt) * 100)));
            }
            root._prevTotal = total;
            root._prevIdle = idle;
        }
    }

    // /proc/meminfo RAM usage
    FileView {
        id: memFile
        path: "/proc/meminfo"
        onLoaded: {
            let totalKb = 0;
            let availKb = 0;
            for (const line of text().split("\n")) {
                if (line.startsWith("MemTotal:")) totalKb = parseInt(line.split(/\s+/)[1] || "0");
                else if (line.startsWith("MemAvailable:")) availKb = parseInt(line.split(/\s+/)[1] || "0");
            }
            if (totalKb > 0) {
                const usedKb = Math.max(0, totalKb - availKb);
                root.ramTotalGb = Math.round((totalKb / 1048576) * 10) / 10;
                root.ramUsedGb = Math.round((usedKb / 1048576) * 10) / 10;
                root.ramPercent = Math.round((usedKb / totalKb) * 100);
            }
        }
    }

    // Explicit BAT1 sysfs polling + UPower fallback
    FileView {
        id: batCapFile
        path: "/sys/class/power_supply/BAT1/capacity"
        printErrors: false
        onLoaded: {
            const v = parseInt(text().trim());
            if (!isNaN(v)) {
                root.batCapacity = v;
                root.hasBattery = true;
            }
        }
        onLoadFailed: {
            if (UPower.displayDevice?.isLaptopBattery) {
                root.batCapacity = Math.round(UPower.displayDevice.percentage * 100);
                root.hasBattery = true;
            } else {
                root.hasBattery = false;
            }
        }
    }

    FileView {
        id: batStatusFile
        path: "/sys/class/power_supply/BAT1/status"
        printErrors: false
        onLoaded: {
            const s = text().trim();
            if (s) root.batStatus = s;
        }
    }

    Process {
        id: psProc
        command: ["sh", "-c", "ps -eo pid=,comm=,%cpu=,%mem= --sort=-%cpu | head -n 6"]
        stdout: StdioCollector {
            onStreamFinished: {
                const rows = [];
                for (const raw of text.trim().split("\n")) {
                    const line = raw.trim();
                    if (!line) continue;
                    const parts = line.split(/\s+/);
                    if (parts.length >= 4) {
                        rows.push({
                            pid: parseInt(parts[0]),
                            comm: parts[1],
                            cpu: parts[2],
                            mem: parts[3]
                        });
                    }
                }
                root.topProcesses = rows;
            }
        }
    }

    Process {
        id: powerProfileProc
        command: ["powerprofilesctl", "get"]
        stdout: StdioCollector {
            onStreamFinished: {
                const p = text.trim();
                if (p) root.powerProfile = p;
            }
        }
    }

    Process {
        id: wifiStatusProc
        command: ["sh", "-c", "nmcli -t -f ACTIVE,SSID,SIGNAL dev wifi 2>/dev/null | grep '^yes:' | head -n 1; nmcli -t -f WIFI g 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n");
                let ssid = "";
                let sig = 0;
                let enabled = true;
                for (const l of lines) {
                    if (l.startsWith("yes:")) {
                        const p = l.split(":");
                        ssid = p[1] || "";
                        sig = parseInt(p[2] || "0") || 0;
                    } else if (l === "disabled") {
                        enabled = false;
                    } else if (l === "enabled") {
                        enabled = true;
                    }
                }
                root.wifiSsid = ssid;
                root.wifiSignal = sig;
                root.wifiEnabled = enabled;
            }
        }
    }

    Process {
        id: langProc
        command: ["sh", "-c", "fcitx5-remote -n 2>/dev/null || true"]
        stdout: StdioCollector {
            onStreamFinished: {
                const l = text.trim();
                if (l === "keyboard-ru-phonetic") root.inputLang = "RU";
                else if (l === "keyboard-th") root.inputLang = "TH";
                else if (l === "pinyin") root.inputLang = "ZH";
                else root.inputLang = "EN";
            }
        }
    }

    function refreshFast() {
        statFile.reload();
        memFile.reload();
        batCapFile.reload();
        batStatusFile.reload();
        langProc.running = true;
    }

    function refreshSlow() {
        psProc.running = true;
        powerProfileProc.running = true;
        wifiStatusProc.running = true;
    }

    function setPowerProfile(prof) {
        powerProfile = prof;
        Quickshell.execDetached(["powerprofilesctl", "set", prof]);
    }

    function killProcess(pid, force) {
        Quickshell.execDetached(["kill", force ? "-9" : "-15", String(pid)]);
        psProc.running = true;
    }

    Process {
        id: wifiListProc
        command: ["nmcli", "-t", "-f", "IN-USE,SSID,SIGNAL,SECURITY", "dev", "wifi", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.wifiScanning = false;
                const seen = {};
                const list = [];
                for (const raw of text.trim().split("\n")) {
                    if (!raw) continue;
                    const parts = raw.split(":");
                    if (parts.length < 4) continue;
                    const active = parts[0] === "*";
                    const sec = parts[parts.length - 1];
                    const sig = parseInt(parts[parts.length - 2] || "0") || 0;
                    const ssid = parts.slice(1, parts.length - 2).join(":");
                    if (!ssid || seen[ssid]) continue;
                    seen[ssid] = true;
                    list.push({ ssid, signal: sig, active, secured: sec !== "" && sec !== "--" });
                }
                list.sort((a, b) => (b.active - a.active) || (b.signal - a.signal));
                root.wifiNetworks = list.slice(0, 10);
            }
        }
    }

    Process {
        id: wifiConnectProc
        stdout: StdioCollector {
            onStreamFinished: {
                root.wifiConnectingSsid = "";
                root.wifiError = "";
                wifiStatusProc.running = true;
                wifiListProc.running = true;
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                if (text.trim()) {
                    root.wifiConnectingSsid = "";
                    root.wifiError = text.trim();
                }
            }
        }
    }

    function refreshWifiList(rescan) {
        if (rescan) {
            wifiScanning = true;
            wifiListProc.command = ["nmcli", "-t", "-f", "IN-USE,SSID,SIGNAL,SECURITY", "dev", "wifi", "list", "--rescan", "yes"];
        } else {
            wifiListProc.command = ["nmcli", "-t", "-f", "IN-USE,SSID,SIGNAL,SECURITY", "dev", "wifi", "list"];
        }
        wifiListProc.running = true;
    }

    function connectWifi(ssid, password) {
        wifiError = "";
        wifiConnectingSsid = ssid;
        if (password && password.length > 0)
            wifiConnectProc.command = ["nmcli", "dev", "wifi", "connect", ssid, "password", password];
        else
            wifiConnectProc.command = ["nmcli", "dev", "wifi", "connect", ssid];
        wifiConnectProc.running = true;
    }

    function toggleBtDiscovery() {
        const adapter = Bluetooth.defaultAdapter;
        if (adapter) adapter.discovering = !adapter.discovering;
    }

    function toggleBtDevice(dev) {
        if (!dev) return;
        if (dev.connected) dev.disconnect();
        else dev.connect();
    }

    function setLanguage(imeName) {
        Quickshell.execDetached(["fcitx5-remote", "-s", imeName]);
        langProc.running = true;
    }

    function toggleWifi() {
        Quickshell.execDetached(["nmcli", "radio", "wifi", wifiEnabled ? "off" : "on"]);
        wifiStatusProc.running = true;
    }

    function toggleBluetooth() {
        const adapter = Bluetooth.defaultAdapter;
        if (adapter) adapter.enabled = !adapter.enabled;
    }

    function cycleLanguage() {
        Quickshell.execDetached(["sh", "-c", `${Quickshell.env("HOME")}/.config/tymeconfig/scripts/language.sh next`]);
        langProc.running = true;
    }

    Timer {
        interval: 2000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refreshFast()
    }

    Timer {
        interval: 4000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refreshSlow()
    }
}
