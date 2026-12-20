import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.Core.Services
pragma Singleton

// Multi-monitor awareness for the shell.
//
// The bar itself is created once per screen from MonitorService.barScreens.
// Menus (dashboard, control center, drawers, ...) are global singletons in
// AppState, so only ONE screen may render them: the "active" screen. A bar
// click on a screen makes it active; keyboard/IPC opens follow the focused
// monitor.
Item {
    id: root

    readonly property var screens: Quickshell.screens ? Quickshell.screens : []

    // Monitor the compositor currently has keyboard focus on.
    readonly property string focusedScreenName: {
        if (CompositorService.isHyprland)
            return (Hyprland.focusedMonitor && Hyprland.focusedMonitor.name) ? Hyprland.focusedMonitor.name : "";

        if (CompositorService.isNiri)
            return NiriService.focusedOutput || "";

        return BspwmService.focusedMonitor || "";
    }

    // A bar click stamps the screen it happened on; AppState consumes the
    // stamp when a widget is opened so the menu appears under the cursor
    // instead of following the keyboard focus. The stamp expires so a stale
    // hover never hijacks a later keybind.
    property string _pointerScreen: ""
    property double _pointerStamp: 0

    function notePointerScreen(name) {
        if (!name)
            return ;

        _pointerScreen = name;
        _pointerStamp = Date.now();
    }

    function clearPointerScreen() {
        _pointerScreen = "";
        _pointerStamp = 0;
    }

    function takePointerScreen() {
        if (_pointerScreen === "" || Date.now() - _pointerStamp > 3000)
            return "";

        const name = _pointerScreen;
        _pointerScreen = "";
        return name;
    }

    function screenByName(name) {
        if (!name)
            return null;

        for (let i = 0; i < root.screens.length; i++) {
            if (root.screens[i] && root.screens[i].name === name)
                return root.screens[i];
        }
        return null;
    }

    // Shared selector for "all" / "focused" / "list" monitor settings.
    // `base` restricts the candidates (e.g. popups only on shell monitors).
    // A focused target outside `base` and an empty list fall back to the
    // first candidate so the user is never left without a target.
    function screensForMode(mode, wantedList, base) {
        const candidates = (base && base.length > 0) ? base : root.screens;
        if (candidates.length <= 1)
            return candidates;

        if (mode === "focused") {
            const target = root.screenByName(root.focusedScreenName);
            if (target && candidates.indexOf(target) !== -1)
                return [target];

            return [candidates[0]];
        }
        if (mode === "list") {
            const wanted = wantedList || [];
            let out = [];
            for (let i = 0; i < candidates.length; i++) {
                if (wanted.indexOf(candidates[i].name) !== -1)
                    out.push(candidates[i]);
            }
            return out.length > 0 ? out : [candidates[0]];
        }
        return candidates;
    }

    // Screens that carry the shell bar according to the settings.
    readonly property var barScreens: {
        if (root.screens.length <= 1)
            return root.screens;

        return root.screensForMode(SettingsService.barMonitorsMode, SettingsService.barMonitorsList, root.screens);
    }

    // Screens that show notification popups. Only shell monitors qualify:
    // a monitor without a bar has no island surface to draw the popup on.
    readonly property var notificationScreens: root.screensForMode(SettingsService.notificationMonitorsMode, SettingsService.notificationMonitorsList, root.barScreens)

    // Screens that show the OSD (volume, brightness, caps lock, ...).
    readonly property var osdScreens: root.screensForMode(SettingsService.osdMonitorsMode, SettingsService.osdMonitorsList, root.barScreens)

    // The screen that currently owns the shell's global menu state.
    function screenIsActive(name) {
        return name !== "" && name === AppState.activeScreenName;
    }

    function screenInList(name, list) {
        if (!name)
            return false;

        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].name === name)
                return true;

        }
        return false;
    }

    function screenHasBar(name) {
        return root.screenInList(name, root.barScreens);
    }

    function screenShowsNotifications(name) {
        return root.screenInList(name, root.notificationScreens);
    }

    function screenShowsOsd(name) {
        return root.screenInList(name, root.osdScreens);
    }

    // One screen drives the shared notification lifecycle (timer, prune,
    // dismissal); the other selected screens mirror the same popup.
    function screenIsNotificationOwner(name) {
        const list = root.notificationScreens;
        return list.length > 0 && list[0] && list[0].name === name;
    }

    // Resolve which shell monitor should host a menu for a requested screen.
    // Falls back to the focused shell monitor, then to the first shell monitor,
    // so menus never target a monitor whose bar is disabled.
    function menuScreenFor(name) {
        if (name && root.screenHasBar(name))
            return name;

        const focused = root.focusedScreenName;
        if (focused && root.screenHasBar(focused))
            return focused;

        const bars = root.barScreens;
        return bars.length > 0 ? bars[0].name : (name || focused || "");
    }

}
