import QtQuick
import qs.Core
import qs.Core.Components
import qs.Core.Services
import qs.Modules.Bar
import qs.Modules.Bar.Components

Item {
    id: root

    property var notificationService: null
    // True on the screen that renders the shared menu state (drawers,
    // panels). Other screens keep the bar strip only.
    property bool hostScreen: true
    // Notification popup hosting: true on every screen selected in the
    // notification-monitor setting; `notifOwner` marks the one screen that
    // drives the shared notification lifecycle.
    property bool notifHost: true
    property bool notifOwner: true
    // OSD hosting (volume, brightness, caps lock, ...).
    property bool osdHost: true
    // Screen name of this bar instance — stamped into MonitorService on any
    // pointer press so menus open on the monitor that was actually clicked.
    property string screenName: ""
    property var mainPanelWidget: null
    property var controlCenterWidget: null
    property var notificationsCenterWidget: null
    readonly property real baseBarHeight: BarStyleConfig.barHeight("convex")
    readonly property real leftWidth: leftSection.width
    readonly property real rightWidth: rightSection.width
    readonly property real centerWidth: convexCenter.currentWidth
    readonly property real centerHeight: convexCenter.currentHeight
    readonly property real centerX: Math.round((root.width - centerWidth) / 2)
    readonly property bool isOccupied: convexCenter.isOccupied
    readonly property bool isExpanded: true
    readonly property string activeBarStyle: "convex"

    anchors.top: parent.top
    anchors.left: parent.left
    anchors.right: parent.right
    height: root.baseBarHeight

    // Passive hover tracker: records which screen the user is interacting
    // with. HoverHandler never accepts pointer events, so clicks still reach
    // the buttons below (PointHandler took the grab and broke every click).
    HoverHandler {
        id: screenStamp

        onHoveredChanged: {
            if (hovered)
                MonitorService.notePointerScreen(root.screenName);
            else
                MonitorService.clearPointerScreen();

        }
        onPointChanged: {
            if (hovered)
                MonitorService.notePointerScreen(root.screenName);

        }
    }

    ConvexShape {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: Math.max(root.baseBarHeight, root.centerHeight)
        baseHeight: root.baseBarHeight
        leftW: root.leftWidth
        centerX: root.centerX
        centerW: root.centerWidth
        centerHeight: root.centerHeight
        rightW: root.rightWidth
        z: -1
        enableShadow: false
        centerBottomRadius: convexCenter.currentRadius
    }

    BarLeftSection {
        id: leftSection

        anchors.left: parent.left
        anchors.top: parent.top
        height: root.baseBarHeight
        mainPanelWidget: root.mainPanelWidget
        notificationService: root.notificationService
        hostScreen: root.hostScreen
        notifHost: root.notifHost
        notifOwner: root.notifOwner
        osdHost: root.osdHost
        sidePadding: 36
        mainBar: root
        contentMargin: Constants.sizeXs
    }

    ConvexCenter {
        id: convexCenter

        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter
        notificationService: root.notificationService
        mainBar: root
        hostScreen: root.hostScreen
        notifHost: root.notifHost
        notifOwner: root.notifOwner
        osdHost: root.osdHost
        screenName: root.screenName
        extraPadding: Constants.size3Xl
    }

    BarRightSection {
        id: rightSection

        anchors.right: parent.right
        anchors.top: parent.top
        height: root.baseBarHeight
        notificationService: root.notificationService
        sidePadding: 36
        mainBar: root
        contentMargin: Constants.sizeXs
        hostScreen: root.hostScreen
        notifHost: root.notifHost
        notifOwner: root.notifOwner
        osdHost: root.osdHost
        controlCenterWidget: root.controlCenterWidget
        notificationsCenterWidget: root.notificationsCenterWidget
    }

}
