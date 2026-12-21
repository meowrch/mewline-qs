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
    property var controlCenterWidget: null
    property var notificationsCenterWidget: null
    property var notificationService: null
    // False on screens that mirror the bar strip without hosting menus.
    property bool hostScreen: true
    property bool notifHost: true
    property bool notifOwner: true
    property bool osdHost: true
    property QtObject mainBar: null
    property real sidePadding: Constants.size3Xl
    property real contentMargin: Constants.sizeLg
    readonly property real targetWidth: contentRow.implicitWidth + root.sidePadding

    height: parent ? parent.height : implicitHeight
    width: targetWidth
    color: "transparent"

    RowLayout {
        id: contentRow

        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.rightMargin: root.contentMargin
        spacing: Constants.sizeXs

        RecordingIndicator {
            id: recIndicator

            Layout.alignment: Qt.AlignVCenter
            visible: RecorderService.running
        }

        PrivacyDots {
            id: privacyDots

            Layout.alignment: Qt.AlignVCenter
            Layout.preferredWidth: PrivacyService.anyActive ? implicitWidth : 0
            Layout.preferredHeight: SettingsService.barWidgetHeight
            visible: PrivacyService.anyActive && opacity > 0.001
            opacity: PrivacyService.anyActive ? 1 : 0
            clip: true

            Behavior on Layout.preferredWidth {
                NumberAnimation {
                    duration: Constants.animNormal
                    easing.type: Easing.OutCubic
                }

            }

            Behavior on opacity {
                NumberAnimation {
                    duration: Constants.animNormal
                    easing.type: Easing.OutCubic
                }

            }

        }

        Rectangle {
            id: statusCapsule

            readonly property real sidePadding: Constants.size3Xs

            implicitHeight: SettingsService.barWidgetHeight
            implicitWidth: capsuleRow.implicitWidth + sidePadding * 2
            width: implicitWidth
            height: implicitHeight
            Layout.preferredHeight: implicitHeight
            Layout.preferredWidth: implicitWidth
            Layout.alignment: Qt.AlignVCenter
            color: Theme.bgSecondary
            radius: DisplayProfileService.gameModeActive ? 0 : height / 2

            RowLayout {
                id: capsuleRow

                anchors.centerIn: parent
                spacing: Constants.size3Xs

                NotificationsButton {
                    id: notifBtn

                    notificationService: root.notificationService
                    notificationsCenterWidget: root.notificationsCenterWidget
                    Layout.alignment: Qt.AlignVCenter
                }

            }

            Behavior on Layout.preferredWidth {
                NumberAnimation {
                    duration: Constants.animNormal
                    easing.type: Easing.OutCubic
                }

            }

        }

        DateTimeIsland {
            id: dateTimeIsland

            Layout.alignment: Qt.AlignVCenter
        }

        BatteryIsland {
            id: batteryIsland
            Layout.alignment: Qt.AlignVCenter
        }

        DeviceBatteryIsland {
            position: "right"
            maxWidth: root.mainBar ? Math.min(180, Math.max(0, root.mainBar.width - root.mainBar.centerX - root.mainBar.centerWidth - root.sidePadding - (recIndicator.visible ? recIndicator.implicitWidth : 0) - privacyDots.Layout.preferredWidth - statusCapsule.implicitWidth - dateTimeIsland.implicitWidth - (batteryIsland.visible ? batteryIsland.implicitWidth : 0) - wifiBtGroup.implicitWidth - powerBtn.implicitWidth - contentRow.spacing * 8 - 16)) : 128

            Layout.alignment: Qt.AlignVCenter
        }

        WifiBluetoothGroup {
            id: wifiBtGroup

            Layout.alignment: Qt.AlignVCenter
        }

        PowerButton {
            id: powerBtn

            widgetId: "powerMenu"
            Layout.alignment: Qt.AlignVCenter
        }

    }

}
