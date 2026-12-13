//@ pragma UseQApplication

import Quickshell
import Quickshell.Io
import Quickshell.Wayland

import "components"
import "core" as Core
import "modules"

Scope {
    id: root

    // Target the external monitor (HDMI-A-1 preferred, otherwise any non-eDP-1 display).
    readonly property var externalScreen: {
        const screens = Quickshell.screens;

        for (let i = 0; i < screens.length; i++) {
            if (screens[i].name === "HDMI-A-1")
                return screens[i];
        }

        for (let i = 0; i < screens.length; i++) {
            if (screens[i].name !== "eDP-1")
                return screens[i];
        }

        return null;
    }

    readonly property bool hasExternalScreen: root.externalScreen !== null

    Bar { screen: root.externalScreen; screenAvailable: root.hasExternalScreen }
    NetworkPopup { screen: root.externalScreen; screenAvailable: root.hasExternalScreen }
    BluetoothPopup { screen: root.externalScreen; screenAvailable: root.hasExternalScreen }
    BatteryPopup { screen: root.externalScreen; screenAvailable: root.hasExternalScreen }
    AudioPopup { screen: root.externalScreen; screenAvailable: root.hasExternalScreen }
    CalendarPopup { screen: root.externalScreen; screenAvailable: root.hasExternalScreen }
    NotificationPopup { screen: root.externalScreen; screenAvailable: root.hasExternalScreen }
    PerfPopup { screen: root.externalScreen; screenAvailable: root.hasExternalScreen }
    Notifications { screen: root.externalScreen; screenAvailable: root.hasExternalScreen }
    Lock {}

    IpcHandler {
        target: "popup"

        function open(id: string): void {
            Core.PopupManager.open(id, 960, Core.Theme.barMarginTop + Core.Theme.pillHeight);
        }

        function close(): void {
            Core.PopupManager.close();
        }
    }
}
