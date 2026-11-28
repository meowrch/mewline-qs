import QtQuick
import Quickshell
import qs.Core
import qs.Core.Components
import qs.Core.Services

Rectangle {
    id: root

    readonly property int padding: Constants.size2Xs
    readonly property int itemSize: Constants.size4Xl
    readonly property real scrollRange: Math.max(0, viewport.contentWidth - viewport.width)

    readonly property int windowGap: windowRow.implicitWidth > 0 ? padding : 0

    width: Math.min(applications.width + windowGap + windowRow.implicitWidth + 2 * padding, Math.max(0, parent.width - 2 * Constants.size2Xl))
    height: itemSize + 2 * padding
    radius: Constants.sizeMd
    color: Theme.bg
    border.color: Theme.border
    border.width: 1

    // Only window entries scroll; Applications stays under the pointer even
    // when the window list overflows or becomes empty.
    SvgIconButton {
        id: applications

        x: root.padding
        y: root.padding
        width: root.itemSize
        height: root.itemSize
        radius: Constants.sizeXs
        icon: "apps-filled"
        iconSize: Constants.size2Xl
        iconColor: Theme.accent
        bgColor: Theme.bgAccent
        Accessible.role: Accessible.Button
        Accessible.name: qsTr("Applications")
        Accessible.onPressAction: AppState.openWidget("launcher")
        onClicked: mouse => {
            if (mouse.button === Qt.LeftButton)
                AppState.openWidget("launcher");
        }

        ThemedTooltip {
            visible: root.visible && applications.hovered
            text: applications.Accessible.name
        }
    }

    Flickable {
        id: viewport

        anchors.left: applications.right
        anchors.leftMargin: root.windowGap
        anchors.right: parent.right
        anchors.rightMargin: root.padding
        anchors.verticalCenter: parent.verticalCenter
        height: root.itemSize
        contentWidth: windowRow.implicitWidth
        contentHeight: height
        flickableDirection: Flickable.HorizontalFlick
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        onContentWidthChanged: returnToBounds()
        onWidthChanged: returnToBounds()

        WheelHandler {
            enabled: root.scrollRange > 0
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: event => {
                const pixels = event.pixelDelta.x || event.pixelDelta.y;
                const steps = (event.angleDelta.x || event.angleDelta.y) / 120;
                viewport.contentX = Math.max(0, Math.min(root.scrollRange, viewport.contentX - (pixels || steps * root.itemSize)));
            }
        }

        Row {
            id: windowRow

            spacing: Constants.size2Xs

            Repeater {
                model: DesktopModeService.windows

                Rectangle {
                    id: entry

                    required property string windowId
                    required property string title
                    required property string appClass
                    required property bool minimized
                    readonly property bool activeWindow: !minimized && windowId === DesktopModeService.activeStableId
                    readonly property string iconSource: {
                        const icon = FocusedAppService.resolveIcon(appClass);
                        if (!icon)
                            return "";
                        if (icon.startsWith("file://"))
                            return icon;
                        if (icon.startsWith("/"))
                            return "file://" + icon;
                        return Quickshell.iconPath(icon, true);
                    }

                    width: root.itemSize
                    height: root.itemSize
                    radius: Constants.sizeXs
                    color: activeWindow ? Theme.bgAccent : (button.containsMouse ? Theme.bgSecondary : "transparent")

                    Item {
                        width: Constants.size2Xl
                        height: width
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.top: parent.top
                        anchors.topMargin: Constants.size2Xs
                        opacity: entry.minimized ? 0.58 : 1

                        Image {
                            id: appIcon

                            anchors.fill: parent
                            source: entry.iconSource
                            sourceSize: Qt.size(48, 48)
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                        }

                        SvgIcon {
                            anchors.centerIn: parent
                            icon: "apps"
                            iconSize: Constants.size2Xl
                            flat: true
                            iconColor: Theme.fg
                            visible: appIcon.status !== Image.Ready
                        }
                    }

                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: Constants.size2Xs
                        width: entry.activeWindow ? Constants.sizeMd : (entry.minimized ? Constants.sizeXs : Constants.size2Xs)
                        height: Constants.size3Xs
                        radius: height / 2
                        color: entry.activeWindow ? Theme.accent : (entry.minimized ? Theme.muted : Theme.fg)
                    }

                    Accessible.role: Accessible.Button
                    Accessible.name: minimized ? title + " (minimized)" : title
                    Accessible.onPressAction: DesktopModeService.activate(entry.windowId)

                    MouseArea {
                        id: button

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: DesktopModeService.activate(entry.windowId)
                    }

                    ThemedTooltip {
                        visible: root.visible && button.containsMouse && !viewport.moving
                        text: entry.minimized ? entry.title + " (minimized)" : entry.title
                        width: Math.min(implicitWidth, 320, root.parent.width - 2 * Constants.sizeXs)
                        contentItem: ThemedText {
                            text: entry.minimized ? entry.title + " (minimized)" : entry.title
                            elide: Text.ElideRight
                        }
                    }
                }
            }
        }
    }

    // Passive scroll position indication; no focusable controls in the dock.
    Rectangle {
        visible: root.scrollRange > 0
        width: viewport.width * viewport.visibleArea.widthRatio
        height: Constants.size3Xs
        x: viewport.x + viewport.width * viewport.visibleArea.xPosition
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 1
        radius: height / 2
        color: Theme.muted
    }
}
