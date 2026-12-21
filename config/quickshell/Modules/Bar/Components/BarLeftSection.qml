import QtQuick
import QtQuick.Layouts
import qs.Core
import qs.Core.Components
import qs.Core.Services
import qs.Modules.Bar
import qs.Modules.Bar.Components

Rectangle {
    id: root

    property var mainPanelWidget: null
    property var notificationService: null
    // False on screens that mirror the bar strip without hosting menus.
    property bool hostScreen: true
    property bool notifHost: true
    property bool notifOwner: true
    property bool osdHost: true
    property QtObject mainBar: null
    property real sidePadding: Constants.size3Xl
    property real contentMargin: Constants.sizeLg
    property bool trayOpen: false
    readonly property bool compactTray: SettingsService.trayDisplayMode !== "regular"
    readonly property bool trayRevealed: !compactTray || trayOpen
    readonly property real targetWidth: contentRow.implicitWidth + root.sidePadding

    onCompactTrayChanged: trayOpen = false

    height: parent ? parent.height : implicitHeight
    width: targetWidth
    color: "transparent"

    RowLayout {
        id: contentRow

        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: root.contentMargin
        spacing: Constants.sizeXs

        // Chevron toggle at the left end: rotates when the tray is open.
        Rectangle {
            id: trayChevron

            readonly property bool isHovered: chevronArea.containsMouse
            readonly property bool isPressed: chevronArea.pressed

            visible: root.compactTray
            implicitHeight: SettingsService.barWidgetHeight
            implicitWidth: implicitHeight
            width: implicitWidth
            height: implicitHeight
            Layout.preferredHeight: implicitHeight
            Layout.preferredWidth: implicitWidth
            Layout.alignment: Qt.AlignVCenter
            radius: DisplayProfileService.gameModeActive ? 0 : height / 2
            color: isPressed ? Theme.bgTertiary : (isHovered ? Theme.bgTertiary : Theme.bgSecondary)
            scale: isPressed ? 0.95 : (isHovered ? 1.05 : 1)

            SvgIcon {
                anchors.centerIn: parent
                icon: "chevron-down"
                iconSize: Constants.sizeMd
                flat: true
                iconColor: trayChevron.isHovered ? Theme.accent : Theme.fg
                rotation: root.trayOpen ? 180 : 0

                Behavior on rotation {
                    NumberAnimation {
                        duration: Constants.animNormal
                        easing.type: Easing.OutCubic
                    }

                }

                Behavior on iconColor {
                    ColorAnimation {
                        duration: Constants.animFast
                    }

                }

            }

            MouseArea {
                id: chevronArea

                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    root.trayOpen = !root.trayOpen;
                }
            }

            Behavior on color {
                ColorAnimation {
                    duration: Constants.animFast
                }

            }

            Behavior on scale {
                NumberAnimation {
                    duration: Constants.animFast
                    easing.type: Easing.OutBack
                }

            }

        }

        MewlineButton {
            id: mewlineBtn

            Layout.alignment: Qt.AlignVCenter
        }

        Rectangle {
            id: desktopButton

            visible: DesktopModeService.available
            implicitHeight: SettingsService.barWidgetHeight
            implicitWidth: desktopLabel.implicitWidth + 2 * Constants.sizeXs
            Layout.alignment: Qt.AlignVCenter
            radius: height / 2
            color: DesktopModeService.modeActive ? Theme.bgAccent : (desktopMouse.containsMouse ? Theme.bgTertiary : Theme.bgSecondary)

            Accessible.role: Accessible.Button
            Accessible.name: desktopTooltip.text
            Accessible.onPressAction: DesktopModeService.toggle()

            ThemedText {
                id: desktopLabel

                anchors.centerIn: parent
                text: "Desktop"
                color: DesktopModeService.modeActive ? Theme.accent : Theme.fg
            }

            MouseArea {
                id: desktopMouse

                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: DesktopModeService.toggle()
            }

            ThemedTooltip {
                id: desktopTooltip

                y: desktopButton.height + Constants.size2Xs
                visible: desktopButton.visible && desktopMouse.containsMouse
                text: DesktopModeService.lastError || (DesktopModeService.modeActive ? "Turn off desktop mode" : "Turn on desktop mode")
                width: Math.min(implicitWidth, 320)
                contentItem: ThemedText {
                    text: desktopTooltip.text
                    wrapMode: Text.Wrap
                }
            }
        }

        Workspaces {
            id: workspacesWidget

            Layout.alignment: Qt.AlignVCenter
            visible: true
        }

        DeviceBatteryIsland {
            position: "left"
            // Reserve room for the center drawer without reading this section's
            // width: doing so would form a binding loop.
            maxWidth: {
                if (!root.mainBar)
                    return 128;

                const gap = contentRow.spacing;
                let occupied = mewlineBtn.implicitWidth + workspacesWidget.implicitWidth + 2 * gap;
                if (root.compactTray)
                    occupied += trayChevron.implicitWidth + gap;
                if (desktopButton.visible)
                    occupied += desktopButton.implicitWidth + gap;
                if ((root.trayRevealed || trayGroup.visible) && trayGroup.implicitWidth > 0)
                    occupied += trayGroup.implicitWidth + gap;
                return Math.min(180, Math.max(0, root.mainBar.centerX - root.sidePadding - occupied - 16));
            }
        }

        // The group's animated width and opacity keep the compact reveal smooth.
        SystemTrayGroup {
            id: trayGroup

            forceHide: false
            hasBackground: true
            Layout.alignment: Qt.AlignVCenter
            Layout.preferredWidth: root.trayRevealed ? trayGroup.implicitWidth : 0
            opacity: root.trayRevealed ? 1 : 0
            enabled: root.trayRevealed
        }

    }

}
