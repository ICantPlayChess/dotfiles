pragma Singleton

import QtQuick

// Sunflower Pomodoro Timer Service

QtObject {
    id: root

    property int focusMinutes: 25
    property int restMinutes: 5
    property int totalCycles: 4
    property int currentCycle: 1

    // "idle" | "focus" | "rest" | "done"
    property string phase: "idle"
    property bool running: false
    property int remainingSeconds: 25 * 60
    property int totalSeconds: 25 * 60

    readonly property real progress: root.totalSeconds > 0
        ? Math.max(0.0, Math.min(1.0, 1.0 - (root.remainingSeconds / root.totalSeconds)))
        : 0.0

    property int flashTrigger: 0
    property bool flashing: false

    signal phaseTransitioned(string newPhase)

    function clampFocus(minutes) {
        return Math.max(5, Math.min(120, Math.round(minutes)))
    }

    function clampRest(minutes) {
        return Math.max(1, Math.min(60, Math.round(minutes)))
    }

    function clampCycles(cycles) {
        return Math.max(1, Math.min(12, Math.round(cycles)))
    }

    function setFocusMinutes(minutes) {
        root.focusMinutes = root.clampFocus(minutes)
        if (root.phase === "idle") {
            root.totalSeconds = root.focusMinutes * 60
            root.remainingSeconds = root.totalSeconds
        }
    }

    function setRestMinutes(minutes) {
        root.restMinutes = root.clampRest(minutes)
    }

    function setTotalCycles(cycles) {
        root.totalCycles = root.clampCycles(cycles)
    }

    function setPreset(focusM, restM, cycles) {
        root.setFocusMinutes(focusM)
        root.setRestMinutes(restM)
        if (cycles !== undefined)
            root.setTotalCycles(cycles)
    }

    function formattedTime(seconds) {
        const s = Math.max(0, Math.floor(seconds))
        const mins = Math.floor(s / 60)
        const secs = s % 60
        const mStr = mins < 10 ? "0" + mins : "" + mins
        const sStr = secs < 10 ? "0" + secs : "" + secs
        return mStr + ":" + sStr
    }

    function triggerFlash() {
        root.flashing = true
        root.flashTrigger += 1
        flashTimer.restart()
    }

    function start() {
        root.currentCycle = 1
        root.phase = "focus"
        root.totalSeconds = root.focusMinutes * 60
        root.remainingSeconds = root.totalSeconds
        root.running = true
        root.flashing = false
    }

    function pause() {
        if (root.phase === "focus" || root.phase === "rest")
            root.running = false
    }

    function resume() {
        if ((root.phase === "focus" || root.phase === "rest") && root.remainingSeconds > 0)
            root.running = true
    }

    function togglePause() {
        if (root.running) {
            root.pause()
        } else if (root.phase === "focus" || root.phase === "rest") {
            root.resume()
        } else {
            root.start()
        }
    }

    function reset() {
        root.running = false
        root.flashing = false
        flashTimer.stop()
        root.currentCycle = 1
        root.phase = "idle"
        root.totalSeconds = root.focusMinutes * 60
        root.remainingSeconds = root.totalSeconds
    }

    function advancePhase() {
        if (root.phase === "focus") {
            root.phase = "rest"
            root.totalSeconds = root.restMinutes * 60
            root.remainingSeconds = root.totalSeconds
            root.running = true
            root.triggerFlash()
            root.phaseTransitioned("rest")
        } else if (root.phase === "rest") {
            if (root.currentCycle < root.totalCycles) {
                root.currentCycle += 1
                root.phase = "focus"
                root.totalSeconds = root.focusMinutes * 60
                root.remainingSeconds = root.totalSeconds
                root.running = true
                root.triggerFlash()
                root.phaseTransitioned("focus")
            } else {
                root.phase = "done"
                root.running = false
                root.remainingSeconds = 0
                root.triggerFlash()
                root.phaseTransitioned("done")
            }
        }
    }

    function skipPhase() {
        root.advancePhase()
    }

    function dismissDone() {
        if (root.phase === "done")
            root.reset()
    }

    property Timer tickTimer: Timer {
        interval: 1000
        repeat: true
        running: root.running && (root.phase === "focus" || root.phase === "rest")

        onTriggered: {
            if (root.remainingSeconds > 1) {
                root.remainingSeconds -= 1
                return
            }

            root.remainingSeconds = 0
            root.advancePhase()
        }
    }

    property Timer flashTimer: Timer {
        interval: 1250
        repeat: false
        onTriggered: root.flashing = false
    }
}
