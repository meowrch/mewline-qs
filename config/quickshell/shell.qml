//@ pragma IconTheme Tela-pawlette
// Tela-pawlette only ships folder recolors and inherits Tela-circle-dracula;
// without this pragma Qt's theme lookup stops there and every standard
// -symbolic icon (Adwaita) renders as the provider's placeholder squares.
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Wayland
import qs.Core
import qs.Core.Services
import qs.Core.Windows
import qs.Modules.Bar
import qs.Modules.Bar.Styles.Convex
import qs.Modules.Bar.Styles.Gaming

ShellRoot {
    id: root

    readonly property bool isGaming: DisplayProfileService.gameModeActive
    readonly property bool isConvex: SettingsService.barStyle === "convex"

    PwObjectTracker {
        objects: [Pipewire.defaultAudioSource, Pipewire.defaultAudioSink]
    }

    IpcHandler {
        function toggle(widgetId: string) {
            AppState.toggleWidget(widgetId);
        }

        function open(widgetId: string) {
            AppState.openWidget(widgetId);
        }

        function close(widgetId: string) {
            AppState.closeWidget(widgetId);
        }

        target: "widgets"
    }

    IpcHandler {
        function esc() {
            AppState.closeAllWidgets();
        }

        target: "barscape"
    }

    IpcHandler {
        function showVolume(volume: string, isMuted: string) {
            OsdService.displayVolume(volume, isMuted);
        }

        function showMic(volume: string, isMuted: string) {
            OsdService.displayMic(volume, isMuted);
        }

        function showBrightness(percent: string) {
            OsdService.displayBrightness(percent);
        }

        function showMessage(title: string, value: string, icon: string) {
            let isMuted = (value === "OFF" || value === "Disabled" || title.indexOf("Disconnected") !== -1);
            OsdService.displayMessage(title, value, icon, !isMuted);
        }

        target: "osd"
    }

    IpcHandler {
        target: "desktop"

        function toggle(): void {
            DesktopModeService.toggle();
        }

        function enable(): void {
            DesktopModeService.setEnabled(true);
        }

        function disable(): void {
            DesktopModeService.setEnabled(false);
        }
    }

    // Shared state for the rofi control center and the desktop scripts
    // (night-light.sh, dnd-toggle.sh): they query and toggle through this
    // handler while quickshell runs, so the bar, the widget and the menu all
    // show the same answer. The state after the action is returned as "on"
    // or "off".
    IpcHandler {
        target: "controlcenter"

        function dnd(action: string): string {
            if (action === "on")
                globalNotificationService.dndEnabled = true;
            else if (action === "off")
                globalNotificationService.dndEnabled = false;
            else if (action === "toggle")
                globalNotificationService.dndEnabled = !globalNotificationService.dndEnabled;

            return globalNotificationService.dndEnabled ? "on" : "off";
        }

        function nightLight(action: string): string {
            if (action === "on")
                DisplayProfileService.nightLightActive = true;
            else if (action === "off")
                DisplayProfileService.nightLightActive = false;
            else if (action === "toggle")
                DisplayProfileService.nightLightActive = !DisplayProfileService.nightLightActive;

            return DisplayProfileService.nightLightActive ? "on" : "off";
        }
    }

    Loader {
        active: DesktopModeService.available

        sourceComponent: GlobalShortcut {
            appid: "mewline"
            name: "desktop-mode"
            description: "Toggle desktop mode"
            onPressed: DesktopModeService.toggle()
        }
    }

    NotificationService {
        id: globalNotificationService
    }

    // DND lives in NotificationService at runtime and in the settings store
    // between runs. Two one-way mirrors keep them equal without binding the
    // property, so the bar widget, the IPC handler and the prefs file agree.
    Connections {
        target: globalNotificationService

        function onDndEnabledChanged() {
            if (SettingsService.dndEnabled !== globalNotificationService.dndEnabled)
                SettingsService.dndEnabled = globalNotificationService.dndEnabled;
        }
    }

    Connections {
        target: SettingsService

        function onDndEnabledChanged() {
            if (globalNotificationService.dndEnabled !== SettingsService.dndEnabled)
                globalNotificationService.dndEnabled = SettingsService.dndEnabled;
        }
    }

    PanelWindow {
        id: barSurface

        readonly property int barHeight: BarStyleConfig.barHeight(SettingsService.barStyle)
        readonly property int barMarginTop: BarStyleConfig.barMarginTop(SettingsService.barStyle)
        readonly property int barMarginSide: BarStyleConfig.barMarginSide(SettingsService.barStyle)

        // Metrics-only surface. exclusionMode/exclusiveZone are
        // ProxyWindowBase properties and work on Wayland and X11 alike.
        // Game Mode has its own bar and exclusive zone. This metrics-only
        // surface must not reserve space on top of the gaming bar.
        exclusionMode: root.isGaming ? ExclusionMode.Ignore : ExclusionMode.Auto
        color: "transparent"
        focusable: false
        implicitHeight: !SettingsService.settingsLoaded ? 0 : (barMarginTop + barHeight)
        visible: SettingsService.settingsLoaded

        anchors {
            top: true
            left: true
            right: true
        }

        mask: Region {
        }

    }

    PanelWindow {
        id: gamingBarSurface

        exclusiveZone: root.isGaming ? Constants.gamingBarHeight : 0
        color: root.isGaming ? Theme.bg : "transparent"
        focusable: false
        implicitHeight: Constants.gamingBarHeight
        visible: SettingsService.settingsLoaded

        anchors {
            top: true
            left: true
            right: true
        }

        GamingBar {
            anchors.fill: parent
            notificationService: globalNotificationService
            visible: root.isGaming
            enabled: root.isGaming
        }

        mask: Region {
            Region {
                x: 0
                y: 0
                width: root.isGaming ? gamingBarSurface.width : 0
                height: root.isGaming ? Constants.gamingBarHeight : 0
            }

        }

    }

    // Both bar windows stay mapped while the shell runs. WlrLayershell destroys
    // its backing window when it becomes invisible, and Quickshell/Qt can crash
    // while tearing that window down, so style switches must not hide them.
    // Each window deactivates itself through its mask/content instead.
    BarOverlayWindow {
        notificationService: globalNotificationService
        barSurface: barSurface
        visible: SettingsService.settingsLoaded
    }

    ConvexDesktop {
        id: convexDesktopSurface

        notificationService: globalNotificationService
        visible: SettingsService.settingsLoaded
    }

    GamingOverlay {
        id: gamingOverlaySurface

        notificationService: globalNotificationService
    }

    ShellModules {
        id: shellModules
    }

}
