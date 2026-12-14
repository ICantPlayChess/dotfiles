pragma Singleton

import QtQuick
import Quickshell.Io

// Sunflower Timer & Pomodoro Service

QtObject {
    id: root

    // "timer" | "pomodoro"
    property string mode: "timer"

    property int timerMinutes: 10
    property string timerMessage: ""
    property int focusMinutes: 25
    property int restMinutes: 5
    property int totalCycles: 4
    property int currentCycle: 1

    // "idle" | "timer" | "focus" | "rest" | "done"
    property string phase: "idle"
    property bool running: false
    property int remainingSeconds: 10 * 60
    property int totalSeconds: 10 * 60

    readonly property bool isActivePhase: root.phase === "timer" || root.phase === "focus" || root.phase === "rest"

    // Only Pomodoro focus/rest phases show the under-pill progress bar
    readonly property bool showProgressBar: root.mode === "pomodoro" && (root.phase === "focus" || root.phase === "rest")

    readonly property real progress: root.totalSeconds > 0
        ? Math.max(0.0, Math.min(1.0, 1.0 - (root.remainingSeconds / root.totalSeconds)))
        : 0.0

    property int flashTrigger: 0
    property bool flashing: false

    signal phaseTransitioned(string newPhase)

    function clampTimer(minutes) {
        return Math.max(1, Math.min(180, Math.round(minutes)))
    }

    function clampFocus(minutes) {
        return Math.max(5, Math.min(120, Math.round(minutes)))
    }

    function clampRest(minutes) {
        return Math.max(1, Math.min(60, Math.round(minutes)))
    }

    function clampCycles(cycles) {
        return Math.max(1, Math.min(12, Math.round(cycles)))
    }

    function setMode(newMode) {
        if (newMode !== "timer" && newMode !== "pomodoro")
            return

        root.mode = newMode
        if (root.phase === "idle") {
            root.totalSeconds = (root.mode === "timer" ? root.timerMinutes : root.focusMinutes) * 60
            root.remainingSeconds = root.totalSeconds
        }
    }

    function setTimerMinutes(minutes) {
        root.timerMinutes = root.clampTimer(minutes)
        if (root.phase === "idle" && root.mode === "timer") {
            root.totalSeconds = root.timerMinutes * 60
            root.remainingSeconds = root.totalSeconds
        }
    }

    function setTimerMessage(msg) {
        root.timerMessage = msg !== undefined && msg !== null ? String(msg) : ""
    }

    function setFocusMinutes(minutes) {
        root.focusMinutes = root.clampFocus(minutes)
        if (root.phase === "idle" && root.mode === "pomodoro") {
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

    function playBell() {
        if (bellProcess.running)
            bellProcess.running = false
        bellProcess.running = true
    }

    function start() {
        root.flashing = false
        if (root.mode === "timer") {
            root.phase = "timer"
            root.totalSeconds = root.timerMinutes * 60
            root.remainingSeconds = root.totalSeconds
            root.running = true
            return
        }

        root.currentCycle = 1
        root.phase = "focus"
        root.totalSeconds = root.focusMinutes * 60
        root.remainingSeconds = root.totalSeconds
        root.running = true
    }

    function pause() {
        if (root.isActivePhase)
            root.running = false
    }

    function resume() {
        if (root.isActivePhase && root.remainingSeconds > 0)
            root.running = true
    }

    function togglePause() {
        if (root.running) {
            root.pause()
        } else if (root.isActivePhase) {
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
        root.totalSeconds = (root.mode === "timer" ? root.timerMinutes : root.focusMinutes) * 60
        root.remainingSeconds = root.totalSeconds
    }

    function advancePhase() {
        if (root.phase === "timer") {
            root.phase = "done"
            root.running = false
            root.remainingSeconds = 0
            root.triggerFlash()
            root.playBell()
            root.phaseTransitioned("done")
        } else if (root.phase === "focus") {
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
                root.playBell()
                root.phaseTransitioned("done")
            }
        }
    }

    function skipPhase() {
        if (root.mode === "pomodoro")
            root.advancePhase()
    }

    function dismissDone() {
        if (root.phase === "done") {
            root.timerMessage = ""
            root.reset()
        }
    }

    property Process bellProcess: Process {
        command: ["pw-play", "--volume", "0.45", "/usr/share/sounds/freedesktop/stereo/complete.oga"]
    }

    property Timer tickTimer: Timer {
        interval: 1000
        repeat: true
        running: root.running && root.isActivePhase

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
