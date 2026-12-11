pragma Singleton

import QtQuick

import Quickshell
import Quickshell.Io

// SystemStatsService
//
// Polls lightweight Linux /proc, /sys, df, and ps metrics on demand.

Singleton {
    id: root

    property bool active: false
    property bool detailed: false

    property int cpuPercent: 0
    property real cpuFreqGhz: 0
    property int cpuTempC: 0

    property int ramPercent: 0
    property real ramUsedGb: 0
    property real ramTotalGb: 0

    property int swapPercent: 0
    property real swapUsedGb: 0
    property real swapTotalGb: 0

    property bool gpuAvailable: false
    property int gpuPercent: 0
    property int gpuTempC: 0

    property int diskPercent: 0
    property real diskUsedGb: 0
    property real diskTotalGb: 0

    property string uptimeText: "0m"
    property var topProcesses: []

    property real _prevTotal: 0
    property real _prevIdle: 0

    onActiveChanged: {
        if (root.active)
            root.poll();
    }

    onDetailedChanged: {
        if (root.active && root.detailed)
            root.poll();
    }

    Timer {
        interval: 2000
        repeat: true
        running: root.active
        onTriggered: root.poll()
    }

    function poll() {
        if (probe.running)
            return;
        probe.running = true;
    }

    Process {
        id: probe

        command: [
            "sh",
            "-c",
            "head -n 1 /proc/stat; " +
            "awk '/^(MemTotal|MemAvailable|SwapTotal|SwapFree):/ {print $1, $2}' /proc/meminfo; " +
            "awk '/^cpu MHz/ {sum+=$4; n++} END {if (n>0) printf \"FREQ %.2f\\n\", sum/n/1000}' /proc/cpuinfo; " +
            "for z in /sys/class/thermal/thermal_zone*; do " +
            "  t=$(cat \"$z/type\" 2>/dev/null); v=$(cat \"$z/temp\" 2>/dev/null); " +
            "  [ -n \"$t\" ] && [ -n \"$v\" ] && echo \"TEMP $t $v\"; " +
            "done; " +
            "if command -v nvidia-smi >/dev/null 2>&1; then " +
            "  nvidia-smi --query-gpu=utilization.gpu,temperature.gpu --format=csv,noheader,nounits 2>/dev/null | head -n 1 | awk -F',' '{printf \"GPU %s %s\\n\", $1, $2}'; " +
            "else " +
            "  for g in /sys/class/drm/card*/device/gpu_busy_percent; do " +
            "    [ -r \"$g\" ] && echo \"GPU $(cat \"$g\" 2>/dev/null) 0\" && break; " +
            "  done; " +
            "fi; " +
            "df -B1 / | awk 'NR==2 {printf \"DISK %s %s\\n\", $3, $2}'; " +
            "awk '{printf \"UP %d\\n\", int($1)}' /proc/uptime; " +
            (root.detailed ? "ps -eo comm,%cpu,%mem --sort=-%cpu --no-headers | head -n 4 | awk '{printf \"PROC %s|%s|%s\\n\", $1, $2, $3}'" : "true")
        ]

        stdout: StdioCollector {
            onStreamFinished: root.parseOutput(this.text)
        }
    }

    function parseOutput(text) {
        if (!text)
            return;

        const lines = text.split("\n");
        let memTotal = 0;
        let memAvail = 0;
        let swapTotal = 0;
        let swapFree = 0;
        let pkgTemp = 0;
        let tcpuTemp = 0;
        let anyTemp = 0;
        let gpuFound = false;
        const procs = [];

        for (let i = 0; i < lines.length; i++) {
            const line = lines[i].trim();
            if (!line)
                continue;

            if (line.startsWith("cpu ")) {
                const parts = line.split(/\s+/);
                if (parts.length >= 5) {
                    const user = Number(parts[1]) || 0;
                    const nice = Number(parts[2]) || 0;
                    const sys = Number(parts[3]) || 0;
                    const idle = Number(parts[4]) || 0;
                    const iowait = Number(parts[5]) || 0;
                    const irq = Number(parts[6]) || 0;
                    const softirq = Number(parts[7]) || 0;
                    const steal = Number(parts[8]) || 0;
                    const total = user + nice + sys + idle + iowait + irq + softirq + steal;
                    const idleAll = idle + iowait;

                    if (root._prevTotal > 0 && total > root._prevTotal) {
                        const dt = total - root._prevTotal;
                        const di = idleAll - root._prevIdle;
                        root.cpuPercent = Math.max(0, Math.min(100, Math.round(((dt - di) / dt) * 100)));
                    }
                    root._prevTotal = total;
                    root._prevIdle = idleAll;
                }
            } else if (line.startsWith("MemTotal:")) {
                memTotal = Number(line.split(/\s+/)[1]) || 0;
            } else if (line.startsWith("MemAvailable:")) {
                memAvail = Number(line.split(/\s+/)[1]) || 0;
            } else if (line.startsWith("SwapTotal:")) {
                swapTotal = Number(line.split(/\s+/)[1]) || 0;
            } else if (line.startsWith("SwapFree:")) {
                swapFree = Number(line.split(/\s+/)[1]) || 0;
            } else if (line.startsWith("FREQ ")) {
                root.cpuFreqGhz = Number(line.split(/\s+/)[1]) || 0;
            } else if (line.startsWith("TEMP ")) {
                const p = line.split(/\s+/);
                const tname = p[1] || "";
                const tval = Math.round((Number(p[2]) || 0) / 1000);
                if (tname === "x86_pkg_temp")
                    pkgTemp = tval;
                else if (tname === "TCPU")
                    tcpuTemp = tval;
                else if (anyTemp === 0 && tval > 0)
                    anyTemp = tval;
            } else if (line.startsWith("GPU ")) {
                const p = line.split(/\s+/);
                gpuFound = true;
                root.gpuPercent = Math.round(Number(p[1]) || 0);
                root.gpuTempC = Math.round(Number(p[2]) || 0);
            } else if (line.startsWith("DISK ")) {
                const p = line.split(/\s+/);
                const used = Number(p[1]) || 0;
                const total = Number(p[2]) || 0;
                const gb = 1024 * 1024 * 1024;
                root.diskUsedGb = used / gb;
                root.diskTotalGb = total / gb;
                root.diskPercent = total > 0 ? Math.round((used / total) * 100) : 0;
            } else if (line.startsWith("UP ")) {
                const sec = Number(line.split(/\s+/)[1]) || 0;
                const d = Math.floor(sec / 86400);
                const h = Math.floor((sec % 86400) / 3600);
                const m = Math.floor((sec % 3600) / 60);
                root.uptimeText = (d > 0 ? d + "d " : "") + (h > 0 || d > 0 ? h + "h " : "") + m + "m";
            } else if (line.startsWith("PROC ")) {
                const raw = line.substring(5).split("|");
                if (raw.length === 3) {
                    procs.push({
                        "name": raw[0],
                        "cpu": raw[1],
                        "mem": raw[2]
                    });
                }
            }
        }

        if (memTotal > 0) {
            const usedKb = Math.max(0, memTotal - memAvail);
            root.ramUsedGb = usedKb / (1024 * 1024);
            root.ramTotalGb = memTotal / (1024 * 1024);
            root.ramPercent = Math.round((usedKb / memTotal) * 100);
        }

        if (swapTotal > 0) {
            const sUsedKb = Math.max(0, swapTotal - swapFree);
            root.swapUsedGb = sUsedKb / (1024 * 1024);
            root.swapTotalGb = swapTotal / (1024 * 1024);
            root.swapPercent = Math.round((sUsedKb / swapTotal) * 100);
        } else {
            root.swapTotalGb = 0;
            root.swapUsedGb = 0;
            root.swapPercent = 0;
        }

        root.cpuTempC = pkgTemp > 0 ? pkgTemp : (tcpuTemp > 0 ? tcpuTemp : anyTemp);
        root.gpuAvailable = gpuFound;
        if (root.detailed)
            root.topProcesses = procs;
    }
}
