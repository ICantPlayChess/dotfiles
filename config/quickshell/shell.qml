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
            if (screens[i] && screens[i].name === "HDMI-A-1")
                return screens[i];
        }

        for (let i = 0; i < screens.length; i++) {
            if (screens[i] && screens[i].name !== "eDP-1")
                return screens[i];
        }

        for (let i = 0; i < screens.length; i++) {
            if (screens[i] && screens[i].name === "eDP-1")
                return screens[i];
        }

        return screens[0] ?? null;
    }

    onTargetScreenChanged: {
        Core.PopupManager.close();
    }

    Variants {
        id: screenUi
        model: root.targetScreen ? [root.targetScreen] : []

        Scope {
            required property var modelData

            Bar { screen: modelData; screenAvailable: true }
            NetworkPopup { screen: modelData; screenAvailable: true }
            BluetoothPopup { screen: modelData; screenAvailable: true }
            BatteryPopup { screen: modelData; screenAvailable: true }
            AudioPopup { screen: modelData; screenAvailable: true }
            CalendarPopup { screen: modelData; screenAvailable: true }
            NotificationPopup { screen: modelData; screenAvailable: true }
            PerfPopup { screen: modelData; screenAvailable: true }
            Notifications { screen: modelData; screenAvailable: true }
        }
    }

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
