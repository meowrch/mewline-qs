import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.Core
import qs.Core.Services
import qs.Modules.Bar
import qs.Modules.Bar.Components

PanelWindow {
    id: root

    required property var notificationService
    property bool isShellReady: false
    property string activeBarStyle: "convex"
    // Screen this surface is pinned to. Drawers, panels and the dock only
    // render on the active screen; elsewhere the frame stays empty so the
    // menu never shows up twice.
    property var screenInfo: null
    property bool menuHost: true
    // False on screens whose bar is turned off by the monitor selection.
    property bool barEnabled: true
    // Notification popup hosting (mirror screens show the same popup; the
    // owner drives its lifecycle) and OSD hosting.
    property bool notifHost: true
    property bool notifOwner: true
    property bool osdHost: true
    // The cached settings are read asynchronously, so barStyle still holds its
    // "convex" default for the first frames. Require settingsLoaded so the
    // convex surface (content and mask) never flashes before the saved style
    // is known.
    readonly property bool isConvexMode: SettingsService.settingsLoaded && SettingsService.barConvexMode && !DisplayProfileService.gameModeActive && barEnabled
    // Frame and drawer host: the active screen owns all shared menus.
    readonly property bool hostActive: menuHost && isConvexMode
    readonly property bool isExiting: !isConvexMode
    property int barHeight: BarStyleConfig.barHeight("convex")
    property real animatedBarHeight: barHeight
    property int bezelSize: Constants.sizeXs
    property bool hasFullscreen: CompositorService.hasFullscreen
    property real fsTransitionProg: hasFullscreen ? 0 : 1
    readonly property bool showDock: hostActive && !hasFullscreen && DesktopModeService.modeActive
    // On niri, attached menus need keyboard focus on their own surface.
    readonly property bool dashboardOpen: AppState.isWidgetOpen("dashboard")
    readonly property bool niriAttachedMenuOpen: CompositorService.isNiri && AppState.barAttachedMenuOpen
    readonly property bool waylandNeedsFocus: root.hostActive && (dashboardOpen || niriAttachedMenuOpen || AppState.wifiPasswordWindow === root || (AppState.isFocusWidgetOpen && convexPanels.hasAnyDrawerOpen))
    readonly property bool needsFocus: CompositorService.isX11 ? (root.hostActive && !DisplayProfileService.gameModeActive && AppState.barMenuOpen) : root.waylandNeedsFocus

    screen: root.screenInfo

    function triggerStyleSwitch() {
        root.activeBarStyle = SettingsService.barStyle;
    }

    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    // Keep the existing X11 activation path; on Wayland only the layer-shell
    // keyboardFocus property should be written (focusable would overwrite it).
    Binding {
        target: root
        property: "focusable"
        when: CompositorService.isX11
        value: root.needsFocus
    }
    onNeedsFocusChanged: {
        if (CompositorService.isX11) {
            if (root.needsFocus) {
                CompositorService.captureFocus();
                activateTimer.restart();
            } else {
                CompositorService.restoreFocus();
            }
        }
    }

    // Keep the existing exclusive focus for searchable drawers. For the
    // dashboard, Hyprland's grab is sufficient with OnDemand; niri needs
    // Exclusive to receive Escape without another click inside the menu.
    readonly property int waylandKeyboardFocus: !waylandNeedsFocus ? WlrKeyboardFocus.None : (CompositorService.isHyprland && !AppState.isFocusWidgetOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive)
    Binding {
        target: CompositorService.isWayland ? root.WlrLayershell : null
        property: "keyboardFocus"
        value: root.waylandKeyboardFocus
    }

    Timer {
        id: activateTimer

        interval: 50
        repeat: false
        onTriggered: {
            // requestActivate alone cannot reach an unmanaged dock window
            // (nobody answers the ICCCM activation request on bspwm) — the
            // direct SetInputFocus through the per-monitor tagged name does.
            const screen = root.screenInfo ? root.screenInfo.name : "";
            CompositorService.activateWindowByTitle(screen !== "" ? "mewline-drawers-" + screen : "mewline-drawers");
        }
    }

    Component.onCompleted: {
        activeBarStyle = SettingsService.barStyle;
        Qt.callLater(() => {
            isShellReady = true;
        });
    }

    // Leave Escape to the drawer's focused content while it is open.
    Shortcut {
        sequence: "Escape"
        enabled: root.hostActive && (CompositorService.isX11 ? AppState.barMenuOpen : (CompositorService.isNiri ? root.niriAttachedMenuOpen && !AppState.isFocusWidgetOpen : root.dashboardOpen))
        onActivated: AppState.closeAllWidgets()
    }
    onVisibleChanged: {
        if (visible && SettingsService.barStyle === "convex") {
            shellFrameContainer.enableTransitionAnim = false;
            root.activeBarStyle = "convex";
            barContainer.switchOpacity = 1;
            barContainer.scale = 1;
            convexBarTranslate.y = 0;
        }
    }

    Connections {
        function onSettingsLoadedChanged() {
            if (SettingsService.settingsLoaded)
                root.activeBarStyle = SettingsService.barStyle;

        }

        function onBarStyleChanged() {
            root.triggerStyleSwitch();
        }

        target: SettingsService
    }

    Process {
        id: slurpCheckProcess

        command: ["sh", "-c", "pidof slurp"]
        onExited: {
            if (exitCode !== 0) {
                if (AppState.activeWidget !== "")
                    AppState.activeWidget = "";

            }
        }
    }

    // HyprlandFocusGrab is a Hyprland protocol; on niri the window holds
    // the keyboard through WlrLayershell keyboardFocus, on X11 through the
    // explicit activation above.
    Loader {
        active: CompositorService.isHyprland

        sourceComponent: HyprlandFocusGrab {
            id: surfaceFocusGrab

            active: root.waylandNeedsFocus
            windows: [root]
            onCleared: {
                if (root.dashboardOpen)
                    AppState.closeWidget("dashboard");
                else
                    slurpCheckProcess.running = true;
            }
        }

    }

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    ConvexExclusions {
        screenInfo: root.screenInfo
        hasFullscreen: root.hasFullscreen
        barHeight: root.barHeight
        bezelSize: root.bezelSize
        isExiting: root.isExiting
        dockInset: root.showDock ? dock.height + 2 * Constants.size2Xs : 0
    }

    ConvexDock {
        id: dock

        z: 1
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.bezelSize + Constants.size2Xs
        visible: root.showDock && !AppState.barMenuOpen && !convexPanels.hasAnyPanelOpen && !convexPanels.isConvexCenterOpen
    }

    Item {
        id: unifiedShadowGroup

        anchors.fill: parent
        opacity: root.isConvexMode ? 1 : 0
        visible: root.isConvexMode || opacity > 0.001
        layer.enabled: HyprlandService.hyprShadow && !DisplayProfileService.gameModeActive && (SystemInfoService.powerProfile !== "power-saver")

        ConvexPanels {
            id: convexPanels

            z: 1
            anchors.fill: parent
            // Menus are singletons in AppState: only the host screen may
            // render them, otherwise every bar would show the same drawer.
            visible: root.menuHost
            enabled: root.menuHost
            barHeight: root.barHeight
            bezelSize: root.bezelSize
            notificationService: root.notificationService
        }

        ConvexFrameBezel {
            id: shellFrameContainer

            z: 10
            hasFrame: true
            isShellReady: root.isShellReady
            barHeight: Math.round(root.animatedBarHeight)
            activeBarStyle: root.activeBarStyle
            bezelSize: root.bezelSize
            fsTransitionProg: root.fsTransitionProg
        }

        Item {
            id: barContainer

            property QtObject activeItem: convexLoader.item
            property real switchOpacity: 1

            z: 20
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: (activeItem && (activeItem.centerHeight || 0) > root.barHeight) ? activeItem.centerHeight : root.barHeight
            transformOrigin: Item.Top
            opacity: root.fsTransitionProg * switchOpacity
            visible: opacity > 0.01
            transform: [
                Translate {
                    id: convexBarTranslate

                    y: 0
                }
            ]

            Loader {
                id: convexLoader

                anchors.fill: parent
                active: true
                visible: true
                source: "ConvexBar.qml"
                onLoaded: {
                    if (item) {
                        item.notificationService = root.notificationService;
                        // Bindings, not one-shot assignments: the active screen
                        // (and therefore menuHost) changes at runtime when a
                        // menu is opened on another monitor.
                        item.hostScreen = Qt.binding(() => root.menuHost);
                        item.notifHost = Qt.binding(() => root.notifHost);
                        item.notifOwner = Qt.binding(() => root.notifOwner);
                        item.osdHost = Qt.binding(() => root.osdHost);
                        item.screenName = Qt.binding(() => root.screenInfo ? root.screenInfo.name : "");
                        item.mainPanelWidget = Qt.binding(() => {
                            return convexPanels.dashboardWidget;
                        });
                        item.controlCenterWidget = Qt.binding(() => {
                            return convexPanels.controlCenterWidget;
                        });
                        item.notificationsCenterWidget = Qt.binding(() => {
                            return convexPanels.notificationsCenterWidget;
                        });
                    }
                }
            }

        }

        Behavior on opacity {
            NumberAnimation {
                duration: Constants.animFast
                easing.type: Easing.OutCubic
            }

        }

        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: Qt.rgba(Theme.shadow.r, Theme.shadow.g, Theme.shadow.b, Theme.isDark ? 1 : Math.min(1, Theme.shadow.a * 1.6))
            blurMax: HyprlandService.hyprShadowRange
            shadowBlur: 1
            shadowVerticalOffset: 0
            shadowHorizontalOffset: 0
        }

    }

    Behavior on fsTransitionProg {
        NumberAnimation {
            duration: Constants.animNormal
            easing.type: Easing.InOutCubic
        }

    }

    mask: Region {
        // Top border + Bar
        Region {
            x: 0
            y: 0
            width: root.isConvexMode ? root.width : 0
            height: root.isConvexMode ? (root.barHeight * root.fsTransitionProg) : 0
        }

        // Left border
        Region {
            x: 0
            y: root.barHeight * root.fsTransitionProg
            width: root.isConvexMode ? (root.bezelSize * root.fsTransitionProg) : 0
            height: root.isConvexMode ? root.height : 0
        }

        // Right border
        Region {
            x: root.width - (root.bezelSize * root.fsTransitionProg)
            y: root.barHeight * root.fsTransitionProg
            width: root.isConvexMode ? (root.bezelSize * root.fsTransitionProg) : 0
            height: root.isConvexMode ? root.height : 0
        }

        // Bottom border
        Region {
            x: root.bezelSize * root.fsTransitionProg
            y: root.height - (root.bezelSize * root.fsTransitionProg)
            width: root.isConvexMode ? (root.width - (2 * root.bezelSize * root.fsTransitionProg)) : 0
            height: root.isConvexMode ? (root.bezelSize * root.fsTransitionProg) : 0
        }

        // Only route pointer input over the dock, not its tooltip or the
        // surrounding space. Drawers keep their existing click-outside mask.
        Region {
            x: dock.x
            y: dock.y
            width: dock.visible ? dock.width : 0
            height: dock.visible ? dock.height : 0
        }

        // X11: the mask is also the window's visual shape there (picom paints
        // only what is inside it), so the bezel's rounded corner fills — which
        // reach bezelSize + innerRadius past the screen edges — must be part
        // of the mask or they get clipped to the thin strips and the screen
        // corners look square until a panel opens (the panels overlay region
        // then unclips the whole window). On Wayland the mask only routes
        // input and the corners must stay click-through, hence the isX11 gate.
        Region {
            id: x11CornerMask

            readonly property bool on: CompositorService.isX11 && root.isConvexMode
            readonly property real extent: (root.bezelSize + Constants.size4Xl) * root.fsTransitionProg

            // Top corners, hanging from the bar line
            Region {
                x: 0
                y: root.barHeight * root.fsTransitionProg
                width: x11CornerMask.on ? x11CornerMask.extent : 0
                height: x11CornerMask.on ? Constants.size4Xl * root.fsTransitionProg : 0
            }

            Region {
                x: root.width - (x11CornerMask.on ? x11CornerMask.extent : 0)
                y: root.barHeight * root.fsTransitionProg
                width: x11CornerMask.on ? x11CornerMask.extent : 0
                height: x11CornerMask.on ? Constants.size4Xl * root.fsTransitionProg : 0
            }

            // Bottom corners, spanning the strip and the inner rounding
            Region {
                x: 0
                y: root.height - (x11CornerMask.on ? x11CornerMask.extent : 0)
                width: x11CornerMask.on ? x11CornerMask.extent : 0
                height: x11CornerMask.on ? x11CornerMask.extent : 0
            }

            Region {
                x: root.width - (x11CornerMask.on ? x11CornerMask.extent : 0)
                y: root.height - (x11CornerMask.on ? x11CornerMask.extent : 0)
                width: x11CornerMask.on ? x11CornerMask.extent : 0
                height: x11CornerMask.on ? x11CornerMask.extent : 0
            }
        }

        // Active Panels Overlay (Full Screen for Clicks/Focus)
        Region {
            property bool isActive: root.menuHost && root.isConvexMode && (convexPanels.hasAnyPanelOpen || convexPanels.isConvexCenterOpen)

            x: 0
            y: 0
            width: isActive ? root.width : 0
            height: isActive ? root.height : 0
        }

        // Convex Center Notch Expanded Region
        Region {
            readonly property bool isConvexExpanded: root.activeBarStyle === "convex" && barContainer.activeItem && (barContainer.activeItem.centerHeight > root.barHeight)
            readonly property real cX: (root.activeBarStyle === "convex" && barContainer.activeItem) ? (barContainer.activeItem.centerX || 0) : 0
            readonly property real cW: (root.activeBarStyle === "convex" && barContainer.activeItem) ? (barContainer.activeItem.centerWidth || 0) : 0
            readonly property real cH: (root.activeBarStyle === "convex" && barContainer.activeItem) ? (barContainer.activeItem.centerHeight || 0) : 0

            x: isConvexExpanded ? (cX - 8) : 0
            y: 0
            width: isConvexExpanded ? (cW + 16) : 0
            height: isConvexExpanded ? (cH + 16) : 0
        }

    }

}
