pragma Singleton

import QtQuick
import Quickshell.Io

// Sunflower Multi-Timer & Pomodoro Service

QtObject {
    id: root

    // "timer" | "pomodoro"
    property string mode: "timer"

    // Draft inputs for new normal timers
    property int timerMinutes: 10
    property string timerMessage: ""

    // Concurrent normal timers:
    // [{ id, number, label, durationSeconds, remainingSeconds, running, completed }]
    property int _nextTimerId: 1
    property var timers: []

    readonly property int runningTimerCount: {
        let count = 0
        const list = root.timers
        for (let i = 0; i < list.length; i++) {
            if (list[i].running && !list[i].completed)
                count += 1
        }
        return count
    }

    // Independent Pomodoro session state
    property int focusMinutes: 25
    property int restMinutes: 5
    property int totalCycles: 4
    property int currentCycle: 1

    // "idle" | "focus" | "rest" | "done"
    property string pomodoroPhase: "idle"
    property bool pomodoroRunning: false
    property int pomodoroRemaining: 25 * 60
    property int pomodoroTotal: 25 * 60

    readonly property bool pomodoroActive: root.pomodoroPhase === "focus" || root.pomodoroPhase === "rest"
    readonly property bool showProgressBar: root.pomodoroActive

    readonly property real progress: root.pomodoroTotal > 0
        ? Math.max(0.0, Math.min(1.0, 1.0 - (root.pomodoroRemaining / root.pomodoroTotal)))
        : 0.0

    // Completion alert queue: [{ kind: "timer" | "pomodoro", timerId: int, message: string }]
    property var activeAlertQueue: []
    readonly property var currentAlert: root.activeAlertQueue.length > 0 ? root.activeAlertQueue[0] : null
    readonly property bool hasActiveAlert: root.currentAlert !== null
    readonly property string currentAlertText: root.currentAlert ? root.currentAlert.message : ""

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
    }

    function setTimerMinutes(minutes) {
        root.timerMinutes = root.clampTimer(minutes)
    }

    function setTimerMessage(msg) {
        root.timerMessage = msg !== undefined && msg !== null ? String(msg) : ""
    }

    function setFocusMinutes(minutes) {
        root.focusMinutes = root.clampFocus(minutes)
        if (root.pomodoroPhase === "idle") {
            root.pomodoroTotal = root.focusMinutes * 60
            root.pomodoroRemaining = root.pomodoroTotal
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

    function enqueueAlert(kind, timerId, message) {
        const nextQueue = root.activeAlertQueue.slice()
        nextQueue.push({
            "kind": kind,
            "timerId": timerId,
            "message": message
        })
        root.activeAlertQueue = nextQueue
        root.triggerFlash()
        root.playBell()
    }

    // Multi-timer actions

    function addTimer(minutes, label) {
        const mins = root.clampTimer(minutes !== undefined ? minutes : root.timerMinutes)
        const secs = mins * 60
        const id = root._nextTimerId
        root._nextTimerId += 1

        const cleanLabel = (label !== undefined && label !== null) ? String(label).trim() : ""
        const next = root.timers.slice()
        next.push({
            "id": id,
            "number": id,
            "label": cleanLabel,
            "durationSeconds": secs,
            "remainingSeconds": secs,
            "running": true,
            "completed": false
        })
        root.timers = next
        root.timerMessage = ""
    }

    function toggleTimerPause(id) {
        const list = root.timers
        const next = []
        let changed = false

        for (let i = 0; i < list.length; i++) {
            const t = list[i]
            if (t.id === id && !t.completed) {
                next.push({
                    "id": t.id,
                    "number": t.number,
                    "label": t.label,
                    "durationSeconds": t.durationSeconds,
                    "remainingSeconds": t.remainingSeconds,
                    "running": !t.running,
                    "completed": t.completed
                })
                changed = true
            } else {
                next.push(t)
            }
        }

        if (changed)
            root.timers = next
    }

    function removeTimer(id) {
        const list = root.timers
        const next = []
        for (let i = 0; i < list.length; i++) {
            if (list[i].id !== id)
                next.push(list[i])
        }
        root.timers = next

        // Also clear any queued alert belonging to the removed timer
        const q = root.activeAlertQueue
        const nextQ = []
        for (let i = 0; i < q.length; i++) {
            if (!(q[i].kind === "timer" && q[i].timerId === id))
                nextQ.push(q[i])
        }
        if (nextQ.length !== q.length)
            root.activeAlertQueue = nextQ
    }

    function clearCompletedTimers() {
        const list = root.timers
        const next = []
        for (let i = 0; i < list.length; i++) {
            if (!list[i].completed)
                next.push(list[i])
        }
        root.timers = next
    }

    // Pomodoro actions

    function start() {
        if (root.mode === "timer") {
            root.addTimer(root.timerMinutes, root.timerMessage)
            return
        }

        root.startPomodoro()
    }

    function startPomodoro() {
        root.flashing = false
        root.currentCycle = 1
        root.pomodoroPhase = "focus"
        root.pomodoroTotal = root.focusMinutes * 60
        root.pomodoroRemaining = root.pomodoroTotal
        root.pomodoroRunning = true
    }

    function pause() {
        if (root.pomodoroActive)
            root.pomodoroRunning = false
    }

    function resume() {
        if (root.pomodoroActive && root.pomodoroRemaining > 0)
            root.pomodoroRunning = true
    }

    function togglePause() {
        if (root.pomodoroRunning) {
            root.pause()
        } else if (root.pomodoroActive) {
            root.resume()
        } else {
            root.startPomodoro()
        }
    }

    function reset() {
        root.pomodoroRunning = false
        root.currentCycle = 1
        root.pomodoroPhase = "idle"
        root.pomodoroTotal = root.focusMinutes * 60
        root.pomodoroRemaining = root.pomodoroTotal
    }

    function advancePomodoroPhase() {
        if (root.pomodoroPhase === "focus") {
            root.pomodoroPhase = "rest"
            root.pomodoroTotal = root.restMinutes * 60
            root.pomodoroRemaining = root.pomodoroTotal
            root.pomodoroRunning = true
            root.triggerFlash()
            root.phaseTransitioned("rest")
        } else if (root.pomodoroPhase === "rest") {
            if (root.currentCycle < root.totalCycles) {
                root.currentCycle += 1
                root.pomodoroPhase = "focus"
                root.pomodoroTotal = root.focusMinutes * 60
                root.pomodoroRemaining = root.pomodoroTotal
                root.pomodoroRunning = true
                root.triggerFlash()
                root.phaseTransitioned("focus")
            } else {
                root.pomodoroPhase = "done"
                root.pomodoroRunning = false
                root.pomodoroRemaining = 0
                root.enqueueAlert("pomodoro", -1, "DONE")
                root.phaseTransitioned("done")
            }
        }
    }

    function skipPhase() {
        root.advancePomodoroPhase()
    }

    function dismissDone() {
        if (root.activeAlertQueue.length === 0)
            return

        const dismissed = root.activeAlertQueue[0]
        const nextQueue = root.activeAlertQueue.slice(1)
        root.activeAlertQueue = nextQueue

        if (dismissed.kind === "pomodoro") {
            root.reset()
        } else if (dismissed.kind === "timer") {
            root.removeTimer(dismissed.timerId)
        }
    }

    property Process bellProcess: Process {
        command: ["pw-play", "--volume", "0.45", "/usr/share/sounds/freedesktop/stereo/complete.oga"]
    }

    property Timer tickTimer: Timer {
        interval: 1000
        repeat: true
        running: (root.pomodoroRunning && root.pomodoroActive) || root.runningTimerCount > 0

        onTriggered: {
            // 1. Tick Pomodoro if active & running
            if (root.pomodoroRunning && root.pomodoroActive) {
                if (root.pomodoroRemaining > 1) {
                    root.pomodoroRemaining -= 1
                } else {
                    root.pomodoroRemaining = 0
                    root.advancePomodoroPhase()
                }
            }

            // 2. Tick all running normal timers independently
            const list = root.timers
            if (list.length === 0)
                return

            let changed = false
            const next = []

            for (let i = 0; i < list.length; i++) {
                const t = list[i]
                if (!t.running || t.completed) {
                    next.push(t)
                    continue
                }

                changed = true
                if (t.remainingSeconds > 1) {
                    next.push({
                        "id": t.id,
                        "number": t.number,
                        "label": t.label,
                        "durationSeconds": t.durationSeconds,
                        "remainingSeconds": t.remainingSeconds - 1,
                        "running": true,
                        "completed": false
                    })
                } else {
                    next.push({
                        "id": t.id,
                        "number": t.number,
                        "label": t.label,
                        "durationSeconds": t.durationSeconds,
                        "remainingSeconds": 0,
                        "running": false,
                        "completed": true
                    })
                    const msg = t.label.length > 0 ? t.label : "DONE"
                    root.enqueueAlert("timer", t.id, msg)
                }
            }

            if (changed)
                root.timers = next
        }
    }

    property Timer flashTimer: Timer {
        interval: 1250
        repeat: false
        onTriggered: root.flashing = false
    }
}
