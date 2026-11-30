import QtQuick
import QtQuick.Layouts
import qs.Core

GridLayout {
    id: root

    property var widget
    property bool isVertical: false

    columns: isVertical ? 1 : 2
    rowSpacing: isVertical ? Constants.sizeLg : Constants.sizeMd
    columnSpacing: Constants.sizeMd
    implicitWidth: isVertical ? 440 : meowrchInfoCard.implicitWidth + rightCol.implicitWidth + columnSpacing
    implicitHeight: isVertical ? meowrchInfoCard.implicitHeight + rightCol.implicitHeight + rowSpacing : Math.max(meowrchInfoCard.implicitHeight, rightCol.implicitHeight)

    MeowrchInfoCard {
        id: meowrchInfoCard

        Layout.fillWidth: true
        Layout.fillHeight: !root.isVertical
        Layout.alignment: Qt.AlignTop
    }

    ColumnLayout {
        id: rightCol

        Layout.fillWidth: true
        Layout.alignment: Qt.AlignTop
        spacing: root.isVertical ? Constants.sizeLg : Constants.sizeMd

        PackageVersionsCard {
            widget: root.widget
            Layout.fillWidth: true
        }

        QuickAccessCard {
            Layout.fillWidth: true
        }
    }
}
