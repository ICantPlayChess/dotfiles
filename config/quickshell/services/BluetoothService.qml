pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth

// BluetoothService

Singleton {
    id: root

    readonly property var adapter: Bluetooth.defaultAdapter

    readonly property bool available: root.adapter !== null

    readonly property bool powered: root.adapter ? root.adapter.enabled : false

    readonly property bool discovering: root.adapter ? root.adapter.discovering : false

    property bool fastPoll: false

    property string lastError: ""

    // Desktop notifications

    property var lastConnected: []
    property bool btPrimed: false

    property bool lastPowered: false
    property bool poweredPrimed: false

    // Fire and forget. One shared Process dropped the second notification
    // whenever two devices changed state in the same instant.
    function notify(summary, body, icon, urgency) {
        Quickshell.execDetached(["notify-send", "-a", "Bluetooth", "-i", icon, "-u", urgency, summary, body]);
    }

    function connectedAddresses() {
        const out = [];

        for (const d of root.allDevices)
            if (d && d.connected && d.address)
                out.push(String(d.address));

        return out;
    }

    function syncDeviceNotifications() {
        const now = root.connectedAddresses();
        const prev = root.lastConnected;

        // Devices arrive asynchronously after the adapter appears, so the first pass is bookkeeping only.
        if (!root.btPrimed) {
            root.btPrimed = true;
            root.lastConnected = now;
            return;
        }

        const settled = [];
        for (const addr of now) {
            const dev = root.deviceByAddress(addr);
            // Ignore transient connections while BlueZ is still actively pairing.
            if (dev && dev.pairing === true)
                continue;
            settled.push(addr);
            if (prev.indexOf(addr) === -1)
                root.notify(root.displayName(dev), "Connected", "bluetooth-active", "low");
        }

        for (const addr of prev)
            if (now.indexOf(addr) === -1) {
                const gone = root.deviceByAddress(addr);
                root.notify(gone ? root.displayName(gone) : addr, "Disconnected", "bluetooth-disabled", "normal");
                root.clearAudioCheckState(addr);
            }

        root.lastConnected = settled;
    }

    // Audio sink registration guard (strictly skips HID devices and pairing/transient states)

    property var pendingAudioChecks: ({})
    property var audioCheckedForConn: ({})
    property var wpRestartedForConn: ({})
    property string activeAudioCheckAddr: ""
    property double lastWpRestartMs: 0
    readonly property int audioStabilityDelayMs: 6000

    function normalizeBtMac(addr) {
        return String(addr || "").trim().toUpperCase().replace(/:/g, "_");
    }

    function isHidIcon(rawIcon) {
        const icon = String(rawIcon || "").toLowerCase();
        return icon.indexOf("input-") === 0
            || icon.indexOf("keyboard") !== -1
            || icon.indexOf("mouse") !== -1
            || icon.indexOf("joypad") !== -1
            || icon.indexOf("gaming") !== -1;
    }

    function isAudioIcon(rawIcon) {
        const icon = String(rawIcon || "").toLowerCase();
        return icon.indexOf("audio-") === 0
            || icon.indexOf("headset") !== -1
            || icon.indexOf("headphone") !== -1
            || icon.indexOf("speaker") !== -1;
    }

    function isDeviceReadyForAudioCheck(dev) {
        if (!dev)
            return false;
        if (dev.pairing === true)
            return false;
        if (dev.paired !== true)
            return false;
        if (dev.connected !== true)
            return false;
        if (dev.state !== undefined && dev.state !== BluetoothDeviceState.Connected)
            return false;
        return true;
    }

    // Returns "audio", "hid", or "unknown" from `bluetoothctl info` stdout.
    function classifyDeviceInfo(text) {
        const raw = String(text || "");
        const lower = raw.toLowerCase();

        // Explicit audio profile UUIDs: A2DP Sink (0000110b), Handsfree (0000111e)
        if (lower.indexOf("0000110b") !== -1 || lower.indexOf("0000111e") !== -1)
            return "audio";

        const iconMatch = raw.match(/^\s*Icon:\s*(\S+)/mi);
        if (iconMatch) {
            if (root.isAudioIcon(iconMatch[1]))
                return "audio";
            if (root.isHidIcon(iconMatch[1]))
                return "hid";
        }

        // Bluetooth Major Device Class 0x0400 = Audio/Video
        const classMatch = raw.match(/^\s*Class:\s*(0x[0-9a-f]+)/mi);
        if (classMatch) {
            const cls = parseInt(classMatch[1], 16);
            if (!isNaN(cls) && (cls & 0x001f00) === 0x000400)
                return "audio";
        }

        // HID over GATT (00001812) or Classic HID (00001124) with no audio indicators
        if (lower.indexOf("00001812") !== -1 || lower.indexOf("00001124") !== -1)
            return "hid";

        return "unknown";
    }

    function setAudioCheckEntry(addr, entry) {
        const next = Object.assign({}, root.pendingAudioChecks);
        if (entry)
            next[addr] = entry;
        else
            delete next[addr];
        root.pendingAudioChecks = next;
        audioCheckTimer.running = Object.keys(next).length > 0;
    }

    function markAudioChecked(addr) {
        const next = Object.assign({}, root.audioCheckedForConn);
        next[addr] = true;
        root.audioCheckedForConn = next;
    }

    function markWpRestarted(addr) {
        const next = Object.assign({}, root.wpRestartedForConn);
        next[addr] = true;
        root.wpRestartedForConn = next;
    }

    function clearAudioCheckState(addr) {
        if (!addr)
            return;
        if (root.pendingAudioChecks[addr])
            root.setAudioCheckEntry(addr, null);
        if (root.audioCheckedForConn[addr]) {
            const nextChecked = Object.assign({}, root.audioCheckedForConn);
            delete nextChecked[addr];
            root.audioCheckedForConn = nextChecked;
        }
        if (root.wpRestartedForConn[addr]) {
            const nextRestart = Object.assign({}, root.wpRestartedForConn);
            delete nextRestart[addr];
            root.wpRestartedForConn = nextRestart;
        }
    }

    function syncAudioChecks() {
        if (!root.btPrimed)
            return;

        const readyNow = {};
        for (const d of root.allDevices) {
            if (!d || !d.address)
                continue;
            const addr = String(d.address);

            if (!root.isDeviceReadyForAudioCheck(d))
                continue;

            readyNow[addr] = true;

            // Never inspect or restart audio services for keyboards/mice.
            if (root.isHidIcon(d.icon))
                continue;

            if (root.audioCheckedForConn[addr] || root.pendingAudioChecks[addr])
                continue;

            root.setAudioCheckEntry(addr, {
                stage: root.isAudioIcon(d.icon) ? "check" : "probe",
                dueAt: Date.now() + root.audioStabilityDelayMs,
                mac: root.normalizeBtMac(addr),
                attempts: 0
            });
        }

        // Cancel pending checks and reset per-connection flags once no longer stably paired+connected.
        const known = Object.assign({}, root.pendingAudioChecks, root.audioCheckedForConn, root.wpRestartedForConn);
        for (const addr in known) {
            if (!readyNow[addr])
                root.clearAudioCheckState(addr);
        }
    }

    function processAudioChecks() {
        if (audioProbeProc.running || audioInspectProc.running || audioFixProc.running)
            return;

        const keys = Object.keys(root.pendingAudioChecks);
        if (keys.length === 0) {
            audioCheckTimer.running = false;
            return;
        }

        const now = Date.now();
        for (let i = 0; i < keys.length; i++) {
            const addr = keys[i];
            const entry = root.pendingAudioChecks[addr];
            const dev = root.deviceByAddress(addr);

            // Abort immediately if pairing resumed, unpaired, or disconnected during the 6s stability window.
            if (!root.isDeviceReadyForAudioCheck(dev)) {
                root.clearAudioCheckState(addr);
                continue;
            }

            if (entry.dueAt > now)
                continue;

            root.activeAudioCheckAddr = addr;
            if (entry.stage === "probe") {
                audioProbeProc.command = ["bluetoothctl", "info", addr];
                audioProbeProc.running = true;
            } else {
                audioInspectProc.command = ["sh", "-c", "printf '%s\\n' '---SINKS---'; pactl list sinks short; printf '%s\\n' '---CARDS---'; pactl list cards short"];
                audioInspectProc.running = true;
            }
            return;
        }
    }

    property Timer audioCheckTimer: Timer {
        interval: 500
        running: false
        repeat: true
        onTriggered: root.processAudioChecks()
    }

    property Process audioProbeProc: Process {
        stdout: StdioCollector {
            onStreamFinished: {
                const addr = root.activeAudioCheckAddr;
                root.activeAudioCheckAddr = "";
                const entry = root.pendingAudioChecks[addr];
                if (!entry)
                    return;

                const dev = root.deviceByAddress(addr);
                if (!root.isDeviceReadyForAudioCheck(dev)) {
                    root.clearAudioCheckState(addr);
                    return;
                }

                const kind = root.classifyDeviceInfo(this.text);
                if (kind === "audio") {
                    // Already waited the full 6s continuous stability window.
                    root.setAudioCheckEntry(addr, {
                        stage: "check",
                        dueAt: Date.now(),
                        mac: entry.mac,
                        attempts: 0
                    });
                } else {
                    root.markAudioChecked(addr);
                    root.setAudioCheckEntry(addr, null);
                }
            }
        }
    }

    property Process audioInspectProc: Process {
        stdout: StdioCollector {
            onStreamFinished: {
                const addr = root.activeAudioCheckAddr;
                root.activeAudioCheckAddr = "";
                const entry = root.pendingAudioChecks[addr];
                if (!entry)
                    return;

                const dev = root.deviceByAddress(addr);
                if (!root.isDeviceReadyForAudioCheck(dev)) {
                    root.clearAudioCheckState(addr);
                    return;
                }

                const raw = String(this.text || "");
                const parts = raw.split("---CARDS---");
                const sinksText = (parts[0] || "").toUpperCase();
                const cardsText = (parts[1] || "").toUpperCase();
                const mac = entry.mac;

                // Sink already registered with PipeWire/WirePlumber.
                if (sinksText.indexOf("BLUEZ_OUTPUT." + mac) !== -1) {
                    root.markAudioChecked(addr);
                    root.setAudioCheckEntry(addr, null);
                    return;
                }

                const cardName = "bluez_card." + mac;
                const hasCard = cardsText.indexOf("BLUEZ_CARD." + mac) !== -1;

                if (entry.attempts === 0) {
                    if (hasCard) {
                        // Targeted profile retry only — never triggers BlueZ pairing/reconnect loops.
                        audioFixProc.command = [
                            "sh", "-c",
                            "pactl set-card-profile \"$1\" a2dp-sink 2>/dev/null || pactl set-card-profile \"$1\" a2dp-sink-sbc 2>/dev/null || pactl set-card-profile \"$1\" a2dp-sink-sbc_xq 2>/dev/null || true",
                            "_", cardName
                        ];
                        audioFixProc.running = true;
                    }
                    // Give WirePlumber one extra 3s window after the retry (or absent card) before one-shot fallback.
                    root.setAudioCheckEntry(addr, {
                        stage: "check",
                        dueAt: Date.now() + 3000,
                        mac: mac,
                        attempts: 1
                    });
                    return;
                }

                // One-shot fallback per connection: restart WirePlumber only (never PipeWire), with 60s cooldown.
                const now = Date.now();
                if (!root.wpRestartedForConn[addr] && now - root.lastWpRestartMs > 60000) {
                    root.markWpRestarted(addr);
                    root.lastWpRestartMs = now;
                    audioFixProc.command = ["systemctl", "--user", "restart", "wireplumber"];
                    audioFixProc.running = true;
                }
                root.markAudioChecked(addr);
                root.setAudioCheckEntry(addr, null);
            }
        }
    }

    property Process audioFixProc: Process {
        stdout: StdioCollector {}
        stderr: StdioCollector {}
    }

    readonly property string audioReadyKey: {
        const parts = [];
        for (const d of root.allDevices)
            if (d && d.address && root.isDeviceReadyForAudioCheck(d))
                parts.push(String(d.address));
        parts.sort();
        return parts.join(",");
    }

    onAudioReadyKeyChanged: root.syncAudioChecks()

    onPoweredChanged: {
        if (!root.poweredPrimed) {
            root.poweredPrimed = true;
            root.lastPowered = root.powered;
            return;
        }

        if (root.powered === root.lastPowered)
            return;

        root.lastPowered = root.powered;

        if (root.powered)
            root.notify("Bluetooth on", "Adapter powered on", "bluetooth-active", "low");
        else
            root.notify("Bluetooth off", "Adapter powered off", "bluetooth-disabled", "low");
    }

    // Address of a device with an operation in flight
    property string pendingAddress: ""

    property ListModel deviceModel: ListModel {}

    // Raw device list from the binding

    readonly property var allDevices: {
        if (!Bluetooth.devices)
            return [];

        const src = Bluetooth.devices.values ? Bluetooth.devices.values : [];

        return src;
    }

    readonly property int connectedCount: {
        let n = 0;

        for (const d of root.allDevices)
            if (d && d.connected)
                n++;

        return n;
    }

    readonly property string primaryLabel: {
        for (const d of root.allDevices)
            if (d && d.connected)
                return root.displayName(d);

        if (!root.powered)
            return "Bluetooth off";

        return "Not connected";
    }

    // Helpers

    function displayName(dev) {
        if (!dev)
            return "Unknown";

        if (dev.alias && dev.alias !== "")
            return dev.alias;

        if (dev.name && dev.name !== "")
            return dev.name;

        if (dev.deviceName && dev.deviceName !== "")
            return dev.deviceName;

        return dev.address ? dev.address : "Unknown";
    }

    function iconFor(dev) {
        const raw = dev && dev.icon ? String(dev.icon) : "";

        if (raw.indexOf("headset") !== -1)
            return "\udb81\udcd0";
        if (raw.indexOf("headphone") !== -1)
            return "\udb81\udcd0";
        if (raw.indexOf("audio") !== -1)
            return "\udb81\udd8f";
        if (raw.indexOf("speaker") !== -1)
            return "\udb81\udd8f";
        if (raw.indexOf("phone") !== -1)
            return "\udb80\udcb6";
        if (raw.indexOf("mouse") !== -1)
            return "\udb80\udf7c";
        if (raw.indexOf("keyboard") !== -1)
            return "\udb80\udf0c";
        if (raw.indexOf("gaming") !== -1)
            return "\udb81\udd8b";
        if (raw.indexOf("joypad") !== -1)
            return "\udb81\udd8b";
        if (raw.indexOf("computer") !== -1)
            return "\udb80\udf79";
        if (raw.indexOf("printer") !== -1)
            return "\udb80\udeb7";
        if (raw.indexOf("camera") !== -1)
            return "\udb80\udd00";
        if (raw.indexOf("watch") !== -1)
            return "\udb81\udd71";
        if (raw.indexOf("display") !== -1)
            return "\udb80\udf79";

        return "\udb80\udcaf";
    }

    function stateLabel(dev) {
        if (!dev)
            return "";

        if (root.pendingAddress === dev.address)
            return "Working\u2026";

        if (dev.connected)
            return dev.batteryAvailable ? "Connected · " + Math.round(dev.battery * 100) + "%" : "Connected";

        if (dev.paired || dev.bonded)
            return dev.trusted ? "Paired · Trusted" : "Paired";

        return "Available";
    }

    function deviceByAddress(addr) {
        for (const d of root.allDevices)
            if (d && d.address === addr)
                return d;

        return null;
    }

    function rank(dev) {
        if (!dev)
            return 3;
        if (dev.connected)
            return 0;
        if (dev.paired || dev.bonded)
            return 1;
        return 2;
    }

    // ------------------------------------------------------------
    // Model sync (keeps delegates stable => real animations)
    // ------------------------------------------------------------

    function rebuildModel() {
        const list = [];

        for (const d of root.allDevices) {
            if (!d || !d.address)
                continue;
            list.push({
                address: String(d.address),
                deviceName: root.displayName(d),
                deviceIcon: root.iconFor(d),
                stateText: root.stateLabel(d),
                connected: d.connected === true,
                paired: (d.paired === true) || (d.bonded === true),
                trusted: d.trusted === true,
                blocked: d.blocked === true,
                battery: d.batteryAvailable ? Math.round(d.battery * 100) : -1
            });
        }

        list.sort(function (a, b) {
            const da = root.deviceByAddress(a.address);
            const db = root.deviceByAddress(b.address);

            const ra = root.rank(da);
            const rb = root.rank(db);

            if (ra !== rb)
                return ra - rb;

            return a.deviceName.localeCompare(b.deviceName);
        });

        // Remove vanished
        for (let i = root.deviceModel.count - 1; i >= 0; i--) {
            const addr = root.deviceModel.get(i).address;
            let keep = false;

            for (let j = 0; j < list.length; j++) {
                if (list[j].address === addr) {
                    keep = true;
                    break;
                }
            }

            if (!keep)
                root.deviceModel.remove(i);
        }

        // Insert / update / move
        for (let j = 0; j < list.length; j++) {
            const item = list[j];
            let found = -1;

            for (let i = 0; i < root.deviceModel.count; i++) {
                if (root.deviceModel.get(i).address === item.address) {
                    found = i;
                    break;
                }
            }

            if (found === -1) {
                root.deviceModel.insert(Math.min(j, root.deviceModel.count), item);
            } else {
                if (found !== j)
                    root.deviceModel.move(found, j, 1);

                root.deviceModel.set(j, item);
            }
        }
    }

    // Rebuild first so deviceByAddress() can resolve names for anything that just appeared, then diff for notifications.
    onAllDevicesChanged: {
        root.rebuildModel();
        root.syncDeviceNotifications();
    }

    readonly property string connectedKey: {
        const parts = [];

        for (const d of root.allDevices)
            if (d && d.connected && d.address)
                parts.push(String(d.address));

        return parts.join(",");
    }

    onConnectedKeyChanged: {
        root.rebuildModel();
        root.syncDeviceNotifications();
    }

    property Timer syncTimer: Timer {
        interval: root.fastPoll ? 800 : 30000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.rebuildModel()
    }

    // bluetoothctl fallback

    property Process ctlProc: Process {
        stdout: StdioCollector {}
        stderr: StdioCollector {}
    }

    function btctl(args) {
        ctlProc.running = false;
        ctlProc.command = ["bluetoothctl"].concat(args);
        ctlProc.running = true;
    }

    // Public API

    function setPowered(on) {
        if (root.adapter) {
            root.adapter.enabled = on;
            return;
        }

        root.btctl(["power", on ? "on" : "off"]);
    }

    function togglePowered() {
        root.setPowered(!root.powered);
    }

    function setDiscovering(on) {
        if (root.adapter) {
            root.adapter.discovering = on;
            return;
        }

        root.btctl(["scan", on ? "on" : "off"]);
    }

    function toggleDiscovering() {
        root.setDiscovering(!root.discovering);
    }

    function setDiscoverable(on) {
        if (root.adapter)
            root.adapter.discoverable = on;
        else
            root.btctl(["discoverable", on ? "on" : "off"]);
    }

    function connectDevice(addr) {
        const dev = root.deviceByAddress(addr);
        root.pendingAddress = addr;
        clearPending.restart();

        if (dev && typeof dev.connect === "function") {
            dev.connect();
            return;
        }

        root.btctl(["connect", addr]);
    }

    function disconnectDevice(addr) {
        const dev = root.deviceByAddress(addr);
        root.pendingAddress = addr;
        clearPending.restart();

        if (dev && typeof dev.disconnect === "function") {
            dev.disconnect();
            return;
        }

        root.btctl(["disconnect", addr]);
    }

    function toggleDevice(addr) {
        const dev = root.deviceByAddress(addr);

        if (dev && dev.connected)
            root.disconnectDevice(addr);
        else
            root.connectDevice(addr);
    }

    function pairDevice(addr) {
        const dev = root.deviceByAddress(addr);
        root.pendingAddress = addr;
        clearPending.restart();

        if (dev && typeof dev.pair === "function") {
            dev.pair();
            return;
        }

        root.btctl(["pair", addr]);
    }

    function forgetDevice(addr) {
        const dev = root.deviceByAddress(addr);

        if (dev && typeof dev.forget === "function") {
            dev.forget();
        } else {
            root.btctl(["remove", addr]);
        }

        root.rebuildModel();
    }

    function setTrusted(addr, on) {
        const dev = root.deviceByAddress(addr);

        if (dev && dev.trusted !== undefined) {
            dev.trusted = on;
            root.rebuildModel();
            return;
        }

        root.btctl([on ? "trust" : "untrust", addr]);
    }

    function setBlocked(addr, on) {
        const dev = root.deviceByAddress(addr);

        if (dev && dev.blocked !== undefined) {
            dev.blocked = on;
            root.rebuildModel();
            return;
        }

        root.btctl([on ? "block" : "unblock", addr]);
    }

    function openManager() {
        Quickshell.execDetached(["blueman-manager"]);
    }

    property Timer clearPending: Timer {
        interval: 6000
        repeat: false
        onTriggered: root.pendingAddress = ""
    }
}
