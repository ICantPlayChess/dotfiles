//@ pragma UseQApplication

import Quickshell
import Quickshell.Io
import Quickshell.Wayland

import "components"
import "core" as Core
import "modules"

Scope {
    id: root

    // Target the preferred external monitor (HDMI-A-1, then any non-eDP-1 display),
    // falling back to eDP-1 (or Quickshell.screens[0]) when no external monitor is connected.
    readonly property var targetScreen: {
        const screens = Quickshell.screens;
        if (!screens || screens.length === 0)
            return null;

        for (let i = 0; i < screens.length; i++) {
            if (screens[i].name === "HDMI-A-1")
                return screens[i];
        }

        for (let i = 0; i < screens.length; i++) {
            if (screens[i].name !== "eDP-1")
                return screens[i];
        }

        for (let i = 0; i < screens.length; i++) {
            if (screens[i].name === "eDP-1")
                return screens[i];
        }

        return screens[0];
    }

    readonly property bool hasTargetScreen: root.targetScreen !== null

    Bar { screen: root.targetScreen; screenAvailable: root.hasTargetScreen }
    NetworkPopup { screen: root.targetScreen; screenAvailable: root.hasTargetScreen }
    BluetoothPopup { screen: root.targetScreen; screenAvailable: root.hasTargetScreen }
    BatteryPopup { screen: root.targetScreen; screenAvailable: root.hasTargetScreen }
    AudioPopup { screen: root.targetScreen; screenAvailable: root.hasTargetScreen }
    CalendarPopup { screen: root.targetScreen; screenAvailable: root.hasTargetScreen }
    NotificationPopup { screen: root.targetScreen; screenAvailable: root.hasTargetScreen }
    PerfPopup { screen: root.targetScreen; screenAvailable: root.hasTargetScreen }
    Notifications { screen: root.targetScreen; screenAvailable: root.hasTargetScreen }
    Lock {}

    IpcHandler {
        target: "popup"

        function open(id: string): void {
            const x = root.targetScreen ? Math.round(root.targetScreen.width / 2) : 960;
            Core.PopupManager.open(id, x, Core.Theme.barMarginTop + Core.Theme.pillHeight);
        }

        function close(): void {
            Core.PopupManager.close();
        }
    }
}
