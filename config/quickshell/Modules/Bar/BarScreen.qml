import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Core
import qs.Core.Services
import qs.Modules.Bar.Styles.Convex
import qs.Modules.Bar.Styles.Gaming

// Everything the shell owns on a single monitor: the bar strip, its
// exclusive zones, the bezel/drawers window and the game-mode surface.
// Instances are created per screen by the Variants block in shell.qml.
//
// Only the "active" screen (AppState.activeScreenName) hosts the shared
// menu state. Other screens keep the bar rendered but never open popups,
// so a menu opened by a keybind or a click never appears twice.
Item {
    id: root

    required property var notificationService
    // Variants injects the screen as modelData.
    property var modelData: null
    readonly property var screenInfo: modelData
    readonly property string screenName: screenInfo ? screenInfo.name : ""

    readonly property bool isGaming: DisplayProfileService.gameModeActive
    // Whether the bar is enabled on this screen (MonitorService.barScreens
    // honours the "all" / "focused" / "list" setting). Surfaces stay mapped
    // either way; a disabled screen reserves no space and shows nothing.
    readonly property bool barEnabled: MonitorService.screenHasBar(screenName)
    // True on the monitor that owns the global menu/popup state.
    readonly property bool menuHost: barEnabled && MonitorService.screenIsActive(screenName)
    // Notification popup hosting: every selected notification monitor shows
    // the popup; the first selected one drives its lifecycle.
    readonly property bool notifHost: barEnabled && MonitorService.screenShowsNotifications(screenName)
    readonly property bool notifOwner: notifHost && MonitorService.screenIsNotificationOwner(screenName)
    // OSD hosting (volume, brightness, caps lock, ...).
    readonly property bool osdHost: barEnabled && MonitorService.screenShowsOsd(screenName)

    PanelWindow {
        id: barSurface

        readonly property int barHeight: BarStyleConfig.barHeight(SettingsService.barStyle)
        readonly property int barMarginTop: BarStyleConfig.barMarginTop(SettingsService.barStyle)
        readonly property int barMarginSide: BarStyleConfig.barMarginSide(SettingsService.barStyle)

        // Metrics-only surface. exclusionMode/exclusiveZone are
        // ProxyWindowBase properties and work on Wayland and X11 alike.
        // Game Mode has its own bar and exclusive zone. This metrics-only
        // surface must not reserve space on top of the gaming bar.
        exclusionMode: (root.isGaming || !root.barEnabled) ? ExclusionMode.Ignore : ExclusionMode.Auto
        color: "transparent"
        focusable: false
        screen: root.screenInfo
        implicitHeight: !SettingsService.settingsLoaded ? 0 : (root.barEnabled ? (barMarginTop + barHeight) : 0)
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

        exclusiveZone: (root.isGaming && root.barEnabled) ? Constants.gamingBarHeight : 0
        color: (root.isGaming && root.barEnabled) ? Theme.bg : "transparent"
        focusable: false
        screen: root.screenInfo
        implicitHeight: root.barEnabled ? Constants.gamingBarHeight : 0
        visible: SettingsService.settingsLoaded

        anchors {
            top: true
            left: true
            right: true
        }

        GamingBar {
            anchors.fill: parent
            notificationService: root.notificationService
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
        notificationService: root.notificationService
        barSurface: barSurface
        menuHost: root.menuHost
        screenInfo: root.screenInfo
        visible: SettingsService.settingsLoaded
    }

    ConvexDesktop {
        id: convexDesktopSurface

        notificationService: root.notificationService
        menuHost: root.menuHost
        barEnabled: root.barEnabled
        notifHost: root.notifHost
        notifOwner: root.notifOwner
        osdHost: root.osdHost
        screenInfo: root.screenInfo
        visible: SettingsService.settingsLoaded
    }

    GamingOverlay {
        notificationService: root.notificationService
        menuHost: root.menuHost
        barEnabled: root.barEnabled
        notifHost: root.notifHost
        notifOwner: root.notifOwner
        osdHost: root.osdHost
        screenInfo: root.screenInfo
    }

}
